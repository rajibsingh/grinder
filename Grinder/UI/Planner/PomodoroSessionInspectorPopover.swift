import SwiftUI

/// Read-only popover displaying recorded or live Pomodoro session metadata when clicking a Planner block.
struct PomodoroSessionInspectorPopover: View {
    let block: PlannerPomodoroBlock
    let focusColor: Color
    let restColor: Color
    let pauseColor: Color

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                if let focus = block.focusSession {
                    phaseDetailRow(
                        title: "Focus",
                        color: focusColor,
                        range: timeRange(focus.startedAt, focus.endedAt),
                        duration: DurationFormatter.humanReadable(seconds: focus.durationSeconds),
                        badge: focus.wasEndedEarly ? "Partial" : nil
                    )
                    pauseRows(for: focus.pauseIntervals)
                }

                if let rest = block.shortRestSession {
                    phaseDetailRow(
                        title: "Short Rest",
                        color: restColor,
                        range: timeRange(rest.startedAt, rest.endedAt),
                        duration: rest.wasSkipped && rest.durationSeconds == 0
                            ? "Skipped"
                            : DurationFormatter.humanReadable(seconds: rest.durationSeconds),
                        badge: rest.wasSkipped ? "Skipped" : nil
                    )
                    pauseRows(for: rest.pauseIntervals)
                }

                if let longBreak = block.longBreakSession {
                    phaseDetailRow(
                        title: "Long Break",
                        color: restColor,
                        range: timeRange(longBreak.startedAt, longBreak.endedAt),
                        duration: longBreak.wasSkipped && longBreak.durationSeconds == 0
                            ? "Skipped"
                            : DurationFormatter.humanReadable(seconds: longBreak.durationSeconds),
                        badge: longBreak.wasSkipped ? "Skipped" : nil
                    )
                    pauseRows(for: longBreak.pauseIntervals)
                }

                if let live = block.liveProjection {
                    phaseDetailRow(
                        title: live.phase.displayTitle + (live.isPaused ? " (Paused)" : " (Live)"),
                        color: live.phase.isFocus ? focusColor : restColor,
                        range: timeRange(live.startedAt, live.projectedFullEnd),
                        duration: "Projected",
                        badge: live.isPaused ? "Paused" : "Active"
                    )
                    pauseRows(for: live.pauseIntervals)
                }
            }

            if let notes = combinedNotes, !notes.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    Text("Notes")
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            Text("Read-only in Planner · Edit notes in Reports")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .frame(width: 268)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(block.isLongBreak ? restColor : focusColor)
                .frame(width: 9, height: 9)

            Text(block.taskName)
                .font(.headline)
                .lineLimit(2)

            Spacer(minLength: 4)

            if block.isLive {
                Text(block.isPaused ? "Paused" : "Live")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill((block.isPaused ? pauseColor : focusColor).opacity(0.18))
                    )
                    .foregroundStyle(block.isPaused ? pauseColor : focusColor)
            }
        }
    }

    private func phaseDetailRow(
        title: String,
        color: Color,
        range: String,
        duration: String,
        badge: String?
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 3, height: 12)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(title)
                        .font(.caption)
                        .fontWeight(.semibold)
                    if let badge {
                        Text(badge)
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.16)))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(range)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer()

            Text(duration)
                .font(.caption)
                .fontWeight(.medium)
                .monospacedDigit()
        }
    }

    @ViewBuilder
    private func pauseRows(for intervals: [PauseInterval]) -> some View {
        if let summary = MarkdownReportFormatter.pauseSummaryText(for: intervals, timeFormatter: Self.timeFormatter) {
            Label(summary, systemImage: "pause.circle.fill")
                .font(.caption2)
                .foregroundStyle(pauseColor)
                .padding(.leading, 9)
        }
    }

    private var combinedNotes: String? {
        let candidates = [
            block.focusSession?.notes,
            block.shortRestSession?.notes,
            block.longBreakSession?.notes,
            block.liveProjection?.notes
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

        guard !candidates.isEmpty else { return nil }
        return candidates.joined(separator: "\n")
    }

    private func timeRange(_ start: Date, _ end: Date) -> String {
        let s = Self.timeFormatter.string(from: start)
        let e = Self.timeFormatter.string(from: end)
        return s == e ? s : "\(s) – \(e)"
    }
}
