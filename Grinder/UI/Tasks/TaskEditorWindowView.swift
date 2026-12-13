import SwiftUI

struct TaskEditorWindowView: View {
    let coordinator: AppCoordinator
    let request: TaskEditorRequest

    @Environment(\.dismiss) private var dismiss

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
            Text(isEditing ? "Edit Task" : "New Task")
                .font(.title3)
                .fontWeight(.semibold)

            Form {
                TextField("Task Name", text: $name, prompt: Text("e.g. Deep Work"))

                HStack {
                    TextField("Work Period (min)", text: $workMinutesText)
                        .monospacedDigit()
                    Text("minutes")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }

                HStack {
                    TextField("Rest Period (min)", text: $restMinutesText)
                        .monospacedDigit()
                    Text("minutes")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                }
            }
            .formStyle(.grouped)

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
        .frame(minWidth: 320, idealWidth: 350, minHeight: 230)
        .onAppear(perform: loadInitialValues)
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
