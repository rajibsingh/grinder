import SwiftUI

struct CircularProgressRing: View {
    let progress: Double
    let remainingTimeText: String
    let activeColor: Color
    let lineWidth: CGFloat

    init(
        progress: Double,
        remainingTimeText: String,
        activeColor: Color,
        lineWidth: CGFloat = 9
    ) {
        self.progress = progress
        self.remainingTimeText = remainingTimeText
        self.activeColor = activeColor
        self.lineWidth = lineWidth
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(
                        activeColor.opacity(0.16),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )

                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                    .stroke(
                        activeColor,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.25), value: progress)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(minWidth: 74, maxWidth: 120)
            .padding(lineWidth / 2)

            Text(remainingTimeText)
                .font(.system(.callout, design: .monospaced))
                .fontWeight(.medium)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .accessibilityLabel("Remaining time \(remainingTimeText)")
        }
    }
}
