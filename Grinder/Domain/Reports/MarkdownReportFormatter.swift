import Foundation

enum MarkdownReportFormatter {
    static func format(
        summary: DailyReportSummary,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = locale
        dateFormatter.timeZone = timeZone
        dateFormatter.dateStyle = .long
        dateFormatter.timeStyle = .none

        let timeFormatter = DateFormatter()
        timeFormatter.locale = locale
        timeFormatter.timeZone = timeZone
        timeFormatter.dateStyle = .none
        timeFormatter.timeStyle = .short

        let dateHeading = dateFormatter.string(from: summary.date)
        let focusCountLabel = summary.focusSessionCount == 1 ? "1 session" : "\(summary.focusSessionCount) sessions"
        let skippedSuffix = summary.skippedRestCount > 0 ? " (\(summary.skippedRestCount) skipped)" : ""

        var lines: [String] = [
            "# Focus Report — \(dateHeading)",
            "",
            "**Total Focus:** \(summary.formattedTotalFocus) (\(focusCountLabel)) · **Total Rest:** \(summary.formattedTotalRest)\(skippedSuffix)",
            "",
            "| Time | Task | Type | Duration | Status | Notes |",
            "| --- | --- | --- | --- | --- | --- |"
        ]

        for session in summary.sessions {
            let start = timeFormatter.string(from: session.startedAt)
            let end = timeFormatter.string(from: session.endedAt)
            let timeCell = start == end ? start : "\(start) – \(end)"
            let taskCell = escapeCell(session.taskNameSnapshot)
            let typeCell = session.phase.displayTitle
            let durationCell = DurationFormatter.humanReadable(seconds: session.durationSeconds)
            let statusCell = statusLabel(for: session)
            let notesCell = escapeCell(session.notes)

            lines.append("| \(timeCell) | \(taskCell) | \(typeCell) | \(durationCell) | \(statusCell) | \(notesCell) |")
        }

        return lines.joined(separator: "\n")
    }

    private static func statusLabel(for session: FocusSessionRecord) -> String {
        if session.wasSkipped {
            return "Skipped"
        }
        if session.wasEndedEarly {
            return "Partial"
        }
        return "Completed"
    }

    private static func escapeCell(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: "<br>")
            .replacingOccurrences(of: "\n", with: "<br>")
            .replacingOccurrences(of: "\r", with: "<br>")
    }
}
