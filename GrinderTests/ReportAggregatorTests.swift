import Foundation
import Testing
@testable import Grinder

@Suite("ReportAggregator")
struct ReportAggregatorTests {
    @Test("Summarizes daily focus and rest sessions chronologically with separate totals")
    func summarizesFocusAndRestSeparately() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let focusEarly = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Coding",
            phase: .focus,
            startedAt: base,
            endedAt: base.addingTimeInterval(1500),
            durationSeconds: 1500,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "Built timer"
        )
        let restCompleted = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Coding",
            phase: .shortRest,
            startedAt: base.addingTimeInterval(1500),
            endedAt: base.addingTimeInterval(1800),
            durationSeconds: 300,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: ""
        )
        let focusLater = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Review",
            phase: .focus,
            startedAt: base.addingTimeInterval(3600),
            endedAt: base.addingTimeInterval(4500),
            durationSeconds: 900,
            wasEndedEarly: true,
            wasSkipped: false,
            notes: ""
        )
        let restSkipped = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Review",
            phase: .shortRest,
            startedAt: base.addingTimeInterval(4500),
            endedAt: base.addingTimeInterval(4500),
            durationSeconds: 0,
            wasEndedEarly: true,
            wasSkipped: true,
            notes: ""
        )

        let summary = ReportAggregator.summarizeDay(
            date: base,
            sessions: [restSkipped, focusLater, restCompleted, focusEarly]
        )

        #expect(summary.sessions.count == 4)
        #expect(summary.sessions.map(\.phase) == [.focus, .shortRest, .focus, .shortRest])
        #expect(summary.focusSessionCount == 2)
        #expect(summary.totalFocusSeconds == 2400)
        #expect(summary.formattedTotalFocus == "40m")
        #expect(summary.restSessionCount == 2)
        #expect(summary.totalRestSeconds == 300)
        #expect(summary.formattedTotalRest == "5m")
        #expect(summary.skippedRestCount == 1)
    }

    @Test("Extracts active day numbers scoped to the requested month")
    func extractsActiveDaysInTargetMonth() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let dec3 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!
        let dec13 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 15))!
        let nov30 = calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 18))!

        let sessions = [dec3, dec13, nov30].map { date in
            FocusSessionRecord(
                id: UUID(),
                taskNameSnapshot: "Focus",
                phase: .focus,
                startedAt: date,
                endedAt: date.addingTimeInterval(1500),
                durationSeconds: 1500,
                wasEndedEarly: false,
                wasSkipped: false,
                notes: ""
            )
        }

        let activeDays = ReportAggregator.activeDayNumbers(
            for: sessions,
            inMonthContaining: dec13,
            calendar: calendar
        )

        #expect(activeDays == [3, 13])
    }

    @Test("Formats durations clearly across seconds, minutes, and hours")
    func formatsDurations() {
        #expect(DurationFormatter.humanReadable(seconds: 45) == "45s")
        #expect(DurationFormatter.humanReadable(seconds: 1500) == "25m")
        #expect(DurationFormatter.humanReadable(seconds: 135) == "2m 15s")
        #expect(DurationFormatter.humanReadable(seconds: 3600) == "1h")
        #expect(DurationFormatter.humanReadable(seconds: 5400) == "1h 30m")
    }

    @Test("Includes elapsed manual blocks chronologically, hides future manual blocks, and sums paused time")
    func mergesElapsedManualBlocksAndTracksPauses() {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let asOf = base.addingTimeInterval(3600) // 1 hour after base

        let focusWithPause = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Deep Work",
            phase: .focus,
            startedAt: base,
            endedAt: base.addingTimeInterval(1800),
            durationSeconds: 1500,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "",
            pauseIntervals: [
                PauseInterval(startedAt: base.addingTimeInterval(600), endedAt: base.addingTimeInterval(900))
            ]
        )
        let elapsedManual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Team Standup",
            startedAt: base.addingTimeInterval(1800),
            endedAt: base.addingTimeInterval(3600)
        )
        let futureManual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Afternoon Planning",
            startedAt: base.addingTimeInterval(7200),
            endedAt: base.addingTimeInterval(9000)
        )

        let summary = ReportAggregator.summarizeDay(
            date: base,
            sessions: [focusWithPause],
            manualBlocks: [futureManual, elapsedManual],
            asOf: asOf
        )

        #expect(summary.manualBlockCount == 1)
        #expect(summary.totalManualSeconds == 1800)
        #expect(summary.totalPausedSeconds == 300)
        #expect(summary.entries.count == 2)
        if case .manualBlock(let block) = summary.entries[1] {
            #expect(block.title == "Team Standup")
        } else {
            Issue.record("Expected second chronological entry to be the elapsed manual block")
        }
    }
}
