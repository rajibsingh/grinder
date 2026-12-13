import Foundation

struct DailyReportSummary: Equatable, Sendable {
    let date: Date
    let sessions: [FocusSessionRecord]
    let totalFocusSeconds: Int
    let focusSessionCount: Int
    let totalRestSeconds: Int
    let restSessionCount: Int
    let skippedRestCount: Int

    var sessionCount: Int { focusSessionCount }

    var formattedTotalFocus: String {
        DurationFormatter.humanReadable(seconds: totalFocusSeconds)
    }

    var formattedTotalRest: String {
        DurationFormatter.humanReadable(seconds: totalRestSeconds)
    }
}

enum DurationFormatter {
    static func humanReadable(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let remainingSeconds = clamped % 60

        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        if minutes > 0 {
            return remainingSeconds > 0 && minutes < 10 ? "\(minutes)m \(remainingSeconds)s" : "\(minutes)m"
        }
        return "\(remainingSeconds)s"
    }
}

enum ReportAggregator {
    static func summarizeDay(
        date: Date,
        sessions: [FocusSessionRecord]
    ) -> DailyReportSummary {
        let sorted = sessions.sorted { $0.startedAt < $1.startedAt }
        let focusSessions = sorted.filter(\.isFocus)
        let restSessions = sorted.filter(\.isRest)

        let totalFocusSeconds = focusSessions.reduce(0) { $0 + max(0, $1.durationSeconds) }
        let totalRestSeconds = restSessions.reduce(0) { $0 + max(0, $1.durationSeconds) }
        let skippedRestCount = restSessions.filter(\.wasSkipped).count

        return DailyReportSummary(
            date: date,
            sessions: sorted,
            totalFocusSeconds: totalFocusSeconds,
            focusSessionCount: focusSessions.count,
            totalRestSeconds: totalRestSeconds,
            restSessionCount: restSessions.count,
            skippedRestCount: skippedRestCount
        )
    }

    /// Returns day-of-month numbers (1...31) in the target month that contain at least one session.
    static func activeDayNumbers(
        for sessions: [FocusSessionRecord],
        inMonthContaining monthDate: Date,
        calendar: Calendar = .current
    ) -> Set<Int> {
        let targetYM = calendar.dateComponents([.year, .month], from: monthDate)
        var days: Set<Int> = []
        for session in sessions {
            let comps = calendar.dateComponents([.year, .month, .day], from: session.startedAt)
            if comps.year == targetYM.year, comps.month == targetYM.month, let day = comps.day {
                days.insert(day)
            }
        }
        return days
    }
}
