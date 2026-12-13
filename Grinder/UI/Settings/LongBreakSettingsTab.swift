import SwiftUI

struct LongBreakSettingsTab: View {
    @Bindable var preferences: PreferencesStore

    var body: some View {
        Form {
            Section("Long Break") {
                Toggle("Enable long breaks", isOn: $preferences.longBreakEnabled)

                Stepper(
                    value: $preferences.longBreakMinutes,
                    in: 1...180
                ) {
                    HStack {
                        Text("Long break duration")
                        Spacer()
                        Text("\(preferences.longBreakMinutes) min")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .disabled(!preferences.longBreakEnabled)

                Stepper(
                    value: $preferences.sessionsBeforeLongBreak,
                    in: 1...20
                ) {
                    HStack {
                        Text("Focus sessions before long break")
                        Spacer()
                        Text("\(preferences.sessionsBeforeLongBreak)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .disabled(!preferences.longBreakEnabled)
            }

            Section {
                Text("Standard Pomodoro uses a 15-minute long break after 4 focus sessions. The counter resets daily and after each long break.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
