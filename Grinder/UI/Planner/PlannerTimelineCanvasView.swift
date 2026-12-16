import SwiftUI

/// Full 24-hour (12:00 AM – 12:00 AM) interactive timeline canvas supporting:
/// - Tracked Task blocks (per-task color, inline pause bands, live growth, edge resize, edit notes/task, delete)
/// - Drag-to-create manual blocks (5-min snap, clamped, no overlap)
/// - Resize, move, inline edit, delete, and floating copy-snap placement (`⌘C`/`⌘V`, right-click, icon, `⌥`-drag)
/// - Live current-time indicator line
struct PlannerTimelineCanvasView: View {
    static let hourHeight: CGFloat = 72
    static let totalHeight: CGFloat = hourHeight * 24
    static let gutterWidth: CGFloat = 56

    let dayStart: Date
    let dayEnd: Date
    let now: Date
    let trackedBlocks: [PlannerTrackedBlock]
    let manualBlocks: [ManualTimeBlockRecord]
    let tasks: [TaskDescriptor]
    let pauseColor: Color
    @Binding var selectedBlockID: UUID?
    @Binding var editingBlockID: UUID?
    @Binding var newlyCreatedBlockID: UUID?
    @Binding var floatingCopySource: ManualTimeBlockRecord?
    @Binding var clipboardBlock: ManualTimeBlockRecord?

    let onCreateManualBlock: (_ start: Date, _ end: Date) -> ManualTimeBlockRecord
    let onUpdateManualBlockTitle: (_ id: UUID, _ title: String) -> Void
    let onUpdateManualBlockRange: (_ id: UUID, _ start: Date, _ end: Date) -> Void
    let onDeleteManualBlock: (_ id: UUID) -> Void
    let onCommitCopiedBlock: (_ title: String, _ start: Date, _ end: Date) -> Void
    let onUpdateTrackedSession: (_ id: UUID, _ task: TaskDescriptor?, _ notes: String) -> Void
    let onUpdateTrackedSessionRange: (_ id: UUID, _ start: Date, _ end: Date) -> Void
    let onDeleteTrackedSession: (_ id: UUID) -> Void

    @State private var creationAnchorDate: Date?
    @State private var creationPreviewRange: TimeRange?

    @State private var activeManualEditID: UUID?
    @State private var activeManualEditRange: TimeRange?

    @State private var activeTrackedResizeID: UUID?
    @State private var activeTrackedResizeRange: TimeRange?

    @State private var floatingCursorY: CGFloat?
    @State private var optionDragCopySource: ManualTimeBlockRecord?

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private var allOccupiedRanges: [TimeRange] {
        trackedBlocks.map(\.timeRange) + manualBlocks.map { TimeRange(start: $0.startedAt, end: $0.endedAt) }
    }

    private func occupiedRanges(excludingManualID excludedID: UUID) -> [TimeRange] {
        trackedBlocks.map(\.timeRange) + manualBlocks
            .filter { $0.id != excludedID }
            .map { TimeRange(start: $0.startedAt, end: $0.endedAt) }
    }

    private func occupiedRanges(excludingSessionID excludedID: UUID) -> [TimeRange] {
        trackedBlocks
            .filter { $0.sessionID != excludedID }
            .map(\.timeRange)
            + manualBlocks.map { TimeRange(start: $0.startedAt, end: $0.endedAt) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            hourGutter

            ZStack(alignment: .topLeading) {
                hourGridLines
                creationBackgroundLayer
                trackedBlocksLayer
                manualBlocksLayer
                creationPreviewLayer
                currentTimeIndicator
                floatingCopyOverlayLayer
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.totalHeight, alignment: .topLeading)
            .coordinateSpace(name: "planner-grid")
            .padding(.trailing, 14)
        }
        .padding(.vertical, 14)
        .background(hiddenShortcutButtons)
    }

    // MARK: - Gutter & Grid Lines

    private var hourGutter: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                Text(Self.hourLabel(for: hour))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .padding(.trailing, 8)
                    .offset(y: -6)
                    .frame(width: Self.gutterWidth, height: Self.hourHeight, alignment: .topTrailing)
                    .id("hour-\(hour)")
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Text(Self.hourLabel(for: 24))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .padding(.trailing, 8)
                .offset(y: 6)
                .id("hour-24")
        }
        .frame(width: Self.gutterWidth, height: Self.totalHeight, alignment: .topTrailing)
    }

    private var hourGridLines: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0...24, id: \.self) { hour in
                Rectangle()
                    .fill(Color.secondary.opacity(0.18))
                    .frame(height: 0.75)
                    .offset(y: CGFloat(hour) * Self.hourHeight)

                if hour < 24 {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.08))
                        .frame(height: 0.5)
                        .offset(y: (CGFloat(hour) + 0.5) * Self.hourHeight)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.totalHeight, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    // MARK: - Drag-to-Create Empty Space Layer

    private var creationBackgroundLayer: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture {
                selectedBlockID = nil
                editingBlockID = nil
            }
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named("planner-grid"))
                    .onChanged { value in
                        guard floatingCopySource == nil else { return }
                        editingBlockID = nil
                        let anchor = creationAnchorDate ?? date(forY: value.startLocation.y)
                        if creationAnchorDate == nil {
                            creationAnchorDate = anchor
                        }
                        let current = date(forY: value.location.y)
                        creationPreviewRange = PlannerCollisionResolver.clampedCreationRange(
                            anchor: anchor,
                            current: current,
                            occupied: allOccupiedRanges,
                            dayStart: dayStart,
                            dayEnd: dayEnd
                        )
                    }
                    .onEnded { _ in
                        if let range = creationPreviewRange {
                            let created = onCreateManualBlock(range.start, range.end)
                            selectedBlockID = created.id
                            newlyCreatedBlockID = created.id
                            editingBlockID = created.id
                        }
                        creationAnchorDate = nil
                        creationPreviewRange = nil
                    }
            )
    }

    @ViewBuilder
    private var creationPreviewLayer: some View {
        if let range = creationPreviewRange {
            let topY = yPosition(for: range.start)
            let height = max(12, yPosition(for: range.end) - topY)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            Color.accentColor.opacity(0.85),
                            style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])
                        )
                )
                .overlay(alignment: .topLeading) {
                    Text("\(Self.timeFormatter.string(from: range.start)) – \(Self.timeFormatter.string(from: range.end)) (\(Int((range.duration / 60).rounded()))m)")
                        .font(.caption2)
                        .fontWeight(.medium)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                }
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .padding(.horizontal, 4)
                .offset(y: topY)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Tracked & Manual Block Layers

    private var trackedBlocksLayer: some View {
        ForEach(trackedBlocks) { block in
            let effectiveRange: TimeRange = (
                block.sessionID != nil && activeTrackedResizeID == block.sessionID
                    ? activeTrackedResizeRange
                    : nil
            ) ?? block.timeRange
            let topY = yPosition(for: effectiveRange.start)
            let height = max(8, yPosition(for: effectiveRange.end) - topY)

            PomodoroBlockView(
                block: block,
                displayRange: effectiveRange,
                tasks: tasks,
                pauseColor: pauseColor,
                blockHeight: height,
                onSaveEdits: { updatedTask, updatedNotes in
                    if let sessionID = block.sessionID {
                        onUpdateTrackedSession(sessionID, updatedTask, updatedNotes)
                    }
                },
                onDelete: {
                    if let sessionID = block.sessionID {
                        onDeleteTrackedSession(sessionID)
                    }
                },
                onResizeChanged: { edge, targetY in
                    guard let sessionID = block.sessionID else { return }
                    let targetDate = date(forY: targetY)
                    let occupied = occupiedRanges(excludingSessionID: sessionID)
                    let resolved = PlannerCollisionResolver.clampedResizeRange(
                        original: block.timeRange,
                        edge: edge,
                        target: targetDate,
                        occupied: occupied,
                        dayStart: dayStart,
                        dayEnd: dayEnd,
                        minimumDuration: PlannerCollisionResolver.minimumTrackedResizeDuration
                    )
                    activeTrackedResizeID = sessionID
                    activeTrackedResizeRange = resolved
                },
                onResizeEnded: { _, _ in
                    if let sessionID = block.sessionID,
                       activeTrackedResizeID == sessionID,
                       let resolved = activeTrackedResizeRange {
                        onUpdateTrackedSessionRange(sessionID, resolved.start, resolved.end)
                    }
                    activeTrackedResizeID = nil
                    activeTrackedResizeRange = nil
                }
            )
            .padding(.horizontal, 4)
            .offset(y: topY)
        }
    }

    private var manualBlocksLayer: some View {
        ForEach(manualBlocks) { block in
            let effectiveRange: TimeRange = (activeManualEditID == block.id ? activeManualEditRange : nil)
                ?? TimeRange(start: block.startedAt, end: block.endedAt)
            let topY = yPosition(for: effectiveRange.start)
            let height = max(12, yPosition(for: effectiveRange.end) - topY)

            ManualBlockView(
                block: block,
                displayRange: effectiveRange,
                blockHeight: height,
                isSelected: selectedBlockID == block.id,
                isEditing: editingBlockID == block.id,
                isNewlyCreated: newlyCreatedBlockID == block.id,
                onSelect: {
                    selectedBlockID = block.id
                    if editingBlockID != block.id {
                        editingBlockID = nil
                    }
                },
                onBeginEdit: {
                    selectedBlockID = block.id
                    newlyCreatedBlockID = nil
                    editingBlockID = block.id
                },
                onCommitEdit: { updatedTitle in
                    onUpdateManualBlockTitle(block.id, updatedTitle)
                    if editingBlockID == block.id {
                        editingBlockID = nil
                    }
                    if newlyCreatedBlockID == block.id {
                        newlyCreatedBlockID = nil
                    }
                },
                onCopy: {
                    beginFloatingCopy(from: block)
                },
                onDelete: {
                    if selectedBlockID == block.id { selectedBlockID = nil }
                    if editingBlockID == block.id { editingBlockID = nil }
                    onDeleteManualBlock(block.id)
                },
                onMoveChanged: { deltaY, cursorY, isOptionPressed in
                    if isOptionPressed {
                        if optionDragCopySource == nil {
                            optionDragCopySource = block
                            clipboardBlock = block
                        }
                        floatingCursorY = cursorY
                    } else {
                        let deltaSeconds = seconds(forDeltaY: deltaY)
                        let proposedStart = block.startedAt.addingTimeInterval(deltaSeconds)
                        let occupied = occupiedRanges(excludingManualID: block.id)
                        if let resolved = PlannerCollisionResolver.clampedMoveRange(
                            duration: block.durationInterval,
                            proposedStart: proposedStart,
                            occupied: occupied,
                            dayStart: dayStart,
                            dayEnd: dayEnd
                        ) {
                            activeManualEditID = block.id
                            activeManualEditRange = resolved
                        }
                    }
                },
                onMoveEnded: { _, cursorY in
                    if let source = optionDragCopySource {
                        let cursorDate = date(forY: cursorY)
                        if let snapped = PlannerCollisionResolver.floatingSnapRange(
                            duration: source.durationInterval,
                            cursorTime: cursorDate,
                            occupied: allOccupiedRanges,
                            dayStart: dayStart,
                            dayEnd: dayEnd
                        ) {
                            onCommitCopiedBlock(source.title, snapped.start, snapped.end)
                        }
                        optionDragCopySource = nil
                        floatingCursorY = nil
                    } else if activeManualEditID == block.id, let resolved = activeManualEditRange {
                        onUpdateManualBlockRange(block.id, resolved.start, resolved.end)
                        activeManualEditID = nil
                        activeManualEditRange = nil
                    }
                },
                onResizeChanged: { edge, targetY in
                    let targetDate = date(forY: targetY)
                    let occupied = occupiedRanges(excludingManualID: block.id)
                    let resolved = PlannerCollisionResolver.clampedResizeRange(
                        original: TimeRange(start: block.startedAt, end: block.endedAt),
                        edge: edge,
                        target: targetDate,
                        occupied: occupied,
                        dayStart: dayStart,
                        dayEnd: dayEnd
                    )
                    activeManualEditID = block.id
                    activeManualEditRange = resolved
                },
                onResizeEnded: { _, _ in
                    if activeManualEditID == block.id, let resolved = activeManualEditRange {
                        onUpdateManualBlockRange(block.id, resolved.start, resolved.end)
                    }
                    activeManualEditID = nil
                    activeManualEditRange = nil
                }
            )
            .padding(.horizontal, 4)
            .offset(y: topY)
        }
    }

    // MARK: - Current Time Indicator

    @ViewBuilder
    private var currentTimeIndicator: some View {
        if now >= dayStart && now <= dayEnd {
            let y = yPosition(for: now)
            HStack(spacing: 0) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 8, height: 8)
                    .offset(x: -4)

                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1.5)
            }
            .offset(y: y - 4)
            .allowsHitTesting(false)
        }
    }

    // MARK: - Floating Copy-Snap Overlay

    @ViewBuilder
    private var floatingCopyOverlayLayer: some View {
        if let activeCopy = floatingCopySource ?? optionDragCopySource {
            let isInteractiveOverlay = floatingCopySource != nil
            let cursorY = floatingCursorY ?? yPosition(for: now)
            let cursorTime = date(forY: cursorY)
            let snapped = PlannerCollisionResolver.floatingSnapRange(
                duration: activeCopy.durationInterval,
                cursorTime: cursorTime,
                occupied: allOccupiedRanges,
                dayStart: dayStart,
                dayEnd: dayEnd
            )
            let ghostHeight = max(16, CGFloat(activeCopy.durationInterval / 3600) * Self.hourHeight)

            ZStack(alignment: .topLeading) {
                if isInteractiveOverlay {
                    Color.clear
                        .contentShape(Rectangle())
                        .onContinuousHover(coordinateSpace: .named("planner-grid")) { phase in
                            switch phase {
                            case .active(let location):
                                floatingCursorY = location.y
                            case .ended:
                                break
                            }
                        }
                        .onTapGesture {
                            if let snapped {
                                onCommitCopiedBlock(activeCopy.title, snapped.start, snapped.end)
                                floatingCopySource = nil
                                floatingCursorY = nil
                            }
                        }
                }

                if let snapped {
                    let snappedY = yPosition(for: snapped.start)
                    floatingGhostCard(
                        title: activeCopy.title,
                        subtitle: "Click to place · \(Self.timeFormatter.string(from: snapped.start)) – \(Self.timeFormatter.string(from: snapped.end))",
                        isValid: true
                    )
                    .frame(height: ghostHeight)
                    .padding(.horizontal, 4)
                    .offset(y: snappedY)
                    .allowsHitTesting(false)
                } else {
                    let clampedTop = min(max(0, cursorY - ghostHeight / 2), Self.totalHeight - ghostHeight)
                    let mins = max(5, Int((activeCopy.durationInterval / 60).rounded()))
                    floatingGhostCard(
                        title: activeCopy.title,
                        subtitle: "Needs a \(mins)m open gap to snap",
                        isValid: false
                    )
                    .frame(height: ghostHeight)
                    .padding(.horizontal, 4)
                    .offset(y: clampedTop)
                    .allowsHitTesting(false)
                }
            }
        }
    }

    private func floatingGhostCard(title: String, subtitle: String, isValid: Bool) -> some View {
        let tint: Color = isValid ? .accentColor : .red
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(tint.opacity(isValid ? 0.16 : 0.10))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        tint.opacity(0.85),
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])
                    )
            )
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(isValid ? Color.accentColor : Color.red)
                        .lineLimit(1)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
            }
            .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
    }

    // MARK: - Keyboard Shortcuts

    private var hiddenShortcutButtons: some View {
        Group {
            if editingBlockID == nil {
                Button("") {
                    if let selectedID = selectedBlockID,
                       let block = manualBlocks.first(where: { $0.id == selectedID }) {
                        clipboardBlock = block
                    }
                }
                .keyboardShortcut("c", modifiers: .command)

                Button("") {
                    if let copied = clipboardBlock {
                        floatingCopySource = copied
                    } else if let selectedID = selectedBlockID,
                              let block = manualBlocks.first(where: { $0.id == selectedID }) {
                        beginFloatingCopy(from: block)
                    }
                }
                .keyboardShortcut("v", modifiers: .command)

                Button("") {
                    if let selectedID = selectedBlockID {
                        onDeleteManualBlock(selectedID)
                        selectedBlockID = nil
                    }
                }
                .keyboardShortcut(.delete, modifiers: [])
            }

            Button("") {
                if floatingCopySource != nil {
                    floatingCopySource = nil
                    floatingCursorY = nil
                } else if editingBlockID != nil {
                    editingBlockID = nil
                } else {
                    selectedBlockID = nil
                }
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
    }

    // MARK: - Helpers

    private func beginFloatingCopy(from block: ManualTimeBlockRecord) {
        clipboardBlock = block
        floatingCopySource = block
        editingBlockID = nil
    }

    private func yPosition(for date: Date) -> CGFloat {
        let elapsed = date.timeIntervalSince(dayStart)
        let clamped = min(24 * 3600, max(0, elapsed))
        return CGFloat(clamped / 3600) * Self.hourHeight
    }

    private func date(forY y: CGFloat) -> Date {
        let clampedY = min(Self.totalHeight, max(0, y))
        let seconds = TimeInterval(clampedY / Self.hourHeight) * 3600
        return dayStart.addingTimeInterval(seconds)
    }

    private func seconds(forDeltaY deltaY: CGFloat) -> TimeInterval {
        TimeInterval(deltaY / Self.hourHeight) * 3600
    }

    private static func hourLabel(for hour: Int) -> String {
        switch hour {
        case 0, 24: return "12 AM"
        case 12: return "12 PM"
        case 1..<12: return "\(hour) AM"
        default: return "\(hour - 12) PM"
        }
    }
}
