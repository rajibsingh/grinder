import SwiftUI

struct SoundsSettingsTab: View {
    @Bindable var preferences: PreferencesStore
    let availableSounds: [String]
    let onPreviewSound: (String) -> Void
    let onEnableNotifications: () -> Void

    var body: some View {
        Form {
            Section("Alarm Sounds") {
                Picker("Focus complete sound", selection: $preferences.focusSoundName) {
                    ForEach(availableSounds, id: \.self) { soundName in
                        Text(soundName).tag(soundName)
                    }
                }
                .onChange(of: preferences.focusSoundName) { _, newValue in
                    onPreviewSound(newValue)
                }

                Picker("Rest complete sound", selection: $preferences.restSoundName) {
                    ForEach(availableSounds, id: \.self) { soundName in
                        Text(soundName).tag(soundName)
                    }
                }
                .onChange(of: preferences.restSoundName) { _, newValue in
                    onPreviewSound(newValue)
                }

                Text("Selecting a sound previews it immediately. Sounds play once when a period finishes.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Notifications") {
                Toggle("Show macOS Notification Center banners", isOn: $preferences.notificationsEnabled)
                    .onChange(of: preferences.notificationsEnabled) { _, enabled in
                        if enabled {
                            onEnableNotifications()
                        }
                    }
            }
        }
        .formStyle(.grouped)
    }
}
