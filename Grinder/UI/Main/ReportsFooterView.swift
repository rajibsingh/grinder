import SwiftUI

struct ReportsFooterView: View {
    let onOpenTodayReport: () -> Void
    let onOpenPastReports: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reports")
                .font(.caption)
                .fontWeight(.medium)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button(action: onOpenTodayReport) {
                    Label("Today's Report", systemImage: "list.bullet.rectangle")
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(action: onOpenPastReports) {
                    Label("Past Reports", systemImage: "calendar")
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }
}
