import Foundation
import Testing
@testable import Grinder

@MainActor
@Suite("LongBreakTracker")
struct LongBreakTrackerTests {
    private func makeIsolatedDefaults() -> UserDefaults {
        let suiteName = "grinder.longbreak.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    @Test("Triggers long break at threshold and resets after taking it")
    func triggersAtThresholdAndResets() {
        let defaults = makeIsolatedDefaults()
        let calendar = Calendar(identifier: .gregorian)
        let baseDate = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 9))!
        let tracker = LongBreakTracker(defaults: defaults, calendar: calendar, now: baseDate)
        let config = LongBreakConfiguration(isEnabled: true, durationMinutes: 15, sessionsBeforeLongBreak: 4)

        #expect(tracker.recordFocusSession(on: baseDate, configuration: config) == false)
        #expect(tracker.recordFocusSession(on: baseDate, configuration: config) == false)
        #expect(tracker.recordFocusSession(on: baseDate, configuration: config) == false)
        #expect(tracker.recordFocusSession(on: baseDate, configuration: config) == true)
        #expect(tracker.focusSessionsSinceLastLongBreak == 4)

        tracker.recordLongBreakTaken(on: baseDate)
        #expect(tracker.focusSessionsSinceLastLongBreak == 0)
    }

    @Test("Resets automatically on a new calendar day")
    func resetsOnNewDay() {
        let defaults = makeIsolatedDefaults()
        let calendar = Calendar(identifier: .gregorian)
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 22))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8))!
        let tracker = LongBreakTracker(defaults: defaults, calendar: calendar, now: day1)
        let config = LongBreakConfiguration(isEnabled: true, durationMinutes: 15, sessionsBeforeLongBreak: 4)

        _ = tracker.recordFocusSession(on: day1, configuration: config)
        _ = tracker.recordFocusSession(on: day1, configuration: config)
        #expect(tracker.focusSessionsSinceLastLongBreak == 2)

        let dueOnDay2 = tracker.recordFocusSession(on: day2, configuration: config)
        #expect(dueOnDay2 == false)
        #expect(tracker.focusSessionsSinceLastLongBreak == 1)
    }

    @Test("Never triggers when disabled")
    func neverTriggersWhenDisabled() {
        let defaults = makeIsolatedDefaults()
        let now = Date()
        let tracker = LongBreakTracker(defaults: defaults, now: now)
        let disabled = LongBreakConfiguration(isEnabled: false, durationMinutes: 15, sessionsBeforeLongBreak: 1)

        #expect(tracker.recordFocusSession(on: now, configuration: disabled) == false)
        #expect(tracker.recordFocusSession(on: now, configuration: disabled) == false)
    }
}
