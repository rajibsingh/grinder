import SwiftUI

struct DayReportWindowView: View {
    let coordinator: AppCoordinator
    let date: Date

    @State private var isExportSheetPresented = false

    private static let dateHeaderFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .none
        return formatter
    }()

    private var summary: DailyReportSummary {
        // Read sessionsRevision to observe live insertions, note edits, and deletions.
        _ = coordinator.sessionsRevision
        return coordinator.dayReport(for: date)
    }

    private var titleText: String {
        if Calendar.current.isDateInToday(date) {
            return "Today's Report"
        }
        return Self.dateHeaderFormatter.string(from: date)
    }

    private var restSubtitle: String? {
        guard summary.skippedRestCount > 0 else { return nil }
        return "\(summary.skippedRestCount) skipped"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerView
            Divider()

            if summary.sessions.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(summary.sessions) { session in
                        SessionRowView(
                            session: session,
                            focusColor: coordinator.preferences.focusColor,
                            restColor: coordinator.preferences.restColor,
                            onUpdateNotes: { updatedNotes in
                                coordinator.updateSessionNotes(id: session.id, notes: updatedNotes)
                            },
                            onDelete: { coordinator.deleteSession(id: session.id) }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(minWidth: 440, idealWidth: 500, minHeight: 360, idealHeight: 460)
        .navigationTitle(titleText)
        .sheet(isPresented: $isExportSheetPresented) {
            MarkdownExportSheet(
                markdown: MarkdownReportFormatter.format(summary: summary)
            )
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(titleText)
                    .font(.title3)
                    .fontWeight(.semibold)

                Spacer()

                Button {
                    isExportSheetPresented = true
                } label: {
                    Label("Export Markdown", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(summary.sessions.isEmpty)
                .help("View and copy this report as a Markdown table")
            }

            HStack(spacing: 12) {
                SummaryMetricCard(
                    title: "Total Focus",
                    value: summary.formattedTotalFocus,
                    subtitle: nil,
                    icon: "clock.fill",
                    tint: coordinator.preferences.focusColor
                )

                SummaryMetricCard(
                    title: "Sessions",
                    value: "\(summary.focusSessionCount)",
                    subtitle: nil,
                    icon: "checkmark.circle.fill",
                    tint: coordinator.preferences.focusColor
                )

                SummaryMetricCard(
                    title: "Total Rest",
                    value: summary.formattedTotalRest,
                    subtitle: restSubtitle,
                    icon: "cup.and.saucer.fill",
                    tint: coordinator.preferences.restColor
                )
            }
        }
        .padding(16)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "clock.badge.checkmark")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text("No Sessions Recorded")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Completed focus and rest periods for this day will appear here in chronological order.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

private struct SummaryMetricCard: View {
    let title: String
    let value: String
    let subtitle: String?
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .font(.title3)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(value)
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.quaternary.opacity(0.5))
        )
    }
}
