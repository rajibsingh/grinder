import Foundation
import SwiftData

@MainActor
final class TaskRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func fetchAll() -> [PomodoroTask] {
        let descriptor = FetchDescriptor<PomodoroTask>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func task(byID id: UUID) -> PomodoroTask? {
        let predicate = #Predicate<PomodoroTask> { $0.id == id }
        var descriptor = FetchDescriptor<PomodoroTask>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    @discardableResult
    func seedDefaultTaskIfNeeded() -> [PomodoroTask] {
        let existing = fetchAll()
        if !existing.isEmpty {
            return existing
        }
        let defaultTask = PomodoroTask(name: "Focus", workMinutes: 25, restMinutes: 5)
        modelContext.insert(defaultTask)
        saveContext()
        return [defaultTask]
    }

    @discardableResult
    func create(name: String, workMinutes: Int, restMinutes: Int) -> PomodoroTask {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let task = PomodoroTask(
            name: trimmed.isEmpty ? "Untitled" : trimmed,
            workMinutes: max(1, workMinutes),
            restMinutes: max(1, restMinutes)
        )
        modelContext.insert(task)
        saveContext()
        return task
    }

    func update(id: UUID, name: String, workMinutes: Int, restMinutes: Int) -> PomodoroTask? {
        guard let task = task(byID: id) else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        task.name = trimmed.isEmpty ? task.name : trimmed
        task.workMinutes = max(1, workMinutes)
        task.restMinutes = max(1, restMinutes)
        saveContext()
        return task
    }

    func delete(id: UUID) {
        guard let task = task(byID: id) else { return }
        modelContext.delete(task)
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
