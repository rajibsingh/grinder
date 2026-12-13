import Foundation
import SwiftData
import Testing
@testable import Grinder

@MainActor
@Suite("PersistenceRepositories")
struct PersistenceRepositoryTests {
    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([PomodoroTask.self, FocusSession.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [config])
    }

    @Test("Seeds default 25/5 Focus task once and supports full CRUD")
    func taskRepositorySeedingAndCRUD() throws {
        let container = try makeInMemoryContainer()
        let repo = TaskRepository(modelContext: container.mainContext)

        let seeded = repo.seedDefaultTaskIfNeeded()
        #expect(seeded.count == 1)
        #expect(seeded[0].name == "Focus")
        #expect(seeded[0].workMinutes == 25)
        #expect(seeded[0].restMinutes == 5)

        // Calling seed again does not duplicate.
        let seededAgain = repo.seedDefaultTaskIfNeeded()
        #expect(seededAgain.count == 1)

        let created = repo.create(name: "Reading", workMinutes: 40, restMinutes: 10)
        #expect(repo.fetchAll().count == 2)

        _ = repo.update(id: created.id, name: "Deep Reading", workMinutes: 45, restMinutes: 10)
        let fetched = repo.task(byID: created.id)
        #expect(fetched?.name == "Deep Reading")
        #expect(fetched?.workMinutes == 45)

        repo.delete(id: created.id)
        #expect(repo.fetchAll().count == 1)
    }

    @Test("Historical session reports preserve original task name, phase, skipped flag, and editable notes")
    func sessionSnapshotNotesAndRestFieldsPersist() throws {
        let container = try makeInMemoryContainer()
        let taskRepo = TaskRepository(modelContext: container.mainContext)
        let sessionRepo = SessionRepository(modelContext: container.mainContext)

        let task = taskRepo.create(name: "Original Task", workMinutes: 25, restMinutes: 5)
        let start = Date()
        let recorded = sessionRepo.record(
            taskNameSnapshot: task.name,
            phase: .focus,
            startedAt: start,
            endedAt: start.addingTimeInterval(1500),
            durationSeconds: 1500,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "Initial note"
        )
        let skippedRest = sessionRepo.record(
            taskNameSnapshot: task.name,
            phase: .shortRest,
            startedAt: start.addingTimeInterval(1500),
            endedAt: start.addingTimeInterval(1500),
            durationSeconds: 0,
            wasEndedEarly: true,
            wasSkipped: true,
            notes: ""
        )

        // Rename and then delete the task
        _ = taskRepo.update(id: task.id, name: "Renamed Task", workMinutes: 30, restMinutes: 5)
        taskRepo.delete(id: task.id)

        sessionRepo.updateNotes(id: recorded.id, notes: "  Updated note  ")

        let sessionsToday = sessionRepo.fetchSessions(onDay: start)
        #expect(sessionsToday.count == 2)
        #expect(sessionsToday[0].taskNameSnapshot == "Original Task")
        #expect(sessionsToday[0].phase == .focus)
        #expect(sessionsToday[0].notes == "Updated note")

        #expect(sessionsToday[1].phase == .shortRest)
        #expect(sessionsToday[1].wasSkipped == true)
        #expect(sessionsToday[1].durationSeconds == 0)

        sessionRepo.delete(id: recorded.id)
        sessionRepo.delete(id: skippedRest.id)
        #expect(sessionRepo.fetchSessions(onDay: start).isEmpty)
    }
}
