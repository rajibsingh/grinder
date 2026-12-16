import Foundation

/// Represents a mid-session pause interval recorded during an active Focus or Rest period.
struct PauseInterval: Codable, Equatable, Hashable, Sendable {
    let startedAt: Date
    let endedAt: Date

    init(startedAt: Date, endedAt: Date) {
        self.startedAt = startedAt
        self.endedAt = max(startedAt, endedAt)
    }

    var durationSeconds: Int {
        max(0, Int(endedAt.timeIntervalSince(startedAt).rounded()))
    }
}
