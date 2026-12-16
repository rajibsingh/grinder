import Foundation

/// Tracks focus sessions completed toward the next long break.
/// Resets automatically on a new local calendar day and after a long break is taken.
@MainActor
@Observable
final class LongBreakTracker {
    private enum Key {
        static let count = "grinder.longBreak.focusCount"
        static let dayStart = "grinder.longBreak.dayStart"
    }

    private let defaults: UserDefaults
    private let calendar: Calendar

    private(set) var focusSessionsSinceLastLongBreak: Int
    private var trackedDayStart: Date

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        now: Date = Date()
    ) {
        self.defaults = defaults
        self.calendar = calendar

        let todayStart = calendar.startOfDay(for: now)
        if let storedTime = defaults.object(forKey: Key.dayStart) as? TimeInterval {
            let storedDay = Date(timeIntervalSince1970: storedTime)
            if calendar.isDate(storedDay, inSameDayAs: todayStart) {
                self.trackedDayStart = storedDay
                self.focusSessionsSinceLastLongBreak = max(0, defaults.integer(forKey: Key.count))
                return
            }
        }

        self.trackedDayStart = todayStart
        self.focusSessionsSinceLastLongBreak = 0
        persist()
    }

    /// Synchronizes the counter for the current day, resetting to 0 if a new calendar day started.
    func refreshForDate(_ date: Date) {
        let currentDayStart = calendar.startOfDay(for: date)
        guard !calendar.isDate(trackedDayStart, inSameDayAs: currentDayStart) else { return }
        trackedDayStart = currentDayStart
        focusSessionsSinceLastLongBreak = 0
        persist()
    }

    /// Records a focus session (full or early-ended) and returns whether a long break is now due.
    func recordFocusSession(on date: Date, configuration: LongBreakConfiguration) -> Bool {
        refreshForDate(date)
        focusSessionsSinceLastLongBreak += 1
        persist()

        guard configuration.isEnabled else { return false }
        let threshold = max(1, configuration.sessionsBeforeLongBreak)
        return focusSessionsSinceLastLongBreak >= threshold
    }

    /// Pure peek: returns whether completing the current focus session will trigger a Long Break.
    func wouldTriggerLongBreakOnNextFocus(on date: Date, configuration: LongBreakConfiguration) -> Bool {
        guard configuration.isEnabled else { return false }
        let currentDayStart = calendar.startOfDay(for: date)
        let currentCount = calendar.isDate(trackedDayStart, inSameDayAs: currentDayStart)
            ? focusSessionsSinceLastLongBreak
            : 0
        let threshold = max(1, configuration.sessionsBeforeLongBreak)
        return (currentCount + 1) >= threshold
    }

    /// Resets the counter after a long break finishes or is skipped.
    func recordLongBreakTaken(on date: Date) {
        trackedDayStart = calendar.startOfDay(for: date)
        focusSessionsSinceLastLongBreak = 0
        persist()
    }

    private func persist() {
        defaults.set(focusSessionsSinceLastLongBreak, forKey: Key.count)
        defaults.set(trackedDayStart.timeIntervalSince1970, forKey: Key.dayStart)
    }
}
