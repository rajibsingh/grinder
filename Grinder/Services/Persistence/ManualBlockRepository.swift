import Foundation
import SwiftData

@MainActor
final class ManualBlockRepository {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    @discardableResult
    func create(
        id: UUID = UUID(),
        title: String = "Untitled",
        startedAt: Date,
        endedAt: Date,
        createdAt: Date = Date()
    ) -> ManualTimeBlock {
        let block = ManualTimeBlock(
            id: id,
            title: title,
            startedAt: startedAt,
            endedAt: endedAt,
            createdAt: createdAt
        )
        modelContext.insert(block)
        saveContext()
        return block
    }

    func fetchBlocks(from startDate: Date, to endDate: Date) -> [ManualTimeBlock] {
        let predicate = #Predicate<ManualTimeBlock> { block in
            block.startedAt >= startDate && block.startedAt < endDate
        }
        let descriptor = FetchDescriptor<ManualTimeBlock>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.startedAt, order: .forward)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    func fetchBlocks(onDay date: Date, calendar: Calendar = .current) -> [ManualTimeBlock] {
        let startOfDay = calendar.startOfDay(for: date)
        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            return []
        }
        return fetchBlocks(from: startOfDay, to: nextDay)
    }

    func fetchBlocks(inMonthContaining date: Date, calendar: Calendar = .current) -> [ManualTimeBlock] {
        let components = calendar.dateComponents([.year, .month], from: date)
        guard
            let startOfMonth = calendar.date(from: components),
            let nextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth)
        else {
            return []
        }
        return fetchBlocks(from: startOfMonth, to: nextMonth)
    }

    func block(byID id: UUID) -> ManualTimeBlock? {
        let predicate = #Predicate<ManualTimeBlock> { $0.id == id }
        var descriptor = FetchDescriptor<ManualTimeBlock>(predicate: predicate)
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    @discardableResult
    func update(id: UUID, title: String? = nil, startedAt: Date? = nil, endedAt: Date? = nil) -> ManualTimeBlock? {
        guard let existing = block(byID: id) else { return nil }
        if let title {
            existing.title = ManualTimeBlockRecord.normalizedTitle(title)
        }
        if let startedAt {
            existing.startedAt = startedAt
        }
        if let endedAt {
            existing.endedAt = max(existing.startedAt, endedAt)
        }
        saveContext()
        return existing
    }

    func delete(id: UUID) {
        guard let existing = block(byID: id) else { return }
        modelContext.delete(existing)
        saveContext()
    }

    /// Atomically applies push-forward updates, deletions (if a block collapsed to 0),
    /// and newly split next-day manual blocks in a single persistence save.
    func applyMutationBatch(
        updated: [ManualTimeBlockRecord],
        created: [ManualTimeBlockRecord],
        deletedIDs: [UUID] = []
    ) {
        for record in updated {
            if let existing = block(byID: record.id) {
                existing.title = record.title
                existing.startedAt = record.startedAt
                existing.endedAt = record.endedAt
            }
        }
        for id in deletedIDs {
            if let existing = block(byID: id) {
                modelContext.delete(existing)
            }
        }
        for record in created {
            let block = ManualTimeBlock(
                id: record.id,
                title: record.title,
                startedAt: record.startedAt,
                endedAt: record.endedAt,
                createdAt: record.createdAt
            )
            modelContext.insert(block)
        }
        saveContext()
    }

    private func saveContext() {
        try? modelContext.save()
    }
}
