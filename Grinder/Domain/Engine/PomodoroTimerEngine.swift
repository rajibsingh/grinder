import Foundation

struct CompletedSessionPayload: Equatable, Sendable {
    let id: UUID
    let taskNameSnapshot: String
    let phase: TimerPhase
    let startedAt: Date
    let endedAt: Date
    let durationSeconds: Int
    let wasEndedEarly: Bool
    let wasSkipped: Bool
    let notes: String
    let pauseIntervals: [PauseInterval]
    let linkedFocusSessionID: UUID?

    init(
        id: UUID = UUID(),
        taskNameSnapshot: String,
        phase: TimerPhase,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        wasEndedEarly: Bool,
        wasSkipped: Bool,
        notes: String,
        pauseIntervals: [PauseInterval] = [],
        linkedFocusSessionID: UUID? = nil
    ) {
        self.id = id
        self.taskNameSnapshot = taskNameSnapshot
        self.phase = phase
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
        self.wasEndedEarly = wasEndedEarly
        self.wasSkipped = wasSkipped
        self.notes = notes
        self.pauseIntervals = pauseIntervals
        self.linkedFocusSessionID = linkedFocusSessionID
    }
}

/// Snapshot of a currently active (running or mid-session paused) timer period
/// for live Planner timeline rendering and manual-block collision resolution.
struct LiveTimerProjection: Equatable, Sendable {
    let taskName: String
    let phase: TimerPhase
    let startedAt: Date
    let projectedPhaseEnd: Date
    let attachedShortRestDuration: TimeInterval?
    let pauseIntervals: [PauseInterval]
    let isPaused: Bool
    let linkedFocusSessionID: UUID?
    let notes: String

    var projectedFullEnd: Date {
        projectedPhaseEnd.addingTimeInterval(attachedShortRestDuration ?? 0)
    }
}

@MainActor
@Observable
final class PomodoroTimerEngine {
    enum RunState: Equatable {
        case paused
        case running(endDate: Date)

        var isRunning: Bool {
            if case .running = self { return true }
            return false
        }
    }

    private(set) var selectedTask: TaskDescriptor?
    private(set) var phase: TimerPhase = .focus
    private(set) var runState: RunState = .paused
    private(set) var totalPeriodSeconds: TimeInterval = 25 * 60
    private(set) var remainingSeconds: TimeInterval = 25 * 60
    private(set) var activePeriodStartedAt: Date?
    private(set) var activePauseStartedAt: Date?
    private(set) var recordedPauseIntervals: [PauseInterval] = []
    private(set) var activeLinkedFocusSessionID: UUID?

    /// Live editable note for the active session, saved when the session completes or ends early.
    var sessionNotes: String = ""

    @ObservationIgnored private var tickTask: Task<Void, Never>?

    private let preferences: PreferencesStore
    private let longBreakTracker: LongBreakTracker
    private let snapshotStore: TimerSnapshotStoring
    private let nowProvider: () -> Date

    var onRecordSession: ((CompletedSessionPayload) -> Void)?
    var onPeriodCompleted: ((_ completedPhase: TimerPhase, _ nextPhase: TimerPhase) -> Void)?
    var onProjectedBlockActive: ((LiveTimerProjection) -> Void)?

    init(
        preferences: PreferencesStore,
        longBreakTracker: LongBreakTracker,
        snapshotStore: TimerSnapshotStoring,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.preferences = preferences
        self.longBreakTracker = longBreakTracker
        self.snapshotStore = snapshotStore
        self.nowProvider = nowProvider
    }

    isolated deinit {
        tickTask?.cancel()
    }

    var isRunning: Bool {
        runState.isRunning
    }

    /// Progress from 0.0 (start) to 1.0 (complete) so the circular ring fills up as time elapses.
    var progress: Double {
        guard totalPeriodSeconds > 0 else { return 0 }
        let elapsed = max(0, totalPeriodSeconds - remainingSeconds)
        return min(1.0, max(0.0, elapsed / totalPeriodSeconds))
    }

    var formattedRemainingTime: String {
        let rounded = max(0, Int(ceil(remainingSeconds)))
        let minutes = rounded / 60
        let seconds = rounded % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var hasElapsedTime: Bool {
        max(0, totalPeriodSeconds - remainingSeconds) >= 1
    }

    /// Primary transport button label: "Start" at beginning, "Pause" while running, "Resume" when paused mid-session.
    var primaryControlTitle: String {
        if isRunning {
            return "Pause"
        }
        return hasElapsedTime ? "Resume" : "Start"
    }

    /// Returns the live projected block for the Planner timeline if a period has been started
    /// (either currently running or paused mid-session). Returns `nil` when idle before Start.
    func liveBlockProjection(at now: Date? = nil) -> LiveTimerProjection? {
        guard let task = selectedTask, let startedAt = activePeriodStartedAt else {
            return nil
        }

        let currentTime = now ?? nowProvider()
        let projectedPhaseEnd: Date
        let isPausedNow: Bool
        switch runState {
        case .running(let endDate):
            projectedPhaseEnd = max(currentTime, endDate)
            isPausedNow = false
        case .paused:
            projectedPhaseEnd = currentTime.addingTimeInterval(max(0, remainingSeconds))
            isPausedNow = true
        }

        let attachedShortRest: TimeInterval?
        if phase == .focus {
            let willTakeLongBreak = longBreakTracker.wouldTriggerLongBreakOnNextFocus(
                on: currentTime,
                configuration: preferences.longBreakConfiguration
            )
            attachedShortRest = willTakeLongBreak ? nil : task.restDuration
        } else {
            attachedShortRest = nil
        }

        var pauses = recordedPauseIntervals
        if isPausedNow, let pauseStart = activePauseStartedAt, currentTime > pauseStart {
            pauses.append(PauseInterval(startedAt: pauseStart, endedAt: currentTime))
        }

        return LiveTimerProjection(
            taskName: task.name,
            phase: phase,
            startedAt: startedAt,
            projectedPhaseEnd: projectedPhaseEnd,
            attachedShortRestDuration: attachedShortRest,
            pauseIntervals: pauses,
            isPaused: isPausedNow,
            linkedFocusSessionID: activeLinkedFocusSessionID,
            notes: trimmedSessionNotes
        )
    }

    // MARK: - Bootstrap & Task Lifecycle

    func bootstrap(with tasks: [TaskDescriptor]) {
        if let snapshot = snapshotStore.load(),
           let matchedTask = tasks.first(where: { $0.id == snapshot.taskID }) {
            restore(snapshot: snapshot, task: matchedTask)
            return
        }

        if let first = tasks.first {
            loadTaskFresh(first)
        } else {
            clearSelectedTask()
        }
    }

    func selectTask(_ task: TaskDescriptor) {
        if selectedTask?.id == task.id {
            return
        }
        syncLiveRemainingIfRunning()
        stopTickLoop()

        if let previousTask = selectedTask {
            if phase == .focus {
                _ = recordPartialFocusIfElapsed(for: previousTask)
            } else {
                recordSkippedRest(for: previousTask, requireElapsedTime: true)
            }
        }

        loadTaskFresh(task)
        persistSnapshot()
    }

    func handleTaskUpdated(_ updated: TaskDescriptor) {
        guard selectedTask?.id == updated.id else { return }
        selectedTask = updated

        // If the current period hasn't started yet, immediately reflect the new duration.
        if !isRunning && !hasElapsedTime {
            let updatedDuration = duration(for: phase, task: updated)
            totalPeriodSeconds = updatedDuration
            remainingSeconds = updatedDuration
            persistSnapshot()
        }
    }

    func handleTaskDeleted(id: UUID, remainingTasks: [TaskDescriptor]) {
        guard selectedTask?.id == id else { return }
        stopTickLoop()
        if let replacement = remainingTasks.first {
            loadTaskFresh(replacement)
            persistSnapshot()
        } else {
            clearSelectedTask()
            snapshotStore.clear()
        }
    }

    // MARK: - Transport Controls

    func togglePlayPause() {
        if isRunning {
            pause()
        } else {
            play()
        }
    }

    func play() {
        play(at: nowProvider())
    }

    private func play(at now: Date) {
        guard selectedTask != nil else { return }
        guard !isRunning else { return }

        longBreakTracker.refreshForDate(now)

        if remainingSeconds <= 0 {
            remainingSeconds = totalPeriodSeconds
        }

        if let pauseStart = activePauseStartedAt {
            if now > pauseStart {
                recordedPauseIntervals.append(PauseInterval(startedAt: pauseStart, endedAt: now))
            }
            activePauseStartedAt = nil
        }

        if activePeriodStartedAt == nil {
            activePeriodStartedAt = now
        }

        let endDate = now.addingTimeInterval(remainingSeconds)
        runState = .running(endDate: endDate)
        startTickLoop()

        if let projection = liveBlockProjection(at: now) {
            onProjectedBlockActive?(projection)
        }
    }

    func pause() {
        guard isRunning else { return }
        let now = nowProvider()
        syncLiveRemainingIfRunning(at: now)
        stopTickLoop()
        runState = .paused
        if activePeriodStartedAt != nil {
            activePauseStartedAt = now
        }
        persistSnapshot()
    }

    /// Restarts the current period at full duration in the same phase, discarding elapsed time and pauses.
    func restartPeriod() {
        guard let task = selectedTask else { return }
        stopTickLoop()
        runState = .paused
        activePeriodStartedAt = nil
        activePauseStartedAt = nil
        recordedPauseIntervals = []
        activeLinkedFocusSessionID = nil
        let fullDuration = duration(for: phase, task: task)
        totalPeriodSeconds = fullDuration
        remainingSeconds = fullDuration
        persistSnapshot()
    }

    /// Immediately ends the current period and advances to the opposite phase.
    /// - During Focus: records actual elapsed focus time if elapsed >= 1s (marked early-ended).
    /// - During Rest / Long Break: always records the rest period as skipped (even at 0s elapsed).
    func fastForward() {
        guard let task = selectedTask else { return }
        let now = nowProvider()
        syncLiveRemainingIfRunning(at: now)
        stopTickLoop()
        runState = .paused

        let nextPhase: TimerPhase
        var nextLinkedFocusID: UUID?

        switch phase {
        case .focus:
            let result = recordPartialFocusIfElapsed(for: task, at: now)
            nextPhase = result.shouldTakeLongBreak ? .longRest : .shortRest
            nextLinkedFocusID = nextPhase == .shortRest ? result.sessionID : nil
        case .shortRest:
            recordSkippedRest(for: task, requireElapsedTime: false, at: now)
            nextPhase = .focus
        case .longRest:
            recordSkippedRest(for: task, requireElapsedTime: false, at: now)
            longBreakTracker.recordLongBreakTaken(on: now)
            nextPhase = .focus
        }

        transition(
            to: nextPhase,
            for: task,
            autoStart: false,
            linkedFocusSessionID: nextLinkedFocusID,
            at: now
        )
        persistSnapshot()
    }

    // MARK: - System Lifecycle

    func handleSystemSleep() {
        pause()
    }

    func handleAppWillTerminate() {
        if isRunning {
            pause()
        } else {
            persistSnapshot()
        }
    }

    // MARK: - Deterministic Tick (Internal for Testing)

    func tick() {
        guard case .running(let endDate) = runState else { return }
        let now = nowProvider()
        let updatedRemaining = endDate.timeIntervalSince(now)

        if updatedRemaining <= 0 {
            completeCurrentPeriodNaturally(at: now)
        } else {
            remainingSeconds = updatedRemaining
        }
    }

    // MARK: - Snapshot Persistence

    func makeSnapshot() -> TimerSnapshot? {
        guard let task = selectedTask else { return nil }
        let now = nowProvider()
        let currentRemaining: TimeInterval
        if case .running(let endDate) = runState {
            currentRemaining = max(0, endDate.timeIntervalSince(now))
        } else {
            currentRemaining = remainingSeconds
        }
        return TimerSnapshot(
            taskID: task.id,
            phase: phase,
            remainingSeconds: currentRemaining,
            totalPeriodSeconds: totalPeriodSeconds,
            elapsedFocusSeconds: phase == .focus ? max(0, totalPeriodSeconds - currentRemaining) : 0,
            activeFocusStartedAt: activePeriodStartedAt,
            sessionNotes: sessionNotes,
            pauseIntervals: recordedPauseIntervals,
            activePauseStartedAt: activePauseStartedAt,
            linkedFocusSessionID: activeLinkedFocusSessionID,
            savedAt: now
        )
    }

    func persistSnapshot() {
        guard let snapshot = makeSnapshot() else { return }
        snapshotStore.save(snapshot)
    }

    // MARK: - Private Helpers

    private var trimmedSessionNotes: String {
        sessionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func finalizedPauseIntervals(closingAt now: Date) -> [PauseInterval] {
        var pauses = recordedPauseIntervals
        if let pauseStart = activePauseStartedAt, now > pauseStart {
            pauses.append(PauseInterval(startedAt: pauseStart, endedAt: now))
        }
        return pauses
    }

    private func completeCurrentPeriodNaturally(at now: Date) {
        guard let task = selectedTask else { return }
        stopTickLoop()
        runState = .paused
        remainingSeconds = 0

        let completedPhase = phase
        let sessionID = UUID()
        let durationSeconds = max(1, Int(totalPeriodSeconds.rounded()))
        let startedAt = activePeriodStartedAt ?? now.addingTimeInterval(-TimeInterval(durationSeconds))
        let pauses = finalizedPauseIntervals(closingAt: now)

        let payload = CompletedSessionPayload(
            id: sessionID,
            taskNameSnapshot: task.name,
            phase: completedPhase,
            startedAt: startedAt,
            endedAt: now,
            durationSeconds: durationSeconds,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: trimmedSessionNotes,
            pauseIntervals: pauses,
            linkedFocusSessionID: completedPhase == .shortRest ? activeLinkedFocusSessionID : nil
        )
        onRecordSession?(payload)

        let nextPhase: TimerPhase
        let shouldAutoStart: Bool
        let nextLinkedFocusID: UUID?

        switch completedPhase {
        case .focus:
            let isLongBreakDue = longBreakTracker.recordFocusSession(
                on: now,
                configuration: preferences.longBreakConfiguration
            )
            if isLongBreakDue {
                nextPhase = .longRest
                shouldAutoStart = preferences.autoStartNextPeriod
                nextLinkedFocusID = nil
            } else {
                // Short Rest always begins immediately after Focus so there is no gap inside the session block.
                nextPhase = .shortRest
                shouldAutoStart = true
                nextLinkedFocusID = sessionID
            }

        case .shortRest:
            nextPhase = .focus
            shouldAutoStart = preferences.autoStartNextPeriod
            nextLinkedFocusID = nil

        case .longRest:
            longBreakTracker.recordLongBreakTaken(on: now)
            nextPhase = .focus
            shouldAutoStart = preferences.autoStartNextPeriod
            nextLinkedFocusID = nil
        }

        transition(
            to: nextPhase,
            for: task,
            autoStart: shouldAutoStart,
            linkedFocusSessionID: nextLinkedFocusID,
            at: now
        )
        onPeriodCompleted?(completedPhase, nextPhase)
        persistSnapshot()
    }

    @discardableResult
    private func recordPartialFocusIfElapsed(
        for task: TaskDescriptor,
        at now: Date? = nil
    ) -> (shouldTakeLongBreak: Bool, sessionID: UUID?) {
        let elapsed = max(0, totalPeriodSeconds - remainingSeconds)
        guard elapsed >= 1 else { return (false, nil) }

        let currentTime = now ?? nowProvider()
        let sessionID = UUID()
        let durationSeconds = max(1, Int(elapsed.rounded()))
        let startedAt = activePeriodStartedAt ?? currentTime.addingTimeInterval(-TimeInterval(durationSeconds))
        let pauses = finalizedPauseIntervals(closingAt: currentTime)

        let payload = CompletedSessionPayload(
            id: sessionID,
            taskNameSnapshot: task.name,
            phase: .focus,
            startedAt: startedAt,
            endedAt: currentTime,
            durationSeconds: durationSeconds,
            wasEndedEarly: true,
            wasSkipped: false,
            notes: trimmedSessionNotes,
            pauseIntervals: pauses,
            linkedFocusSessionID: nil
        )
        onRecordSession?(payload)
        let shouldTakeLongBreak = longBreakTracker.recordFocusSession(
            on: currentTime,
            configuration: preferences.longBreakConfiguration
        )
        return (shouldTakeLongBreak, sessionID)
    }

    private func recordSkippedRest(
        for task: TaskDescriptor,
        requireElapsedTime: Bool,
        at now: Date? = nil
    ) {
        guard phase.isRest else { return }
        let elapsed = max(0, totalPeriodSeconds - remainingSeconds)
        if requireElapsedTime && elapsed < 1 {
            return
        }

        let currentTime = now ?? nowProvider()
        let durationSeconds = max(0, Int(elapsed.rounded()))
        let startedAt = activePeriodStartedAt ?? currentTime.addingTimeInterval(-TimeInterval(durationSeconds))
        let pauses = finalizedPauseIntervals(closingAt: currentTime)

        let payload = CompletedSessionPayload(
            taskNameSnapshot: task.name,
            phase: phase,
            startedAt: startedAt,
            endedAt: currentTime,
            durationSeconds: durationSeconds,
            wasEndedEarly: true,
            wasSkipped: true,
            notes: trimmedSessionNotes,
            pauseIntervals: pauses,
            linkedFocusSessionID: phase == .shortRest ? activeLinkedFocusSessionID : nil
        )
        onRecordSession?(payload)
    }

    private func transition(
        to nextPhase: TimerPhase,
        for task: TaskDescriptor,
        autoStart: Bool,
        linkedFocusSessionID: UUID? = nil,
        at now: Date
    ) {
        phase = nextPhase
        activePeriodStartedAt = nil
        activePauseStartedAt = nil
        recordedPauseIntervals = []
        activeLinkedFocusSessionID = linkedFocusSessionID
        sessionNotes = ""
        let nextDuration = duration(for: nextPhase, task: task)
        totalPeriodSeconds = nextDuration
        remainingSeconds = nextDuration
        runState = .paused

        if autoStart {
            play(at: now)
        }
    }

    private func loadTaskFresh(_ task: TaskDescriptor) {
        selectedTask = task
        phase = .focus
        runState = .paused
        activePeriodStartedAt = nil
        activePauseStartedAt = nil
        recordedPauseIntervals = []
        activeLinkedFocusSessionID = nil
        sessionNotes = ""
        totalPeriodSeconds = task.workDuration
        remainingSeconds = task.workDuration
    }

    private func clearSelectedTask() {
        selectedTask = nil
        phase = .focus
        runState = .paused
        activePeriodStartedAt = nil
        activePauseStartedAt = nil
        recordedPauseIntervals = []
        activeLinkedFocusSessionID = nil
        sessionNotes = ""
        totalPeriodSeconds = 25 * 60
        remainingSeconds = 25 * 60
    }

    private func restore(snapshot: TimerSnapshot, task: TaskDescriptor) {
        selectedTask = task
        phase = snapshot.phase
        runState = .paused
        let validTotal = snapshot.totalPeriodSeconds > 0
            ? snapshot.totalPeriodSeconds
            : duration(for: snapshot.phase, task: task)
        totalPeriodSeconds = validTotal
        remainingSeconds = min(validTotal, max(0, snapshot.remainingSeconds))
        activePeriodStartedAt = snapshot.activeFocusStartedAt
        recordedPauseIntervals = snapshot.pauseIntervals
        if snapshot.activeFocusStartedAt != nil {
            activePauseStartedAt = snapshot.activePauseStartedAt ?? snapshot.savedAt
        } else {
            activePauseStartedAt = nil
        }
        activeLinkedFocusSessionID = snapshot.linkedFocusSessionID
        sessionNotes = snapshot.sessionNotes
    }

    private func duration(for phase: TimerPhase, task: TaskDescriptor) -> TimeInterval {
        switch phase {
        case .focus:
            return task.workDuration
        case .shortRest:
            return task.restDuration
        case .longRest:
            return preferences.longBreakConfiguration.duration
        }
    }

    private func syncLiveRemainingIfRunning(at now: Date? = nil) {
        guard case .running(let endDate) = runState else { return }
        remainingSeconds = max(0, endDate.timeIntervalSince(now ?? nowProvider()))
    }

    private func startTickLoop() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { break }
                self?.tick()
                if self?.isRunning != true {
                    break
                }
            }
        }
    }

    private func stopTickLoop() {
        tickTask?.cancel()
        tickTask = nil
    }
}
