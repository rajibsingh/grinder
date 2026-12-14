import SwiftUI

struct TaskEditorWindowView: View {
    let coordinator: AppCoordinator
    let request: TaskEditorRequest

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isTitleFocused: Bool

    @State private var name: String = ""
    @State private var workMinutesText: String = "25"
    @State private var restMinutesText: String = "5"
    @State private var hasLoaded = false

    private var isEditing: Bool {
        if case .edit = request { return true }
        return false
    }

    private var parsedWorkMinutes: Int? {
        guard let value = Int(workMinutesText.trimmingCharacters(in: .whitespaces)), value > 0 else {
            return nil
        }
        return value
    }

    private var parsedRestMinutes: Int? {
        guard let value = Int(restMinutesText.trimmingCharacters(in: .whitespaces)), value > 0 else {
            return nil
        }
        return value
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && parsedWorkMinutes != nil
            && parsedRestMinutes != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            editableTitleHeader

            VStack(spacing: 12) {
                durationRow(
                    title: "Work Period",
                    text: $workMinutesText
                )

                Divider()

                durationRow(
                    title: "Rest Period",
                    text: $restMinutesText
                )
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.quaternary.opacity(0.45))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.separator.opacity(0.45), lineWidth: 0.75)
            )

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(isEditing ? "Save" : "Create") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(minWidth: 330, idealWidth: 360, minHeight: 230, idealHeight: 245)
        .navigationTitle(isEditing ? "Edit Task" : "New Task")
        .onAppear(perform: loadInitialValues)
    }

    private var editableTitleHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(
                isEditing ? "Task Name" : "New Task",
                text: $name,
                prompt: Text(isEditing ? "Task Name" : "New Task")
            )
            .textFieldStyle(.plain)
            .font(.title2.weight(.semibold))
            .focused($isTitleFocused)
            .accessibilityLabel("Task Name")

            Rectangle()
                .fill(isTitleFocused ? Color.accentColor : Color.secondary.opacity(0.3))
                .frame(height: isTitleFocused ? 1.5 : 1)
                .animation(.easeInOut(duration: 0.15), value: isTitleFocused)
        }
    }

    private func durationRow(title: String, text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.body)

            Spacer()

            TextField("25", text: text)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 72)

            Text("minutes")
                .foregroundStyle(.secondary)
                .font(.caption)
                .frame(width: 50, alignment: .leading)
        }
    }

    private func loadInitialValues() {
        guard !hasLoaded else { return }
        hasLoaded = true
        if case .edit(let id) = request,
           let existing = coordinator.taskDescriptor(byID: id) {
            name = existing.name
            workMinutesText = "\(existing.workMinutes)"
            restMinutesText = "\(existing.restMinutes)"
        }
        isTitleFocused = true
    }

    private func save() {
        guard let work = parsedWorkMinutes, let rest = parsedRestMinutes else { return }
        switch request {
        case .create:
            coordinator.createTask(name: name, workMinutes: work, restMinutes: rest)
        case .edit(let id):
            coordinator.updateTask(id: id, name: name, workMinutes: work, restMinutes: rest)
        }
        dismiss()
    }
}
