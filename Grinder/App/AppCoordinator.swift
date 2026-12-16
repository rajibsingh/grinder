import Foundation
import SwiftData

enum SceneID {
    static let main = "main-timer"
    static let planner = "planner"
    static let taskEditor = "task-editor"
    static let dayReport = "day-report"
    static let pastReports = "past-reports"
}

enum TaskEditorRequest: Codable, Hashable, Sendable {
    case create
    case edit(UUID)
}

/// Thin composition root wiring repositories, timer engine, Planner collision resolution,
/// and macOS system services.
@MainActor
@Observable
final class AppCoordinator {
    let modelContainer: ModelContainer
    let preferences: PreferencesStore
    let longBreakTracker: LongBreakTracker
    let timerEngine: PomodoroTimerEngine
    let soundService: SoundService
    let notificationService: NotificationService
    let launchAtLoginService: LaunchAtLoginService
    let hotKeyService: GlobalHotKeyService
    let windowController: MainWindowController

    private let taskRepository: TaskRepository
    private let sessionRepository: SessionRepository
    private let manualBlockRepository: ManualBlockRepository
    private let lifecycleMonitor: SystemLifecycleMonitor

    private(set) var tasks: [TaskDescriptor] = []
    private(set) var sessionsRevision: Int = 0
    private(set) var manualBlocksRevision: Int = 0

    init(
        modelContainer: ModelContainer? = nil,
        defaults: UserDefaults = .standard
    ) {
        let container: ModelContainer
        if let modelContainer {
            container = modelContainer
        } else {
            let schema = Schema([PomodoroTask.self, FocusSession.self, ManualTimeBlock.self])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            do {
                container = try ModelContainer(for: schema, configurations: [config])
            } catch {
                let fallback = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                container = try! ModelContainer(for: schema, configurations: [fallback])
            }
        }
        self.modelContainer = container

        let soundService = SoundService()
        let defaultSound = soundService.availableSystemSounds.contains("Glass")
            ? "Glass"
            : (soundService.availableSystemSounds.first ?? "Glass")

        self.soundService = soundService
        self.preferences = PreferencesStore(defaults: defaults, defaultSoundName: defaultSound)
        self.longBreakTracker = LongBreakTracker(defaults: defaults)
        self.taskRepository = TaskRepository(modelContext: container.mainContext)
        self.sessionRepository = SessionRepository(modelContext: container.mainContext)
        self.manualBlockRepository = ManualBlockRepository(modelContext: container.mainContext)
        self.notificationService = NotificationService()
        self.launchAtLoginService = LaunchAtLoginService()
        self.hotKeyService = GlobalHotKeyService()
        self.lifecycleMonitor = SystemLifecycleMonitor()
        self.windowController = MainWindowController()

        let snapshotStore = UserDefaultsTimerSnapshotStore(defaults: defaults)
        self.timerEngine = PomodoroTimerEngine(
            preferences: preferences,
            longBreakTracker: longBreakTracker,
            snapshotStore: snapshotStore
        )

        wireDependencies()
        bootstrap()
    }

    // MARK: - Task Actions

    func taskDescriptor(byID id: UUID) -> TaskDescriptor? {
        tasks.first { $0.id == id }
    }

    func createTask(name: String, workMinutes: Int, restMinutes: Int) {
        let created = taskRepository.create(name: name, workMinutes: workMinutes, restMinutes: restMinutes)
        refreshTasks()
        timerEngine.selectTask(created.descriptor)
    }

    func updateTask(id: UUID, name: String, workMinutes: Int, restMinutes: Int) {
        guard let updated = taskRepository.update(
            id: id,
            name: name,
            workMinutes: workMinutes,
            restMinutes: restMinutes
        ) else { return }
        refreshTasks()
        timerEngine.handleTaskUpdated(updated.descriptor)
    }

    func deleteTask(id: UUID) {
        taskRepository.delete(id: id)
        refreshTasks()
        timerEngine.handleTaskDeleted(id: id, remainingTasks: tasks)
    }

    func selectTask(_ task: TaskDescriptor) {
        timerEngine.selectTask(task)
    }

    // MARK: - Window & Preferences Actions

    func togglePin() {
        preferences.alwaysOnTop.toggle()
    }

    func previewSound(named name: String) {
        soundService.play(named: name)
    }

    // MARK: - Planner Queries & Mutations

    func plannerPomodoroBlocks(
        forDay date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [PlannerPomodoroBlock] {
        let sessions = sessionRepository.fetchSessions(onDay: date, calendar: calendar).map(\.record)
        let liveProjection = calendar.isDate(date, inSameDayAs: now)
            ? timerEngine.liveBlockProjection(at: now)
            : nil
        return PlannerTimelineBuilder.buildPomodoroBlocks(
            forDay: date,
            now: now,
            sessions: sessions,
            liveProjection: liveProjection,
            calendar: calendar
        )
    }

    func manualBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlockRecord] {
        manualBlockRepository.fetchBlocks(onDay: date, calendar: calendar).map(\.record)
    }

    @discardableResult
    func createManualBlock(
        title: String = "Untitled",
        startedAt: Date,
        endedAt: Date
    ) -> ManualTimeBlockRecord {
        let created = manualBlockRepository.create(
            title: title,
            startedAt: startedAt,
            endedAt: endedAt
        )
        manualBlocksRevision += 1
        return created.record
    }

    func updateManualBlock(
        id: UUID,
        title: String? = nil,
        startedAt: Date? = nil,
        endedAt: Date? = nil
    ) {
        guard manualBlockRepository.update(
            id: id,
            title: title,
            startedAt: startedAt,
            endedAt: endedAt
        ) != nil else { return }
        manualBlocksRevision += 1
    }

    func updateManualBlockTitle(id: UUID, title: String) {
        updateManualBlock(id: id, title: title)
    }

    func deleteManualBlock(id: UUID) {
        manualBlockRepository.delete(id: id)
        manualBlocksRevision += 1
    }

    /// Checks whether the currently active (running or paused-stretched) Pomodoro block
    /// collides with any upcoming manual block and pushes/cascades manual blocks forward.
    func resolveCollisionsForActiveProjection(_ projection: LiveTimerProjection, calendar: Calendar = .current) {
        let dayStart = calendar.startOfDay(for: projection.startedAt)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return }

        let existingBlocks = manualBlockRepository.fetchBlocks(onDay: projection.startedAt, calendar: calendar)
            .map(\.record)
        guard !existingBlocks.isEmpty else { return }

        let pomodoroRange = TimeRange(start: projection.startedAt, end: projection.projectedFullEnd)
        let resolution = PlannerCollisionResolver.resolvePomodoroPush(
            pomodoroRange: pomodoroRange,
            manualBlocks: existingBlocks,
            dayEnd: dayEnd
        )

        guard resolution.hasChanges else { return }
        manualBlockRepository.applyMutationBatch(
            updated: resolution.updatedBlocks,
            created: resolution.createdNextDayBlocks
        )
        manualBlocksRevision += 1
    }

    func syncPausedStretchCollisionsIfNeeded(at now: Date = Date()) {
        guard let projection = timerEngine.liveBlockProjection(at: now), projection.isPaused else {
            return
        }
        resolveCollisionsForActiveProjection(projection)
    }

    // MARK: - Report Queries & Mutations

    func dayReport(for date: Date, asOf now: Date = Date()) -> DailyReportSummary {
        let sessions = sessionRepository.fetchSessions(onDay: date).map(\.record)
        let blocks = manualBlockRepository.fetchBlocks(onDay: date).map(\.record)
        return ReportAggregator.summarizeDay(
            date: date,
            sessions: sessions,
            manualBlocks: blocks,
            asOf: now
        )
    }

    func activeDayNumbers(inMonthContaining date: Date, asOf now: Date = Date()) -> Set<Int> {
        let sessions = sessionRepository.fetchSessions(inMonthContaining: date).map(\.record)
        let blocks = manualBlockRepository.fetchBlocks(inMonthContaining: date).map(\.record)
        return ReportAggregator.activeDayNumbers(
            for: sessions,
            manualBlocks: blocks,
            asOf: now,
            inMonthContaining: date
        )
    }

    func updateSessionNotes(id: UUID, notes: String) {
        sessionRepository.updateNotes(id: id, notes: notes)
        sessionsRevision += 1
    }

    func deleteSession(id: UUID) {
        sessionRepository.delete(id: id)
        sessionsRevision += 1
    }

    // MARK: - Private Setup

    private func wireDependencies() {
        timerEngine.onRecordSession = { [weak self] payload in
            guard let self else { return }
            self.sessionRepository.record(
                id: payload.id,
                taskNameSnapshot: payload.taskNameSnapshot,
                phase: payload.phase,
                startedAt: payload.startedAt,
                endedAt: payload.endedAt,
                durationSeconds: payload.durationSeconds,
                wasEndedEarly: payload.wasEndedEarly,
                wasSkipped: payload.wasSkipped,
                notes: payload.notes,
                pauseIntervals: payload.pauseIntervals,
                linkedFocusSessionID: payload.linkedFocusSessionID
            )
            self.sessionsRevision += 1
        }

        timerEngine.onProjectedBlockActive = { [weak self] projection in
            self?.resolveCollisionsForActiveProjection(projection)
        }

        timerEngine.onPeriodCompleted = { [weak self] completedPhase, nextPhase in
            guard let self else { return }
            let soundName = completedPhase.isFocus
                ? self.preferences.focusSoundName
                : self.preferences.restSoundName
            self.soundService.play(named: soundName)

            if self.preferences.notificationsEnabled {
                let taskName = self.timerEngine.selectedTask?.name
                Task { @MainActor in
                    let authorized = await self.notificationService.requestAuthorizationIfNeeded()
                    if authorized {
                        self.notificationService.sendPeriodCompletedNotification(
                            completedPhase: completedPhase,
                            nextPhase: nextPhase,
                            taskName: taskName
                        )
                    }
                }
            }
        }

        preferences.onAlwaysOnTopChanged = { [weak self] enabled in
            self?.windowController.applyAlwaysOnTop(enabled)
        }

        preferences.onShortcutsChanged = { [weak self] shortcuts in
            self?.registerHotKeys(shortcuts)
        }

        lifecycleMonitor.start(
            onSleep: { [weak self] in
                self?.timerEngine.handleSystemSleep()
            },
            onTerminate: { [weak self] in
                self?.timerEngine.handleAppWillTerminate()
            }
        )
    }

    private func bootstrap() {
        let seeded = taskRepository.seedDefaultTaskIfNeeded()
        tasks = seeded.map(\.descriptor)
        timerEngine.bootstrap(with: tasks)
        registerHotKeys(preferences.shortcuts)
    }

    private func refreshTasks() {
        tasks = taskRepository.fetchAll().map(\.descriptor)
    }

    private func registerHotKeys(_ shortcuts: [HotKeyAction: HotKeyShortcut]) {
        hotKeyService.register(shortcuts: shortcuts) { [weak self] action in
            self?.handleHotKeyAction(action)
        }
    }

    private func handleHotKeyAction(_ action: HotKeyAction) {
        switch action {
        case .playPause:
            timerEngine.togglePlayPause()
        case .restart:
            timerEngine.restartPeriod()
        case .fastForward:
            timerEngine.fastForward()
        case .toggleWindow:
            windowController.toggleVisibility()
        case .togglePin:
            togglePin()
        }
    }
}
