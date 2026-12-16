import SwiftUI

/// Read-only report row for a tracked Task session (editing and deleting happen in the Planner View).
struct SessionRowView: View {
    let session: FocusSessionRecord
    let taskColor: Color
    let pauseColor: Color

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private var timeRangeText: String {
        let start = Self.timeFormatter.string(from: session.startedAt)
        let end = Self.timeFormatter.string(from: session.endedAt)
        return start == end ? start : "\(start) – \(end)"
    }

    private var pauseSummary: String? {
        MarkdownReportFormatter.pauseSummaryText(for: session.pauseIntervals, timeFormatter: Self.timeFormatter)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(session.isLegacyRest ? Color.secondary.opacity(0.5) : taskColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.taskNameSnapshot)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if session.isLegacyRest {
                        Text("Legacy Rest")
                            .font(.caption2)
                            .fontWeight(.medium)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.secondary.opacity(0.16)))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(timeRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                if let pauseSummary {
                    Label(pauseSummary, systemImage: "pause.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(pauseColor)
                        .padding(.top, 1)
                }

                if !session.notes.isEmpty {
                    Text(session.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            Text(DurationFormatter.humanReadable(seconds: session.durationSeconds))
                .font(.subheadline)
                .fontWeight(.medium)
                .monospacedDigit()
                .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }
}

/// Read-only report row for an elapsed Manual Time Block (editing and deleting happen in the Planner View).
struct ManualBlockReportRowView: View {
    let block: ManualTimeBlockRecord

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private var timeRangeText: String {
        let start = Self.timeFormatter.string(from: block.startedAt)
        let end = Self.timeFormatter.string(from: block.endedAt)
        return start == end ? start : "\(start) – \(end)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.25, dash: [2.5, 2]))
                .foregroundStyle(.secondary)
                .frame(width: 9, height: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(block.title)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    Text("Manual")
                        .font(.caption2)
                        .fontWeight(.medium)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .strokeBorder(style: StrokeStyle(lineWidth: 0.75, dash: [3, 2]))
                                .foregroundStyle(.secondary.opacity(0.6))
                        )
                        .foregroundStyle(.secondary)
                }

                Text(timeRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer(minLength: 8)

            Text(DurationFormatter.humanReadable(seconds: block.durationSeconds))
                .font(.subheadline)
                .fontWeight(.medium)
                .monospacedDigit()
                .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }
}
