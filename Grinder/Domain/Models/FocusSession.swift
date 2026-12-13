import Foundation
import SwiftData

/// Immutable, value-type representation of a recorded session (Focus, Rest, or Long Break)
/// for reporting and testing.
struct FocusSessionRecord: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    let taskNameSnapshot: String
    let phase: TimerPhase
    let startedAt: Date
    let endedAt: Date
    let durationSeconds: Int
    let wasEndedEarly: Bool
    let wasSkipped: Bool
    let notes: String

    var isFocus: Bool { phase.isFocus }
    var isRest: Bool { phase.isRest }
}

/// Persisted timer session (Focus, Rest, or Long Break).
/// Stores a snapshot of the task name so renaming or deleting tasks never alters historical reports.
/// Newly added properties carry default values for automatic SwiftData lightweight migration.
@Model
final class FocusSession {
    var id: UUID
    var taskNameSnapshot: String
    var phaseRawValue: String = TimerPhase.focus.rawValue
    var startedAt: Date
    var endedAt: Date
    var durationSeconds: Int
    var wasEndedEarly: Bool
    var wasSkipped: Bool = false
    var notes: String = ""

    init(
        id: UUID = UUID(),
        taskNameSnapshot: String,
        phase: TimerPhase = .focus,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        wasEndedEarly: Bool,
        wasSkipped: Bool = false,
        notes: String = ""
    ) {
        self.id = id
        self.taskNameSnapshot = taskNameSnapshot
        self.phaseRawValue = phase.rawValue
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = max(0, durationSeconds)
        self.wasEndedEarly = wasEndedEarly
        self.wasSkipped = wasSkipped
        self.notes = notes
    }

    var phase: TimerPhase {
        TimerPhase(rawValue: phaseRawValue) ?? .focus
    }

    var record: FocusSessionRecord {
        FocusSessionRecord(
            id: id,
            taskNameSnapshot: taskNameSnapshot,
            phase: phase,
            startedAt: startedAt,
            endedAt: endedAt,
            durationSeconds: durationSeconds,
            wasEndedEarly: wasEndedEarly,
            wasSkipped: wasSkipped,
            notes: notes
        )
    }
}
