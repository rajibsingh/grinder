import Foundation
import SwiftData

@MainActor
final class SessionRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    @discardableResult
    func record(
        id: UUID = UUID(),
        taskNameSnapshot: String,
        phase: TimerPhase = .focus,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        wasEndedEarly: Bool,
        wasSkipped: Bool = false,
        notes: String = "",
        pauseIntervals: [PauseInterval] = [],
        linkedFocusSessionID: UUID? = nil
    ) -> FocusSession {
        let session = FocusSession(
            id: id,
            taskNameSnapshot: taskNameSnapshot,
            phase: phase,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: max(0, durationSeconds),
            wasEndedEarly: wasEndedEarly,
            wasSkipped: wasSkipped,
            notes: notes,
            pauseIntervals: pauseIntervals,
            linkedFocusSessionID: linkedFocusSessionID
        )
        modelContext.insert(session)
        saveContext()
        return session
    }

    func fetchSessions(from startDate: Date, to endDate: Date) -> [FocusSession] {
        let predicate = #Predicate<FocusSession> { session in
            session.startedAt >= startDate && session.startedAt < endDate
        }
        let descriptor = FetchDescriptor<FocusSession>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.startedAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func fetchSessions(onDay date: Date, calendar: Calendar = .current) -> [FocusSession] {
        let startOfDay = calendar.startOfDay(for: date)
        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            return []
        }
        return fetchSessions(from: startOfDay, to: nextDay)
    }

    func fetchSessions(inMonthContaining date: Date, calendar: Calendar = .current) -> [FocusSession] {
        let components = calendar.dateComponents([.year, .month], from: date)
        guard
            let startOfMonth = calendar.date(from: components),
            let nextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth)
        else {
            return []
        }
        return fetchSessions(from: startOfMonth, to: nextMonth)
    }

    func updateNotes(id: UUID, notes: String) {
        let predicate = #Predicate<FocusSession> { $0.id == id }
        var descriptor = FetchDescriptor<FocusSession>(predicate: predicate)
        descriptor.fetchLimit = 1
        guard let session = (try? modelContext.fetch(descriptor))?.first else { return }
        session.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        saveContext()
    }

    func delete(id: UUID) {
        let predicate = #Predicate<FocusSession> { $0.id == id }
        var descriptor = FetchDescriptor<FocusSession>(predicate: predicate)
        descriptor.fetchLimit = 1
        guard let session = (try? modelContext.fetch(descriptor))?.first else { return }
        modelContext.delete(session)
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
