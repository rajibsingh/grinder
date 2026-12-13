import Foundation
import SwiftData

/// Immutable, value-type projection of a task for pure domain logic and UI rendering.
struct TaskDescriptor: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    let name: String
    let workMinutes: Int
    let restMinutes: Int

    var workDuration: TimeInterval {
        TimeInterval(max(1, workMinutes) * 60)
    }

    var restDuration: TimeInterval {
        TimeInterval(max(1, restMinutes) * 60)
    }

    var summaryLabel: String {
        "\(workMinutes)m / \(restMinutes)m"
    }
}

@Model
final class PomodoroTask {
    var id: UUID
    var name: String
    var workMinutes: Int
    var restMinutes: Int
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        workMinutes: Int,
        restMinutes: Int,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.workMinutes = max(1, workMinutes)
        self.restMinutes = max(1, restMinutes)
        self.createdAt = createdAt
    }

    var descriptor: TaskDescriptor {
        TaskDescriptor(
            id: id,
            name: name,
            workMinutes: workMinutes,
            restMinutes: restMinutes
        )
    }
}
