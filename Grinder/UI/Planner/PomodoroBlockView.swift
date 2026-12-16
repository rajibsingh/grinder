import SwiftUI

/// Renders a single Pomodoro timeline block (Focus + attached Short Rest, or standalone Long Break),
/// complete with inline Pause bands and distinct projected future styling.
struct PomodoroBlockView: View {
    let block: PlannerPomodoroBlock
    let focusColor: Color
    let restColor: Color
    let pauseColor: Color
    let blockHeight: CGFloat

    @State private var isInspectorPresented = false

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private var primaryColor: Color {
        block.isLongBreak ? restColor : focusColor
    }

    private var totalDuration: TimeInterval {
        max(1, block.end.timeIntervalSince(block.start))
    }

    var body: some View {
        Button {
            isInspectorPresented = true
        } label: {
            ZStack(alignment: .topLeading) {
                segmentsBackground

                contentOverlay
                    .padding(.leading, 10)
                    .padding(.trailing, 8)
                    .padding(.vertical, blockHeight < 24 ? 1 : 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: max(8, blockHeight))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        primaryColor.opacity(block.isLive ? 0.8 : 0.55),
                        lineWidth: block.isLive ? 1.25 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("\(block.taskName) · \(compactRangeText)")
        .popover(isPresented: $isInspectorPresented, arrowEdge: .trailing) {
            PomodoroSessionInspectorPopover(
                block: block,
                focusColor: focusColor,
                restColor: restColor,
                pauseColor: pauseColor
            )
        }
    }

    private var segmentsBackground: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                ForEach(block.segments) { segment in
                    let fraction = max(0, segment.duration / totalDuration)
                    let segHeight = max(1, geo.size.height * fraction)
                    segmentSlice(segment)
                        .frame(width: geo.size.width, height: segHeight)
                }
            }
        }
    }

    @ViewBuilder
    private func segmentSlice(_ segment: PlannerBlockSegment) -> some View {
        let color = segmentColor(for: segment.kind)
        HStack(spacing: 0) {
            // Left color accent bar distinguishing elapsed, projected, rest, and pause bands.
            Rectangle()
                .fill(segment.isProjected ? color.opacity(0.45) : color)
                .frame(width: 4)

            ZStack {
                if segment.kind == .pause {
                    Rectangle()
                        .fill(color.opacity(0.38))
                } else if segment.isProjected {
                    Rectangle()
                        .fill(color.opacity(0.11))
                    ProjectedStripeOverlay(color: color.opacity(0.16))
                } else {
                    Rectangle()
                        .fill(color.opacity(0.24))
                }
            }
        }
    }

    @ViewBuilder
    private var contentOverlay: some View {
        if blockHeight < 13 {
            EmptyView()
        } else if blockHeight < 22 {
            HStack(spacing: 5) {
                if block.isLongBreak {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(restColor)
                }
                Text(block.taskName)
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(compactRangeText)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if block.isLongBreak {
                        Image(systemName: "leaf.fill")
                            .font(.caption2)
                            .foregroundStyle(restColor)
                    }

                    Text(block.taskName)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if block.isLive {
                        Text(block.isPaused ? "Paused" : "Live")
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule()
                                    .fill((block.isPaused ? pauseColor : primaryColor).opacity(0.22))
                            )
                            .foregroundStyle(block.isPaused ? pauseColor : primaryColor)
                    }

                    Spacer(minLength: 4)

                    if hasAttachedShortRest && !block.isLongBreak {
                        Text("+ Rest")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(restColor)
                    }
                }

                Text(compactRangeText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private var hasAttachedShortRest: Bool {
        block.segments.contains { $0.kind == .shortRest }
    }

    private var compactRangeText: String {
        let start = Self.timeFormatter.string(from: block.start)
        let end = Self.timeFormatter.string(from: block.end)
        let mins = max(1, Int((block.end.timeIntervalSince(block.start) / 60).rounded()))
        return "\(start) – \(end) (\(mins)m)"
    }

    private func segmentColor(for kind: PlannerSegmentKind) -> Color {
        switch kind {
        case .focus: return focusColor
        case .shortRest, .longBreak: return restColor
        case .pause: return pauseColor
        }
    }
}

/// Subtle diagonal hatching for projected future portions of an active Pomodoro block.
private struct ProjectedStripeOverlay: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 8
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += spacing
            }
            context.stroke(path, with: .color(color), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}
