import Foundation
import Testing
@testable import Grinder

@Suite("MarkdownReportFormatter")
struct MarkdownReportFormatterTests {
    @Test("Formats heading, daily summary, and full Focus + Rest Markdown table")
    func formatsFullReportTable() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let start1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 9, minute: 0))!
        let end1 = start1.addingTimeInterval(25 * 60)
        let restStart = end1
        let restEnd = restStart.addingTimeInterval(5 * 60)
        let start2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 10, minute: 0))!
        let end2 = start2.addingTimeInterval(15 * 60)
        let skippedRestTime = end2

        let sessions = [
            FocusSessionRecord(
                id: UUID(),
                taskNameSnapshot: "Deep Work",
                phase: .focus,
                startedAt: start1,
                endedAt: end1,
                durationSeconds: 1500,
                wasEndedEarly: false,
                wasSkipped: false,
                notes: "Implemented export"
            ),
            FocusSessionRecord(
                id: UUID(),
                taskNameSnapshot: "Deep Work",
                phase: .shortRest,
                startedAt: restStart,
                endedAt: restEnd,
                durationSeconds: 300,
                wasEndedEarly: false,
                wasSkipped: false,
                notes: ""
            ),
            FocusSessionRecord(
                id: UUID(),
                taskNameSnapshot: "Code Review",
                phase: .focus,
                startedAt: start2,
                endedAt: end2,
                durationSeconds: 900,
                wasEndedEarly: true,
                wasSkipped: false,
                notes: ""
            ),
            FocusSessionRecord(
                id: UUID(),
                taskNameSnapshot: "Code Review",
                phase: .shortRest,
                startedAt: skippedRestTime,
                endedAt: skippedRestTime,
                durationSeconds: 0,
                wasEndedEarly: true,
                wasSkipped: true,
                notes: ""
            )
        ]

        let summary = ReportAggregator.summarizeDay(date: start1, sessions: sessions)
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("# Focus Report — December 14, 2026"))
        #expect(markdown.contains("**Total Focus:** 40m (2 sessions) · **Total Rest:** 5m (1 skipped)"))
        #expect(markdown.contains("| Time | Task | Type | Duration | Status | Notes |"))
        #expect(markdown.contains("| Deep Work | Focus | 25m | Completed | Implemented export |"))
        #expect(markdown.contains("| Deep Work | Rest | 5m | Completed |  |"))
        #expect(markdown.contains("| Code Review | Focus | 15m | Partial |  |"))
        #expect(markdown.contains("| Code Review | Rest | 0s | Skipped |  |"))
    }

    @Test("Escapes pipes and converts newlines in task names and notes so Markdown tables stay valid")
    func escapesPipesAndNewlines() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 14, minute: 0))!
        let session = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "A | B",
            phase: .focus,
            startedAt: start,
            endedAt: start.addingTimeInterval(600),
            durationSeconds: 600,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "Line 1\nLine 2 | pipe"
        )

        let summary = ReportAggregator.summarizeDay(date: start, sessions: [session])
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("**Total Focus:** 10m (1 session) · **Total Rest:** 0s"))
        #expect(!markdown.contains("skipped"))
        #expect(markdown.contains("| A \\| B | Focus | 10m | Completed | Line 1<br>Line 2 \\| pipe |"))
    }

    @Test("Includes elapsed manual blocks and pause intervals in Markdown summary and table for LLM analysis")
    func formatsManualBlocksAndPauses() {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(secondsFromGMT: 0)!
        calendar.timeZone = utc

        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 9, minute: 0))!
        let pauseStart = start.addingTimeInterval(10 * 60)
        let pauseEnd = start.addingTimeInterval(15 * 60)
        let focusEnd = start.addingTimeInterval(30 * 60)
        let manualStart = focusEnd
        let manualEnd = manualStart.addingTimeInterval(30 * 60)

        let session = FocusSessionRecord(
            id: UUID(),
            taskNameSnapshot: "Architecture",
            phase: .focus,
            startedAt: start,
            endedAt: focusEnd,
            durationSeconds: 1500,
            wasEndedEarly: false,
            wasSkipped: false,
            notes: "Drafted spec",
            pauseIntervals: [PauseInterval(startedAt: pauseStart, endedAt: pauseEnd)]
        )
        let manual = ManualTimeBlockRecord(
            id: UUID(),
            title: "Design Review",
            startedAt: manualStart,
            endedAt: manualEnd
        )

        let summary = ReportAggregator.summarizeDay(
            date: start,
            sessions: [session],
            manualBlocks: [manual],
            asOf: manualEnd
        )
        let markdown = MarkdownReportFormatter.format(
            summary: summary,
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: utc
        )

        #expect(markdown.contains("**Other Work:** 30m (1 block)"))
        #expect(markdown.contains("**Paused:** 5m"))
        #expect(markdown.contains("| Architecture | Focus | 25m | Completed | Drafted spec [Paused 5m ("))
        #expect(markdown.contains("| Design Review | Manual | 30m | Logged |  |"))
    }
}
