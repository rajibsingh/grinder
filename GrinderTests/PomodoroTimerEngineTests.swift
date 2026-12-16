import Foundation
import Testing
@testable import Grinder

private final class InMemorySnapshotStore: TimerSnapshotStoring, @unchecked Sendable {
    var snapshot: TimerSnapshot?

    func save(_ snapshot: TimerSnapshot) {
        self.snapshot = snapshot
    }

    func load() -> TimerSnapshot? {
        snapshot
    }

    func clear() {
        snapshot = nil
    }
}

@MainActor
@Suite("PomodoroTimerEngine")
struct PomodoroTimerEngineTests {
    private func makeIsolatedDefaults() -> UserDefaults {
        let suiteName = "grinder.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    @Test("Ring fills up as time elapses and primary button cycles Start -> Pause -> Resume -> Start")
    func progressFillsAndPrimaryButtonLabelTransitions() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let snapshotStore = InMemorySnapshotStore()

        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: snapshotStore,
            nowProvider: { now }
        )
        let task = TaskDescriptor(id: UUID(), name: "Coding", workMinutes: 10, restMinutes: 5)
        engine.bootstrap(with: [task])

        #expect(engine.phase == .focus)
        #expect(!engine.isRunning)
        #expect(engine.progress == 0)
        #expect(engine.formattedRemainingTime == "10:00")
        #expect(engine.primaryControlTitle == "Start")

        engine.play()
        #expect(engine.isRunning)
        #expect(engine.primaryControlTitle == "Pause")

        now = now.addingTimeInterval(300) // 5 minutes elapsed
        engine.tick()
        #expect(abs(engine.progress - 0.5) < 0.001)
        #expect(engine.formattedRemainingTime == "05:00")

        engine.pause()
        #expect(!engine.isRunning)
        #expect(engine.primaryControlTitle == "Resume")
        now = now.addingTimeInterval(120) // 2 minutes pass while paused
        #expect(engine.formattedRemainingTime == "05:00")

        engine.restartPeriod()
        #expect(engine.primaryControlTitle == "Start")
    }

    @Test("Back restarts current period, discards elapsed time, logs nothing, and preserves draft note")
    func backDiscardsElapsedAndStaysInSamePhase() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let task = TaskDescriptor(id: UUID(), name: "Writing", workMinutes: 25, restMinutes: 5)
        engine.bootstrap(with: [task])
        engine.sessionNotes = "Drafting outline"
        engine.play()

        now = now.addingTimeInterval(400)
        engine.tick()
        engine.restartPeriod()

        #expect(!engine.isRunning)
        #expect(engine.phase == .focus)
        #expect(engine.remainingSeconds == 25 * 60)
        #expect(engine.sessionNotes == "Drafting outline")
        #expect(recorded.isEmpty)
        #expect(tracker.focusSessionsSinceLastLongBreak == 0)
    }

    @Test("Fast forward logs partial focus and records skipped rest periods (including 0s skips)")
    func fastForwardLogsPartialFocusAndSkippedRests() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        prefs.sessionsBeforeLongBreak = 2
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let task = TaskDescriptor(id: UUID(), name: "Design", workMinutes: 25, restMinutes: 5)
        engine.bootstrap(with: [task])
        engine.sessionNotes = "  Finished wireframes  "
        engine.play()

        now = now.addingTimeInterval(600) // 10 min worked
        engine.fastForward()

        #expect(recorded.count == 1)
        #expect(recorded[0].taskNameSnapshot == "Design")
        #expect(recorded[0].phase == .focus)
        #expect(recorded[0].durationSeconds == 600)
        #expect(recorded[0].wasEndedEarly == true)
        #expect(recorded[0].wasSkipped == false)
        #expect(recorded[0].notes == "Finished wireframes")
        #expect(engine.sessionNotes.isEmpty)
        #expect(engine.phase == .shortRest)
        #expect(!engine.isRunning)
        #expect(tracker.focusSessionsSinceLastLongBreak == 1)

        // Fast forward through short rest after 60s -> logged as skipped shortRest with 60s elapsed
        engine.play()
        now = now.addingTimeInterval(60)
        engine.fastForward()
        #expect(recorded.count == 2)
        #expect(recorded[1].phase == .shortRest)
        #expect(recorded[1].durationSeconds == 60)
        #expect(recorded[1].wasSkipped == true)
        #expect(recorded[1].wasEndedEarly == true)
        #expect(engine.phase == .focus)

        // Second partial focus triggers long break (threshold = 2)
        engine.play()
        now = now.addingTimeInterval(120)
        engine.fastForward()
        #expect(recorded.count == 3)
        #expect(recorded[2].phase == .focus)
        #expect(engine.phase == .longRest)
        #expect(engine.totalPeriodSeconds == TimeInterval(prefs.longBreakMinutes * 60))

        // Skipping long break immediately at 0s -> logged as 0s skipped longRest and resets counter
        engine.fastForward()
        #expect(recorded.count == 4)
        #expect(recorded[3].phase == .longRest)
        #expect(recorded[3].durationSeconds == 0)
        #expect(recorded[3].wasSkipped == true)
        #expect(engine.phase == .focus)
        #expect(tracker.focusSessionsSinceLastLongBreak == 0)
    }

    @Test("Fast forward at 0 elapsed during Focus does not record a phantom focus session")
    func fastForwardAtZeroElapsedFocusDoesNotRecord() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let task = TaskDescriptor(id: UUID(), name: "Focus", workMinutes: 25, restMinutes: 5)
        engine.bootstrap(with: [task])
        engine.fastForward()

        #expect(recorded.isEmpty)
        #expect(engine.phase == .shortRest)
        #expect(tracker.focusSessionsSinceLastLongBreak == 0)
    }

    @Test("Switching tasks mid-focus records partial elapsed time with note and starts new task paused")
    func switchTaskMidFocusRecordsPartialAndStartsPaused() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let taskA = TaskDescriptor(id: UUID(), name: "Task A", workMinutes: 25, restMinutes: 5)
        let taskB = TaskDescriptor(id: UUID(), name: "Task B", workMinutes: 50, restMinutes: 10)
        engine.bootstrap(with: [taskA, taskB])

        engine.sessionNotes = "Refactored auth"
        engine.play()
        now = now.addingTimeInterval(420) // 7 min worked
        engine.selectTask(taskB)

        #expect(recorded.count == 1)
        #expect(recorded[0].taskNameSnapshot == "Task A")
        #expect(recorded[0].phase == .focus)
        #expect(recorded[0].durationSeconds == 420)
        #expect(recorded[0].wasEndedEarly == true)
        #expect(recorded[0].notes == "Refactored auth")

        #expect(engine.selectedTask?.id == taskB.id)
        #expect(engine.phase == .focus)
        #expect(engine.sessionNotes.isEmpty)
        #expect(!engine.isRunning)
        #expect(engine.totalPeriodSeconds == 50 * 60)
        #expect(engine.remainingSeconds == 50 * 60)
        #expect(tracker.focusSessionsSinceLastLongBreak == 1)
    }

    @Test("Natural completion records full focus and rest sessions and honors auto-start preference")
    func naturalCompletionRecordsFocusAndRestSessions() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        prefs.autoStartNextPeriod = true

        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        var completedTransitions: [(TimerPhase, TimerPhase)] = []
        engine.onRecordSession = { recorded.append($0) }
        engine.onPeriodCompleted = { completedTransitions.append(($0, $1)) }

        let task = TaskDescriptor(id: UUID(), name: "Sprint", workMinutes: 1, restMinutes: 1)
        engine.bootstrap(with: [task])
        engine.sessionNotes = "Shipped PR #42"
        engine.play()

        now = now.addingTimeInterval(60)
        engine.tick()

        #expect(recorded.count == 1)
        #expect(recorded[0].phase == .focus)
        #expect(recorded[0].durationSeconds == 60)
        #expect(recorded[0].wasEndedEarly == false)
        #expect(recorded[0].wasSkipped == false)
        #expect(recorded[0].notes == "Shipped PR #42")
        #expect(completedTransitions.count == 1)
        #expect(completedTransitions[0].0 == .focus)
        #expect(completedTransitions[0].1 == .shortRest)
        #expect(engine.phase == .shortRest)
        #expect(engine.isRunning == true)

        // Rest completes naturally
        now = now.addingTimeInterval(60)
        engine.tick()

        #expect(recorded.count == 2)
        #expect(recorded[1].phase == .shortRest)
        #expect(recorded[1].durationSeconds == 60)
        #expect(recorded[1].wasEndedEarly == false)
        #expect(recorded[1].wasSkipped == false)
        #expect(engine.phase == .focus)
    }

    @Test("Quit mid-session persists snapshot including notes and relaunch restores paused timer")
    func quitAndRelaunchRestoresPausedTimerStateAndNotes() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        let snapshotStore = InMemorySnapshotStore()
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)

        let task = TaskDescriptor(id: UUID(), name: "Deep Work", workMinutes: 25, restMinutes: 5)

        let engine1 = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: snapshotStore,
            nowProvider: { now }
        )
        engine1.bootstrap(with: [task])
        engine1.sessionNotes = "Halfway through API tests"
        engine1.play()
        now = now.addingTimeInterval(330) // 5m 30s elapsed
        engine1.handleAppWillTerminate()

        #expect(!engine1.isRunning)
        #expect(snapshotStore.snapshot != nil)

        // Relaunch 1 hour later
        now = now.addingTimeInterval(3600)
        let engine2 = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: snapshotStore,
            nowProvider: { now }
        )
        engine2.bootstrap(with: [task])

        #expect(!engine2.isRunning)
        #expect(engine2.selectedTask?.id == task.id)
        #expect(engine2.phase == .focus)
        #expect(engine2.sessionNotes == "Halfway through API tests")
        #expect(engine2.primaryControlTitle == "Resume")
        #expect(abs(engine2.remainingSeconds - (25 * 60 - 330)) < 0.01)
    }

    @Test("Focus -> Short Rest always auto-starts with linked ID, while Focus -> Long Break waits paused")
    func focusToShortRestAlwaysAutoStartsAndLongBreakWaitsPaused() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        prefs.autoStartNextPeriod = false
        prefs.sessionsBeforeLongBreak = 2

        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        engine.onRecordSession = { recorded.append($0) }

        let task = TaskDescriptor(id: UUID(), name: "Coding", workMinutes: 1, restMinutes: 1)
        engine.bootstrap(with: [task])
        engine.play()

        // First Focus finishes -> Short Rest MUST auto-start even with autoStartNextPeriod == false.
        now = now.addingTimeInterval(60)
        engine.tick()
        #expect(recorded.count == 1)
        let focusID = recorded[0].id
        #expect(engine.phase == .shortRest)
        #expect(engine.isRunning == true)

        // Short Rest finishes -> links to Focus ID, and next Focus waits paused.
        now = now.addingTimeInterval(60)
        engine.tick()
        #expect(recorded.count == 2)
        #expect(recorded[1].phase == .shortRest)
        #expect(recorded[1].linkedFocusSessionID == focusID)
        #expect(engine.phase == .focus)
        #expect(engine.isRunning == false)

        // Second Focus finishes -> Long Break due, must wait paused when autoStartNextPeriod == false.
        engine.play()
        now = now.addingTimeInterval(60)
        engine.tick()
        #expect(engine.phase == .longRest)
        #expect(engine.isRunning == false)
    }

    @Test("Mid-session pauses record pause intervals and stretch live projection")
    func midSessionPausesRecordedAndProjectStretchedEnd() {
        let defaults = makeIsolatedDefaults()
        let prefs = PreferencesStore(defaults: defaults)
        prefs.sessionsBeforeLongBreak = 4

        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let start = now
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let engine = PomodoroTimerEngine(
            preferences: prefs,
            longBreakTracker: tracker,
            snapshotStore: InMemorySnapshotStore(),
            nowProvider: { now }
        )

        var recorded: [CompletedSessionPayload] = []
        var projections: [LiveTimerProjection] = []
        engine.onRecordSession = { recorded.append($0) }
        engine.onProjectedBlockActive = { projections.append($0) }

        let task = TaskDescriptor(id: UUID(), name: "Writing", workMinutes: 10, restMinutes: 5)
        engine.bootstrap(with: [task])
        engine.play()

        // Initial projection projects Focus (10m) + attached Short Rest (5m) = 15m.
        #expect(projections.count == 1)
        #expect(projections[0].projectedFullEnd == start.addingTimeInterval(15 * 60))

        // Work 4 min, pause for 3 min, resume and finish remaining 6 min.
        now = now.addingTimeInterval(4 * 60)
        engine.tick()
        engine.pause()
        let pauseStart = now

        now = now.addingTimeInterval(3 * 60)
        let pausedProjection = engine.liveBlockProjection(at: now)
        #expect(pausedProjection?.isPaused == true)
        #expect(pausedProjection?.pauseIntervals.count == 1)
        #expect(pausedProjection?.projectedPhaseEnd == now.addingTimeInterval(6 * 60))

        engine.play() // resume
        now = now.addingTimeInterval(6 * 60)
        engine.tick()

        #expect(recorded.count == 1)
        #expect(recorded[0].pauseIntervals.count == 1)
        #expect(recorded[0].pauseIntervals[0] == PauseInterval(startedAt: pauseStart, endedAt: pauseStart.addingTimeInterval(3 * 60)))
    }
}
