import SwiftUI

struct MainTimerView: View {
    let coordinator: AppCoordinator

    @Environment(\.openWindow) private var openWindow
    @State private var hasAutoOpenedPlanner = false

    private var engine: PomodoroTimerEngine { coordinator.timerEngine }
    private var preferences: PreferencesStore { coordinator.preferences }
    private var activeColor: Color { preferences.activeColor(for: engine.phase) }

    var body: some View {
        VStack(spacing: 12) {
            topBar

            if engine.selectedTask == nil {
                emptyTaskPrompt
            } else {
                timerSection
                sessionNoteField
            }

            TimerControlsView(
                isRunning: engine.isRunning,
                primaryButtonTitle: engine.primaryControlTitle,
                isEnabled: engine.selectedTask != nil,
                activeColor: activeColor,
                onRestart: { engine.restartPeriod() },
                onTogglePlayPause: { engine.togglePlayPause() },
                onFastForward: { engine.fastForward() }
            )

            Divider()

            ReportsFooterView(
                onOpenPlanner: {
                    openWindow(id: SceneID.planner)
                },
                onOpenTodayReport: {
                    let today = Calendar.current.startOfDay(for: Date())
                    openWindow(id: SceneID.dayReport, value: today)
                },
                onOpenPastReports: {
                    openWindow(id: SceneID.pastReports)
                }
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(minWidth: 276, idealWidth: 300, minHeight: 368, idealHeight: 396)
        .background(
            MainWindowAccessor(
                controller: coordinator.windowController,
                alwaysOnTop: preferences.alwaysOnTop
            )
        )
        .onAppear {
            if !hasAutoOpenedPlanner {
                hasAutoOpenedPlanner = true
                openWindow(id: SceneID.planner)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            TaskDropdownView(
                tasks: coordinator.tasks,
                selectedTask: engine.selectedTask,
                onSelect: { coordinator.selectTask($0) },
                onCreateNew: { openWindow(id: SceneID.taskEditor, value: TaskEditorRequest.create) },
                onEdit: { openWindow(id: SceneID.taskEditor, value: TaskEditorRequest.edit($0.id)) },
                onDelete: { coordinator.deleteTask(id: $0.id) }
            )

            Button {
                coordinator.togglePin()
            } label: {
                Image(systemName: preferences.alwaysOnTop ? "pin.fill" : "pin.slash")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(preferences.alwaysOnTop ? activeColor : .secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(preferences.alwaysOnTop ? activeColor.opacity(0.14) : Color.primary.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)
            .help(preferences.alwaysOnTop ? "Pinned on top (click to unpin)" : "Not pinned (click to keep on top)")
        }
    }

    private var timerSection: some View {
        HStack(spacing: 16) {
            phaseIndicatorColumn
            Spacer(minLength: 4)
            CircularProgressRing(
                progress: engine.progress,
                remainingTimeText: engine.formattedRemainingTime,
                activeColor: activeColor
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(activeColor.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(activeColor.opacity(0.28), lineWidth: 1)
        )
    }

    private var phaseIndicatorColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let taskName = engine.selectedTask?.name {
                Text(taskName)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .truncationMode(.tail)
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(activeColor)
                    .frame(width: 8, height: 8)

                Text(engine.phase.displayTitle)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary)
            }

            Label(
                engine.phase.isFocus ? "Stay focused" : "Take a breather",
                systemImage: engine.phase.systemImageName
            )
            .font(.caption)
            .foregroundStyle(activeColor)

            if preferences.longBreakEnabled {
                longBreakDots
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sessionNoteField: some View {
        @Bindable var bindableEngine = engine
        return HStack(spacing: 6) {
            Image(systemName: "note.text")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("Add session note…", text: $bindableEngine.sessionNotes)
                .textFieldStyle(.plain)
                .font(.caption)
                .onSubmit {
                    engine.persistSnapshot()
                }

            if !engine.sessionNotes.isEmpty {
                Button {
                    engine.sessionNotes = ""
                    engine.persistSnapshot()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear note")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.quaternary.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(.separator.opacity(0.4), lineWidth: 0.75)
        )
    }

    private var longBreakDots: some View {
        let total = max(1, preferences.sessionsBeforeLongBreak)
        let filled = min(total, coordinator.longBreakTracker.focusSessionsSinceLastLongBreak)
        return HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { index in
                Circle()
                    .fill(index < filled ? activeColor : activeColor.opacity(0.22))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.top, 2)
        .help("\(filled) of \(total) focus sessions toward long break")
    }

    private var emptyTaskPrompt: some View {
        VStack(spacing: 10) {
            Image(systemName: "timer")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Create a task to start focusing")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("New Task…") {
                openWindow(id: SceneID.taskEditor, value: TaskEditorRequest.create)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 16)
    }
}
