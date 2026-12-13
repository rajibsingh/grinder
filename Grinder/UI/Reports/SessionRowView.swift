import SwiftUI

struct SessionRowView: View {
    let session: FocusSessionRecord
    let focusColor: Color
    let restColor: Color
    let onUpdateNotes: (String) -> Void
    let onDelete: () -> Void

    @State private var isEditingNotes = false
    @State private var draftNotes = ""

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private var indicatorColor: Color {
        session.isFocus ? focusColor : restColor
    }

    private var timeRangeText: String {
        let start = Self.timeFormatter.string(from: session.startedAt)
        let end = Self.timeFormatter.string(from: session.endedAt)
        return start == end ? start : "\(start) – \(end)"
    }

    private var durationLabel: String {
        if session.wasSkipped && session.durationSeconds == 0 {
            return "Skipped"
        }
        return DurationFormatter.humanReadable(seconds: session.durationSeconds)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(session.wasEndedEarly || session.wasSkipped ? indicatorColor.opacity(0.45) : indicatorColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.taskNameSnapshot)
                        .font(.body)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if session.isRest {
                        phaseBadge(title: session.phase.displayTitle, tint: restColor)
                    }

                    if session.wasSkipped {
                        statusBadge(title: "Skipped")
                    } else if session.wasEndedEarly {
                        statusBadge(title: "Partial")
                    }
                }

                Text(timeRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                if !session.notes.isEmpty {
                    Text(session.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Text(durationLabel)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(session.wasSkipped && session.durationSeconds == 0 ? .secondary : .primary)
                    .monospacedDigit()

                Button {
                    draftNotes = session.notes
                    isEditingNotes = true
                } label: {
                    Image(systemName: session.notes.isEmpty ? "note.text.badge.plus" : "note.text")
                        .font(.caption)
                        .foregroundStyle(session.notes.isEmpty ? Color.secondary : indicatorColor)
                }
                .buttonStyle(.borderless)
                .help(session.notes.isEmpty ? "Add note" : "Edit note")
                .popover(isPresented: $isEditingNotes, arrowEdge: .trailing) {
                    noteEditorPopover
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Delete session")
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 6)
    }

    private func phaseBadge(title: String, tint: Color) -> some View {
        Text(title)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(tint.opacity(0.16))
            )
            .foregroundStyle(tint)
    }

    private func statusBadge(title: String) -> some View {
        Text(title)
            .font(.caption2)
            .fontWeight(.medium)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(Color.secondary.opacity(0.16))
            )
            .foregroundStyle(.secondary)
    }

    private var noteEditorPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Session Note")
                .font(.headline)

            TextEditor(text: $draftNotes)
                .font(.callout)
                .frame(width: 240, height: 84)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(.separator, lineWidth: 0.75)
                )

            HStack {
                if !draftNotes.isEmpty {
                    Button("Clear") {
                        draftNotes = ""
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") {
                    isEditingNotes = false
                }
                .controlSize(.small)

                Button("Save") {
                    onUpdateNotes(draftNotes)
                    isEditingNotes = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
    }
}
