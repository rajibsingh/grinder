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
        // Observe live insertions, edits, and deletions across both sessions and manual blocks.
        _ = coordinator.sessionsRevision
        _ = coordinator.manualBlocksRevision
        return coordinator.dayReport(for: date)
    }

    private var titleText: String {
        if Calendar.current.isDateInToday(date) {
            return "Today's Report"
        }
        return Self.dateHeaderFormatter.string(from: date)
    }

    private var focusSubtitle: String? {
        guard summary.totalPausedSeconds > 0 else { return nil }
        return "Paused \(summary.formattedTotalPaused)"
    }

    private var restSubtitle: String? {
        guard summary.skippedRestCount > 0 else { return nil }
        return "\(summary.skippedRestCount) skipped"
    }

    private var manualSubtitle: String? {
        guard summary.manualBlockCount > 0 else { return nil }
        return summary.manualBlockCount == 1 ? "1 block" : "\(summary.manualBlockCount) blocks"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerView
            Divider()

            if summary.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(summary.entries) { entry in
                        switch entry {
                        case .session(let session):
                            SessionRowView(
                                session: session,
                                focusColor: coordinator.preferences.focusColor,
                                restColor: coordinator.preferences.restColor,
                                pauseColor: coordinator.preferences.pauseColor,
                                onUpdateNotes: { updatedNotes in
                                    coordinator.updateSessionNotes(id: session.id, notes: updatedNotes)
                                },
                                onDelete: { coordinator.deleteSession(id: session.id) }
                            )

                        case .manualBlock(let block):
                            ManualBlockReportRowView(
                                block: block,
                                onUpdateTitle: { updatedTitle in
                                    coordinator.updateManualBlockTitle(id: block.id, title: updatedTitle)
                                },
                                onDelete: { coordinator.deleteManualBlock(id: block.id) }
                            )
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .frame(minWidth: 500, idealWidth: 560, minHeight: 360, idealHeight: 480)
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
                .disabled(summary.isEmpty)
                .help("View and copy this report as a Markdown table")
            }

            HStack(spacing: 10) {
                SummaryMetricCard(
                    title: "Total Focus",
                    value: summary.formattedTotalFocus,
                    subtitle: focusSubtitle,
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

                SummaryMetricCard(
                    title: "Other Work",
                    value: summary.formattedTotalManual,
                    subtitle: manualSubtitle,
                    icon: "square.dashed",
                    tint: .secondary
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
            Text("No Activity Recorded")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Completed focus, rest periods, and elapsed manual blocks for this day will appear here in chronological order.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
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
        HStack(spacing: 8) {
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
