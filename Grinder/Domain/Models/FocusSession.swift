import Foundation
import SwiftData

/// Immutable, value-type representation of a recorded session (Focus, Rest, or Long Break)
/// for the Planner, Reports, and testing.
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
    let pauseIntervals: [PauseInterval]
    let linkedFocusSessionID: UUID?

    init(
        id: UUID,
        taskNameSnapshot: String,
        phase: TimerPhase,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int,
        wasEndedEarly: Bool,
        wasSkipped: Bool,
        notes: String,
        pauseIntervals: [PauseInterval] = [],
        linkedFocusSessionID: UUID? = nil
    ) {
        self.id = id
        self.taskNameSnapshot = taskNameSnapshot
        self.phase = phase
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = durationSeconds
        self.wasEndedEarly = wasEndedEarly
        self.wasSkipped = wasSkipped
        self.notes = notes
        self.pauseIntervals = pauseIntervals
        self.linkedFocusSessionID = linkedFocusSessionID
    }

    var isFocus: Bool { phase.isFocus }
    var isRest: Bool { phase.isRest }

    var totalPausedSeconds: Int {
        pauseIntervals.reduce(0) { $0 + $1.durationSeconds }
    }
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
    var pauseIntervalsData: Data? = nil
    var linkedFocusSessionID: UUID? = nil

    init(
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
        self.pauseIntervalsData = Self.encodePauseIntervals(pauseIntervals)
        self.linkedFocusSessionID = linkedFocusSessionID
    }

    var phase: TimerPhase {
        TimerPhase(rawValue: phaseRawValue) ?? .focus
    }

    var pauseIntervals: [PauseInterval] {
        get {
            guard let data = pauseIntervalsData else { return [] }
            return (try? JSONDecoder().decode([PauseInterval].self, from: data)) ?? []
        }
        set {
            pauseIntervalsData = Self.encodePauseIntervals(newValue)
        }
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
            notes: notes,
            pauseIntervals: pauseIntervals,
            linkedFocusSessionID: linkedFocusSessionID
        )
    }

    private static func encodePauseIntervals(_ intervals: [PauseInterval]) -> Data? {
        guard !intervals.isEmpty else { return nil }
        return try? JSONEncoder().encode(intervals)
    }
}
