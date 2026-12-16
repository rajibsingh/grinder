import Foundation
import Testing
@testable import Grinder

@Suite("PlannerCollisionResolver")
struct PlannerCollisionResolverTests {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func date(hour: Int, minute: Int = 0, day: Int = 16) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private var dayStart: Date { date(hour: 0, minute: 0, day: 16) }
    private var dayEnd: Date { date(hour: 0, minute: 0, day: 17) }

    @Test("Snaps drag-to-create to 5-minute increments, clamps to neighbors, and rejects occupied starts")
    func creationSnappingAndClamping() {
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 0), end: date(hour: 9, minute: 30)),
            TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 30))
        ]

        // Starting inside an occupied block is rejected.
        let rejected = PlannerCollisionResolver.clampedCreationRange(
            anchor: date(hour: 9, minute: 15),
            current: date(hour: 9, minute: 45),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(rejected == nil)

        // Dragging from 9:33 past 10:15 snaps to 9:35 and clamps cleanly at 10:00.
        let clamped = PlannerCollisionResolver.clampedCreationRange(
            anchor: date(hour: 9, minute: 33),
            current: date(hour: 10, minute: 15),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(clamped == TimeRange(start: date(hour: 9, minute: 35), end: date(hour: 10, minute: 0)))

        // Tiny drag expands to 5-minute minimum duration.
        let minimum = PlannerCollisionResolver.clampedCreationRange(
            anchor: date(hour: 11, minute: 1),
            current: date(hour: 11, minute: 2),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(minimum == TimeRange(start: date(hour: 11, minute: 0), end: date(hour: 11, minute: 5)))
    }

    @Test("Resizing clamps strictly against neighboring blocks and enforces 5-minute minimum")
    func resizeClamping() {
        let original = TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 30))
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 30), end: date(hour: 9, minute: 45)),
            TimeRange(start: date(hour: 10, minute: 45), end: date(hour: 11, minute: 15))
        ]

        let resizedTop = PlannerCollisionResolver.clampedResizeRange(
            original: original,
            edge: .top,
            target: date(hour: 9, minute: 0),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(resizedTop == TimeRange(start: date(hour: 9, minute: 45), end: date(hour: 10, minute: 30)))

        let resizedBottom = PlannerCollisionResolver.clampedResizeRange(
            original: original,
            edge: .bottom,
            target: date(hour: 12, minute: 0),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(resizedBottom == TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 45)))

        let clampedMin = PlannerCollisionResolver.clampedResizeRange(
            original: original,
            edge: .bottom,
            target: date(hour: 9, minute: 50),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(clampedMin == TimeRange(start: date(hour: 10, minute: 0), end: date(hour: 10, minute: 5)))
    }

    @Test("Floating copy requires a suitably sized open gap to snap")
    func floatingCopySnapPlacement() {
        let occupied = [
            TimeRange(start: date(hour: 9, minute: 0), end: date(hour: 9, minute: 30)),
            // Only a 20-minute gap from 9:30 to 9:50
            TimeRange(start: date(hour: 9, minute: 50), end: date(hour: 10, minute: 20))
        ]
        let copyDuration: TimeInterval = 30 * 60

        // Hovering inside an occupied block -> nil
        #expect(
            PlannerCollisionResolver.floatingSnapRange(
                duration: copyDuration,
                cursorTime: date(hour: 9, minute: 10),
                occupied: occupied,
                dayStart: dayStart,
                dayEnd: dayEnd
            ) == nil
        )

        // Hovering inside the 20-minute gap for a 30-minute copy -> nil
        #expect(
            PlannerCollisionResolver.floatingSnapRange(
                duration: copyDuration,
                cursorTime: date(hour: 9, minute: 40),
                occupied: occupied,
                dayStart: dayStart,
                dayEnd: dayEnd
            ) == nil
        )

        // Hovering inside open space after 10:20 -> snaps cleanly to 5-minute grid without overlap
        let snapped = PlannerCollisionResolver.floatingSnapRange(
            duration: copyDuration,
            cursorTime: date(hour: 10, minute: 30),
            occupied: occupied,
            dayStart: dayStart,
            dayEnd: dayEnd
        )
        #expect(snapped == TimeRange(start: date(hour: 10, minute: 20), end: date(hour: 10, minute: 50)))
    }

    @Test("Pomodoro collision immediately pushes colliding manual blocks forward and cascades")
    func pomodoroPushAndCascade() {
        let earlier = ManualTimeBlockRecord(
            id: UUID(),
            title: "Earlier Standup",
            startedAt: date(hour: 9, minute: 0),
            endedAt: date(hour: 9, minute: 30)
        )
        let colliding = ManualTimeBlockRecord(
            id: UUID(),
            title: "Design Sync",
            startedAt: date(hour: 10, minute: 0),
            endedAt: date(hour: 10, minute: 30)
        )
        let cascaded = ManualTimeBlockRecord(
            id: UUID(),
            title: "PR Reviews",
            startedAt: date(hour: 10, minute: 35),
            endedAt: date(hour: 11, minute: 5)
        )
        let untouchedLater = ManualTimeBlockRecord(
            id: UUID(),
            title: "Lunch",
            startedAt: date(hour: 12, minute: 0),
            endedAt: date(hour: 13, minute: 0)
        )

        // Focus + Short Rest runs 9:45 -> 10:15, hitting Design Sync at 10:00.
        let pomodoro = TimeRange(start: date(hour: 9, minute: 45), end: date(hour: 10, minute: 15))
        let result = PlannerCollisionResolver.resolvePomodoroPush(
            pomodoroRange: pomodoro,
            manualBlocks: [untouchedLater, cascaded, colliding, earlier],
            dayEnd: dayEnd
        )

        #expect(result.hasChanges)
        #expect(result.createdNextDayBlocks.isEmpty)
        #expect(result.updatedBlocks.count == 2)

        // Design Sync pushed to 10:15 - 10:45
        #expect(result.updatedBlocks[0].id == colliding.id)
        #expect(result.updatedBlocks[0].startedAt == date(hour: 10, minute: 15))
        #expect(result.updatedBlocks[0].endedAt == date(hour: 10, minute: 45))

        // PR Reviews cascaded to 10:45 - 11:15 (preserving 30m duration); Lunch untouched
        #expect(result.updatedBlocks[1].id == cascaded.id)
        #expect(result.updatedBlocks[1].startedAt == date(hour: 10, minute: 45))
        #expect(result.updatedBlocks[1].endedAt == date(hour: 11, minute: 15))
    }

    @Test("Pushing a manual block past midnight splits it into today and next-day blocks")
    func pomodoroPushMidnightSplit() {
        let lateBlock = ManualTimeBlockRecord(
            id: UUID(),
            title: "Late Deploy",
            startedAt: date(hour: 23, minute: 30),
            endedAt: date(hour: 23, minute: 55)
        )

        // Pomodoro projects 23:20 -> 23:50, pushing Late Deploy (25m) to 23:50 -> 00:15 next day.
        let pomodoro = TimeRange(start: date(hour: 23, minute: 20), end: date(hour: 23, minute: 50))
        let result = PlannerCollisionResolver.resolvePomodoroPush(
            pomodoroRange: pomodoro,
            manualBlocks: [lateBlock],
            dayEnd: dayEnd
        )

        #expect(result.updatedBlocks.count == 1)
        #expect(result.updatedBlocks[0].id == lateBlock.id)
        #expect(result.updatedBlocks[0].startedAt == date(hour: 23, minute: 50, day: 16))
        #expect(result.updatedBlocks[0].endedAt == dayEnd)

        #expect(result.createdNextDayBlocks.count == 1)
        #expect(result.createdNextDayBlocks[0].title == "Late Deploy")
        #expect(result.createdNextDayBlocks[0].startedAt == dayEnd)
        #expect(result.createdNextDayBlocks[0].endedAt == date(hour: 0, minute: 15, day: 17))
    }
}
