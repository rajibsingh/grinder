import SwiftUI

struct PreferencesView: View {
    let coordinator: AppCoordinator

    var body: some View {
        TabView {
            GeneralSettingsTab(
                preferences: coordinator.preferences,
                launchAtLoginService: coordinator.launchAtLoginService
            )
            .tabItem {
                Label("General", systemImage: "gearshape")
            }

            LongBreakSettingsTab(preferences: coordinator.preferences)
                .tabItem {
                    Label("Long Break", systemImage: "leaf")
                }

            AppearanceSettingsTab(preferences: coordinator.preferences)
                .tabItem {
                    Label("Appearance", systemImage: "paintpalette")
                }

            SoundsSettingsTab(
                preferences: coordinator.preferences,
                availableSounds: coordinator.soundService.availableSystemSounds,
                onPreviewSound: { coordinator.previewSound(named: $0) },
                onEnableNotifications: {
                    Task {
                        _ = await coordinator.notificationService.requestAuthorizationIfNeeded()
                    }
                }
            )
            .tabItem {
                Label("Sounds", systemImage: "speaker.wave.2")
            }

            ShortcutsSettingsTab(preferences: coordinator.preferences)
                .tabItem {
                    Label("Shortcuts", systemImage: "command")
                }
        }
        .frame(width: 470, height: 340)
    }
}
