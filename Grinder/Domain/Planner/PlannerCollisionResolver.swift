import Foundation

enum ManualBlockResizeEdge: Equatable, Sendable {
    case top
    case bottom
}

struct PushResolutionResult: Equatable, Sendable {
    let updatedBlocks: [ManualTimeBlockRecord]
    let createdNextDayBlocks: [ManualTimeBlockRecord]

    var hasChanges: Bool {
        !updatedBlocks.isEmpty || !createdNextDayBlocks.isEmpty
    }
}

/// Pure geometry, 5-minute snapping, non-overlap clamping, floating copy placement,
/// and Pomodoro push-forward / midnight-split resolver for the 24-hour Planner timeline.
enum PlannerCollisionResolver {
    static let snapInterval: TimeInterval = 5 * 60
    static let minimumBlockDuration: TimeInterval = 5 * 60

    static func snapToGrid(_ date: Date, dayStart: Date, dayEnd: Date) -> Date {
        let offset = date.timeIntervalSince(dayStart)
        let snappedOffset = (offset / snapInterval).rounded() * snapInterval
        let candidate = dayStart.addingTimeInterval(snappedOffset)
        return min(dayEnd, max(dayStart, candidate))
    }

    /// Computes all open (unoccupied) gaps inside `[dayStart, dayEnd]`.
    static func openGaps(
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> [TimeRange] {
        let bounds = TimeRange(start: dayStart, end: dayEnd)
        let clipped = occupied
            .compactMap { $0.clamped(to: bounds) }
            .sorted { $0.start < $1.start }

        var merged: [TimeRange] = []
        for range in clipped {
            if let last = merged.last, range.start <= last.end {
                merged[merged.count - 1] = TimeRange(start: last.start, end: max(last.end, range.end))
            } else {
                merged.append(range)
            }
        }

        var gaps: [TimeRange] = []
        var cursor = dayStart
        for range in merged {
            if range.start > cursor {
                gaps.append(TimeRange(start: cursor, end: range.start))
            }
            cursor = max(cursor, range.end)
        }
        if dayEnd > cursor {
            gaps.append(TimeRange(start: cursor, end: dayEnd))
        }
        return gaps
    }

    /// Resolves a drag-to-create selection box clamped to the enclosing open gap,
    /// snapped to 5-minute increments with a 5-minute minimum duration.
    static func clampedCreationRange(
        anchor: Date,
        current: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> TimeRange? {
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)
        guard let gap = gaps.first(where: { anchor >= $0.start && anchor <= $0.end }),
              gap.duration >= minimumBlockDuration else {
            return nil
        }

        let snappedAnchor = min(gap.end, max(gap.start, snapToGrid(anchor, dayStart: dayStart, dayEnd: dayEnd)))
        let snappedCurrent = min(gap.end, max(gap.start, snapToGrid(current, dayStart: dayStart, dayEnd: dayEnd)))

        var start = min(snappedAnchor, snappedCurrent)
        var end = max(snappedAnchor, snappedCurrent)

        if end.timeIntervalSince(start) < minimumBlockDuration {
            if current >= anchor {
                end = min(gap.end, start.addingTimeInterval(minimumBlockDuration))
                if end.timeIntervalSince(start) < minimumBlockDuration {
                    start = max(gap.start, end.addingTimeInterval(-minimumBlockDuration))
                }
            } else {
                start = max(gap.start, end.addingTimeInterval(-minimumBlockDuration))
                if end.timeIntervalSince(start) < minimumBlockDuration {
                    end = min(gap.end, start.addingTimeInterval(minimumBlockDuration))
                }
            }
        }

        guard end.timeIntervalSince(start) >= minimumBlockDuration else {
            return nil
        }
        return TimeRange(start: start, end: end)
    }

    /// Resolves resizing a manual block's top or bottom edge, snapped to 5-minute increments
    /// and clamped strictly against neighboring blocks (minimum 5 minutes).
    static func clampedResizeRange(
        original: TimeRange,
        edge: ManualBlockResizeEdge,
        target: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> TimeRange {
        let snappedTarget = snapToGrid(target, dayStart: dayStart, dayEnd: dayEnd)

        switch edge {
        case .top:
            let lowerBound = occupied
                .filter { $0.end <= original.start }
                .map(\.end)
                .max() ?? dayStart
            let upperBound = original.end.addingTimeInterval(-minimumBlockDuration)
            let clampedStart = min(upperBound, max(max(dayStart, lowerBound), snappedTarget))
            return TimeRange(start: clampedStart, end: original.end)

        case .bottom:
            let upperBound = occupied
                .filter { $0.start >= original.end }
                .map(\.start)
                .min() ?? dayEnd
            let lowerBound = original.start.addingTimeInterval(minimumBlockDuration)
            let clampedEnd = max(lowerBound, min(min(dayEnd, upperBound), snappedTarget))
            return TimeRange(start: original.start, end: clampedEnd)
        }
    }

    /// Resolves moving an existing manual block to `proposedStart`, snapping to 5-minute increments
    /// and ensuring it lands cleanly inside an open gap ≥ its duration without overlapping any block.
    static func clampedMoveRange(
        duration: TimeInterval,
        proposedStart: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> TimeRange? {
        guard duration >= minimumBlockDuration else { return nil }
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)
            .filter { $0.duration >= duration }
        guard !gaps.isEmpty else { return nil }

        let snappedStart = snapToGrid(proposedStart, dayStart: dayStart, dayEnd: dayEnd)
        let proposedCenter = proposedStart.addingTimeInterval(duration / 2)

        // Pick the fitting gap closest to the dragged block's target position.
        var bestRange: TimeRange?
        var bestDistance = TimeInterval.greatestFiniteMagnitude

        for gap in gaps {
            let maxStart = gap.end.addingTimeInterval(-duration)
            let candidateStart = min(maxStart, max(gap.start, snappedStart))
            let candidate = TimeRange(start: candidateStart, end: candidateStart.addingTimeInterval(duration))
            let distance = abs(candidate.start.timeIntervalSince(proposedStart))
                + (gap.contains(proposedCenter) ? 0 : 1)
            if distance < bestDistance {
                bestDistance = distance
                bestRange = candidate
            }
        }

        return bestRange
    }

    /// Resolves snap placement for a floating copied block at `cursorTime`.
    /// Returns `nil` unless `cursorTime` is inside an open gap large enough to fit `duration`.
    static func floatingSnapRange(
        duration: TimeInterval,
        cursorTime: Date,
        occupied: [TimeRange],
        dayStart: Date,
        dayEnd: Date
    ) -> TimeRange? {
        guard duration >= minimumBlockDuration else { return nil }
        let gaps = openGaps(occupied: occupied, dayStart: dayStart, dayEnd: dayEnd)

        guard let gap = gaps.first(where: { cursorTime >= $0.start && cursorTime <= $0.end }),
              gap.duration >= duration else {
            return nil
        }

        let desiredStart = cursorTime.addingTimeInterval(-duration / 2)
        let snappedStart = snapToGrid(desiredStart, dayStart: dayStart, dayEnd: dayEnd)
        let maxStart = gap.end.addingTimeInterval(-duration)
        let clampedStart = min(maxStart, max(gap.start, snappedStart))
        return TimeRange(start: clampedStart, end: clampedStart.addingTimeInterval(duration))
    }

    /// Pushes colliding manual blocks forward immediately past `pomodoroRange.end`,
    /// cascading pushes through subsequent manual blocks and splitting any block
    /// that crosses midnight (`dayEnd`) into a separate block starting at `00:00` on the next day.
    static func resolvePomodoroPush(
        pomodoroRange: TimeRange,
        manualBlocks: [ManualTimeBlockRecord],
        dayEnd: Date
    ) -> PushResolutionResult {
        guard !pomodoroRange.isEmpty else {
            return PushResolutionResult(updatedBlocks: [], createdNextDayBlocks: [])
        }

        let sorted = manualBlocks.sorted { $0.startedAt < $1.startedAt }
        var updatedBlocks: [ManualTimeBlockRecord] = []
        var createdNextDayBlocks: [ManualTimeBlockRecord] = []

        var pushFloor: Date?

        for block in sorted {
            let blockRange = TimeRange(start: block.startedAt, end: block.endedAt)
            let collidesWithPomodoro = blockRange.intersects(pomodoroRange)

            let requiredStart: Date?
            if let floor = pushFloor {
                if block.startedAt < floor {
                    requiredStart = floor
                } else if collidesWithPomodoro {
                    requiredStart = max(floor, pomodoroRange.end)
                } else {
                    // Since blocks are sorted by startedAt and this one is past both floor and pomodoro,
                    // no subsequent block can collide either.
                    break
                }
            } else if collidesWithPomodoro {
                requiredStart = pomodoroRange.end
            } else {
                requiredStart = nil
            }

            guard let newStart = requiredStart else { continue }

            let duration = block.durationInterval
            let newEnd = newStart.addingTimeInterval(duration)
            pushFloor = newEnd

            if newStart < dayEnd && newEnd > dayEnd {
                // Block straddles midnight -> split into today's remainder + tomorrow's overflow block.
                let todayPart = ManualTimeBlockRecord(
                    id: block.id,
                    title: block.title,
                    startedAt: newStart,
                    endedAt: dayEnd,
                    createdAt: block.createdAt
                )
                let tomorrowPart = ManualTimeBlockRecord(
                    id: UUID(),
                    title: block.title,
                    startedAt: dayEnd,
                    endedAt: newEnd,
                    createdAt: block.createdAt
                )
                updatedBlocks.append(todayPart)
                createdNextDayBlocks.append(tomorrowPart)
            } else {
                // Either stays wholly inside today, or starts at/after midnight (moves cleanly to tomorrow).
                let moved = ManualTimeBlockRecord(
                    id: block.id,
                    title: block.title,
                    startedAt: newStart,
                    endedAt: newEnd,
                    createdAt: block.createdAt
                )
                updatedBlocks.append(moved)
            }
        }

        return PushResolutionResult(
            updatedBlocks: updatedBlocks,
            createdNextDayBlocks: createdNextDayBlocks
        )
    }
}
