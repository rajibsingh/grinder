import SwiftUI

struct GeneralSettingsTab: View {
    @Bindable var preferences: PreferencesStore
    let launchAtLoginService: LaunchAtLoginService

    @State private var launchAtLogin: Bool = false

    var body: some View {
        Form {
            Section("Window") {
                Toggle("Keep Grinder always on top", isOn: $preferences.alwaysOnTop)
                Text("Keeps the timer pane floating above other apps and across Spaces. Synced with the pin button on the main window.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Behavior") {
                Toggle("Auto-start next period", isOn: $preferences.autoStartNextPeriod)
                Text("Automatically starts the next Focus or Long Break period when a timer finishes. Short rests always start automatically after Focus.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Launch Grinder at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        if !launchAtLoginService.setEnabled(newValue) {
                            launchAtLogin = launchAtLoginService.isEnabled
                        }
                    }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            launchAtLogin = launchAtLoginService.isEnabled
        }
    }
}
