import Foundation

/// Serializable paused timer state persisted across app quit and relaunch.
struct TimerSnapshot: Codable, Equatable, Sendable {
    let taskID: UUID
    let phase: TimerPhase
    let remainingSeconds: TimeInterval
    let totalPeriodSeconds: TimeInterval
    let elapsedFocusSeconds: TimeInterval
    let activeFocusStartedAt: Date?
    let sessionNotes: String
    let savedAt: Date

    init(
        taskID: UUID,
        phase: TimerPhase,
        remainingSeconds: TimeInterval,
        totalPeriodSeconds: TimeInterval,
        elapsedFocusSeconds: TimeInterval,
        activeFocusStartedAt: Date?,
        sessionNotes: String = "",
        savedAt: Date
    ) {
        self.taskID = taskID
        self.phase = phase
        self.remainingSeconds = remainingSeconds
        self.totalPeriodSeconds = totalPeriodSeconds
        self.elapsedFocusSeconds = elapsedFocusSeconds
        self.activeFocusStartedAt = activeFocusStartedAt
        self.sessionNotes = sessionNotes
        self.savedAt = savedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.taskID = try container.decode(UUID.self, forKey: .taskID)
        self.phase = try container.decode(TimerPhase.self, forKey: .phase)
        self.remainingSeconds = try container.decode(TimeInterval.self, forKey: .remainingSeconds)
        self.totalPeriodSeconds = try container.decode(TimeInterval.self, forKey: .totalPeriodSeconds)
        self.elapsedFocusSeconds = try container.decode(TimeInterval.self, forKey: .elapsedFocusSeconds)
        self.activeFocusStartedAt = try container.decodeIfPresent(Date.self, forKey: .activeFocusStartedAt)
        self.sessionNotes = try container.decodeIfPresent(String.self, forKey: .sessionNotes) ?? ""
        self.savedAt = try container.decode(Date.self, forKey: .savedAt)
    }
}
