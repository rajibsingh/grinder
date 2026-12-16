import Foundation

/// Half-open time interval `[start, end)` on the Planner timeline.
struct TimeRange: Equatable, Hashable, Sendable {
    let start: Date
    let end: Date

    init(start: Date, end: Date) {
        self.start = start
        self.end = max(start, end)
    }

    var duration: TimeInterval {
        max(0, end.timeIntervalSince(start))
    }

    var isEmpty: Bool {
        duration <= 0
    }

    func intersects(_ other: TimeRange) -> Bool {
        start < other.end && end > other.start
    }

    func contains(_ date: Date) -> Bool {
        date >= start && date < end
    }

    func clamped(to bounds: TimeRange) -> TimeRange? {
        let clampedStart = max(start, bounds.start)
        let clampedEnd = min(end, bounds.end)
        guard clampedEnd > clampedStart else { return nil }
        return TimeRange(start: clampedStart, end: clampedEnd)
    }
}

enum PlannerSegmentKind: Equatable, Hashable, Sendable {
    case focus
    case shortRest
    case longBreak
    case pause
}

/// Visual slice inside a single Pomodoro timeline block (Focus, attached Short Rest, Long Break, or Pause band).
struct PlannerBlockSegment: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let kind: PlannerSegmentKind
    let start: Date
    let end: Date
    let isProjected: Bool

    var duration: TimeInterval {
        max(0, end.timeIntervalSince(start))
    }
}

/// Immutable display model for a Pomodoro block on the Planner timeline.
/// Focus + attached Short Rest share one unified block; Long Breaks render as their own separate block.
struct PlannerPomodoroBlock: Identifiable, Equatable, Sendable {
    let id: String
    let taskName: String
    let isLongBreak: Bool
    let isLive: Bool
    let isPaused: Bool
    let start: Date
    let end: Date
    let segments: [PlannerBlockSegment]
    let focusSession: FocusSessionRecord?
    let shortRestSession: FocusSessionRecord?
    let longBreakSession: FocusSessionRecord?
    let liveProjection: LiveTimerProjection?

    var timeRange: TimeRange {
        TimeRange(start: start, end: end)
    }
}
