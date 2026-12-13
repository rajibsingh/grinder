import SwiftUI

struct TimerControlsView: View {
    let isRunning: Bool
    let primaryButtonTitle: String
    let isEnabled: Bool
    let activeColor: Color
    let onRestart: () -> Void
    let onTogglePlayPause: () -> Void
    let onFastForward: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onRestart) {
                Label("Back", systemImage: "backward.end.fill")
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(!isEnabled)
            .help("Restart current period (discards elapsed time)")

            Button(action: onTogglePlayPause) {
                Label(
                    primaryButtonTitle,
                    systemImage: isRunning ? "pause.fill" : "play.fill"
                )
                .labelStyle(.titleAndIcon)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(activeColor)
            .controlSize(.regular)
            .disabled(!isEnabled)
            .help("\(primaryButtonTitle) timer")

            Button(action: onFastForward) {
                Label("Next", systemImage: "forward.end.fill")
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(!isEnabled)
            .help("End current period and advance (records focus progress or marks rest skipped)")
        }
    }
}
