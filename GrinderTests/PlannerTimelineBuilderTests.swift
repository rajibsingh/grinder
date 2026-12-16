import Foundation
import Testing
@testable import Grinder

@Suite("PlannerTimelineBuilder")
struct PlannerTimelineBuilderTests {
    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }()

    private func date(hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: hour, minute: minute))!
    }

    @Test("Pairs Focus and linked Short Rest into one unified block with pause bands, while Long Break stays separate")
    func groupsFocusAndShortRestSeparatesLongBreak() {
        let focusID = UUID()
        let focus = FocusSessionRecord(
            id: focusID,
            taskNameSnapshot: "Deep Work",
            phase: .focus,
            startedAt: date(hour: 9, minute: 0),
            endedAt: date(hour: 9, minute: 30),
            durationSeconds: 1500,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "",
            pauseIntervals: [
                PauseInterval(startedAt: date(hour: 9, minute: 10), endedAt: date(hour: 9, minute: 15))
            ]
        )
        let shortRest = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Deep Work",
            phase: .shortRest,
            startedAt: date(hour: 9, minute: 30),
            endedAt: date(hour: 9, minute: 35),
            durationSeconds: 300,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "",
            linkedFocusSessionID: focusID
        )
        let longBreak = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Deep Work",
            phase: .longRest,
            startedAt: date(hour: 11, minute: 0),
            endedAt: date(hour: 11, minute: 15),
            durationSeconds: 900,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: ""
        )

        let blocks = PlannerTimelineBuilder.buildPomodoroBlocks(
            forDay: date(hour: 12),
            now: date(hour: 12),
            sessions: [focus, shortRest, longBreak],
            liveProjection: nil,
            calendar: calendar
        )

        #expect(blocks.count == 2)

        // First block: unified Focus (with Pause band) + Short Rest
        let combined = blocks[0]
        #expect(!combined.isLongBreak)
        #expect(combined.start == date(hour: 9, minute: 0))
        #expect(combined.end == date(hour: 9, minute: 35))
        #expect(combined.segments.map(\.kind) == [.focus, .pause, .focus, .shortRest])

        // Second block: separate Long Break
        let lb = blocks[1]
        #expect(lb.isLongBreak)
        #expect(lb.taskName == "Long Break")
        #expect(lb.start == date(hour: 11, minute: 0))
        #expect(lb.end == date(hour: 11, minute: 15))
        #expect(lb.segments.map(\.kind) == [.longBreak])
    }

    @Test("Live Focus session projects both remaining Focus and attached Short Rest past now")
    func liveFocusProjectsFocusAndShortRest() {
        let now = date(hour: 10, minute: 10)
        let live = LiveTimerProjection(
            taskName: "Feature Build",
            phase: .focus,
            startedAt: date(hour: 10, minute: 0),
            projectedPhaseEnd: date(hour: 10, minute: 25),
            attachedShortRestDuration: 5 * 60,
            pauseIntervals: [],
            isPaused: false,
            linkedFocusSessionID: nil,
            notes: ""
        )

        let blocks = PlannerTimelineBuilder.buildPomodoroBlocks(
            forDay: now,
            now: now,
            sessions: [],
            liveProjection: live,
            calendar: calendar
        )

        #expect(blocks.count == 1)
        let block = blocks[0]
        #expect(block.isLive)
        #expect(block.start == date(hour: 10, minute: 0))
        #expect(block.end == date(hour: 10, minute: 30))
        #expect(block.segments.count == 3)
        #expect(block.segments[0].kind == .focus && !block.segments[0].isProjected)
        #expect(block.segments[1].kind == .focus && block.segments[1].isProjected)
        #expect(block.segments[2].kind == .shortRest && block.segments[2].isProjected)
    }
}
