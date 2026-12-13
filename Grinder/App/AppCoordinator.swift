import Foundation
import SwiftData

enum SceneID {
    static let main = "main-timer"
    static let taskEditor = "task-editor"
    static let dayReport = "day-report"
    static let pastReports = "past-reports"
}

enum TaskEditorRequest: Codable, Hashable, Sendable {
    case create
    case edit(UUID)
}

/// Thin composition root wiring repositories, timer engine, and macOS system services.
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
    private let lifecycleMonitor: SystemLifecycleMonitor

    private(set) var tasks: [TaskDescriptor] = []
    private(set) var sessionsRevision: Int = 0

    init(
        modelContainer: ModelContainer? = nil,
        defaults: UserDefaults = .standard
    ) {
        let container: ModelContainer
        if let modelContainer {
            container = modelContainer
        } else {
            let schema = Schema([PomodoroTask.self, FocusSession.self])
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

    // MARK: - Report Queries & Mutations

    func dayReport(for date: Date) -> DailyReportSummary {
        let sessions = sessionRepository.fetchSessions(onDay: date).map(\.record)
        return ReportAggregator.summarizeDay(date: date, sessions: sessions)
    }

    func activeDayNumbers(inMonthContaining date: Date) -> Set<Int> {
        let sessions = sessionRepository.fetchSessions(inMonthContaining: date).map(\.record)
        return ReportAggregator.activeDayNumbers(for: sessions, inMonthContaining: date)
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
                taskNameSnapshot: payload.taskNameSnapshot,
                phase: payload.phase,
                startedAt: payload.startedAt,
                endedAt: payload.endedAt,
                durationSeconds: payload.durationSeconds,
                wasEndedEarly: payload.wasEndedEarly,
                wasSkipped: payload.wasSkipped,
                notes: payload.notes
            )
            self.sessionsRevision += 1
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
