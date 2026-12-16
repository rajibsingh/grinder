import Foundation
import SwiftUI

struct LongBreakConfiguration: Equatable, Sendable {
    let isEnabled: Bool
    let durationMinutes: Int
    let sessionsBeforeLongBreak: Int

    var duration: TimeInterval {
        TimeInterval(max(1, durationMinutes) * 60)
    }
}

@MainActor
@Observable
final class PreferencesStore {
    private enum Key {
        static let alwaysOnTop = "grinder.pref.alwaysOnTop"
        static let autoStartNextPeriod = "grinder.pref.autoStartNextPeriod"
        static let longBreakEnabled = "grinder.pref.longBreakEnabled"
        static let longBreakMinutes = "grinder.pref.longBreakMinutes"
        static let sessionsBeforeLongBreak = "grinder.pref.sessionsBeforeLongBreak"
        static let focusColor = "grinder.pref.focusColor"
        static let restColor = "grinder.pref.restColor"
        static let pauseColor = "grinder.pref.pauseColor"
        static let focusSoundName = "grinder.pref.focusSoundName"
        static let restSoundName = "grinder.pref.restSoundName"
        static let notificationsEnabled = "grinder.pref.notificationsEnabled"
        static let shortcuts = "grinder.pref.shortcuts"
    }

    private let defaults: UserDefaults

    var onAlwaysOnTopChanged: ((Bool) -> Void)?
    var onShortcutsChanged: (([HotKeyAction: HotKeyShortcut]) -> Void)?

    var alwaysOnTop: Bool {
        didSet {
            defaults.set(alwaysOnTop, forKey: Key.alwaysOnTop)
            onAlwaysOnTopChanged?(alwaysOnTop)
        }
    }

    var autoStartNextPeriod: Bool {
        didSet { defaults.set(autoStartNextPeriod, forKey: Key.autoStartNextPeriod) }
    }

    var longBreakEnabled: Bool {
        didSet { defaults.set(longBreakEnabled, forKey: Key.longBreakEnabled) }
    }

    var longBreakMinutes: Int {
        didSet {
            let clamped = max(1, longBreakMinutes)
            if longBreakMinutes != clamped {
                longBreakMinutes = clamped
                return
            }
            defaults.set(longBreakMinutes, forKey: Key.longBreakMinutes)
        }
    }

    var sessionsBeforeLongBreak: Int {
        didSet {
            let clamped = max(1, sessionsBeforeLongBreak)
            if sessionsBeforeLongBreak != clamped {
                sessionsBeforeLongBreak = clamped
                return
            }
            defaults.set(sessionsBeforeLongBreak, forKey: Key.sessionsBeforeLongBreak)
        }
    }

    var focusColorRGBA: RGBAColor {
        didSet { Self.encode(focusColorRGBA, forKey: Key.focusColor, in: defaults) }
    }

    var restColorRGBA: RGBAColor {
        didSet { Self.encode(restColorRGBA, forKey: Key.restColor, in: defaults) }
    }

    var pauseColorRGBA: RGBAColor {
        didSet { Self.encode(pauseColorRGBA, forKey: Key.pauseColor, in: defaults) }
    }

    var focusSoundName: String {
        didSet { defaults.set(focusSoundName, forKey: Key.focusSoundName) }
    }

    var restSoundName: String {
        didSet { defaults.set(restSoundName, forKey: Key.restSoundName) }
    }

    var notificationsEnabled: Bool {
        didSet { defaults.set(notificationsEnabled, forKey: Key.notificationsEnabled) }
    }

    /// Maps each action to its bound shortcut (omitted key means unassigned).
    private(set) var shortcuts: [HotKeyAction: HotKeyShortcut] {
        didSet {
            Self.encode(shortcuts, forKey: Key.shortcuts, in: defaults)
            onShortcutsChanged?(shortcuts)
        }
    }

    init(defaults: UserDefaults = .standard, defaultSoundName: String = "Glass") {
        self.defaults = defaults
        self.alwaysOnTop = defaults.object(forKey: Key.alwaysOnTop) as? Bool ?? true
        self.autoStartNextPeriod = defaults.object(forKey: Key.autoStartNextPeriod) as? Bool ?? false
        self.longBreakEnabled = defaults.object(forKey: Key.longBreakEnabled) as? Bool ?? true
        self.longBreakMinutes = max(1, defaults.object(forKey: Key.longBreakMinutes) as? Int ?? 15)
        self.sessionsBeforeLongBreak = max(1, defaults.object(forKey: Key.sessionsBeforeLongBreak) as? Int ?? 4)
        self.focusColorRGBA = Self.decode(RGBAColor.self, forKey: Key.focusColor, in: defaults) ?? .defaultFocusBlue
        self.restColorRGBA = Self.decode(RGBAColor.self, forKey: Key.restColor, in: defaults) ?? .defaultRestGreen
        self.pauseColorRGBA = Self.decode(RGBAColor.self, forKey: Key.pauseColor, in: defaults) ?? .defaultPauseAmber
        self.focusSoundName = defaults.string(forKey: Key.focusSoundName) ?? defaultSoundName
        self.restSoundName = defaults.string(forKey: Key.restSoundName) ?? defaultSoundName
        self.notificationsEnabled = defaults.object(forKey: Key.notificationsEnabled) as? Bool ?? true
        self.shortcuts = Self.decode([HotKeyAction: HotKeyShortcut].self, forKey: Key.shortcuts, in: defaults)
            ?? Self.defaultShortcuts()
    }

    var longBreakConfiguration: LongBreakConfiguration {
        LongBreakConfiguration(
            isEnabled: longBreakEnabled,
            durationMinutes: longBreakMinutes,
            sessionsBeforeLongBreak: sessionsBeforeLongBreak
        )
    }

    var focusColor: Color {
        get { focusColorRGBA.color }
        set { focusColorRGBA = RGBAColor(color: newValue) }
    }

    var restColor: Color {
        get { restColorRGBA.color }
        set { restColorRGBA = RGBAColor(color: newValue) }
    }

    var pauseColor: Color {
        get { pauseColorRGBA.color }
        set { pauseColorRGBA = RGBAColor(color: newValue) }
    }

    func activeColor(for phase: TimerPhase) -> Color {
        phase.isFocus ? focusColor : restColor
    }

    func shortcut(for action: HotKeyAction) -> HotKeyShortcut? {
        shortcuts[action]
    }

    func setShortcut(_ shortcut: HotKeyShortcut?, for action: HotKeyAction) {
        var updated = shortcuts
        if let shortcut {
            // Prevent duplicate bindings across different actions.
            for (existingAction, existingShortcut) in updated where existingShortcut == shortcut && existingAction != action {
                updated.removeValue(forKey: existingAction)
            }
            updated[action] = shortcut
        } else {
            updated.removeValue(forKey: action)
        }
        shortcuts = updated
    }

    func resetColorsToDefaults() {
        focusColorRGBA = .defaultFocusBlue
        restColorRGBA = .defaultRestGreen
        pauseColorRGBA = .defaultPauseAmber
    }

    func resetShortcutsToDefaults() {
        shortcuts = Self.defaultShortcuts()
    }

    static func defaultShortcuts() -> [HotKeyAction: HotKeyShortcut] {
        Dictionary(uniqueKeysWithValues: HotKeyAction.allCases.map { ($0, $0.defaultShortcut) })
    }

    private static func encode<T: Encodable>(_ value: T, forKey key: String, in defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, forKey key: String, in defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
