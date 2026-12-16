import SwiftUI

struct AppearanceSettingsTab: View {
    @Bindable var preferences: PreferencesStore

    var body: some View {
        Form {
            Section("Period Colors") {
                ColorPicker(
                    "Focus period color",
                    selection: Binding(
                        get: { preferences.focusColor },
                        set: { preferences.focusColor = $0 }
                    ),
                    supportsOpacity: false
                )

                ColorPicker(
                    "Rest period color",
                    selection: Binding(
                        get: { preferences.restColor },
                        set: { preferences.restColor = $0 }
                    ),
                    supportsOpacity: false
                )

                ColorPicker(
                    "Pause period color",
                    selection: Binding(
                        get: { preferences.pauseColor },
                        set: { preferences.pauseColor = $0 }
                    ),
                    supportsOpacity: false
                )
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset to Default Colors") {
                        preferences.resetColorsToDefaults()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
