import AppKit
import SwiftUI

/// Renders a manual time block with a distinct dashed border and less vibrant fill,
/// supporting inline text editing, top/bottom resizing, drag moving, Option-drag copy,
/// hover actions, and a right-click context menu.
struct ManualBlockView: View {
    let block: ManualTimeBlockRecord
    let displayRange: TimeRange
    let blockHeight: CGFloat
    let isSelected: Bool
    let isEditing: Bool
    let isNewlyCreated: Bool
    let onSelect: () -> Void
    let onBeginEdit: () -> Void
    let onCommitEdit: (String) -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onMoveChanged: (_ dragDeltaY: CGFloat, _ cursorY: CGFloat, _ isOptionPressed: Bool) -> Void
    let onMoveEnded: (_ dragDeltaY: CGFloat, _ cursorY: CGFloat) -> Void
    let onResizeChanged: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void
    let onResizeEnded: (_ edge: ManualBlockResizeEdge, _ targetY: CGFloat) -> Void

    @State private var draftTitle = ""
    @State private var isHovered = false
    @State private var isTopHandleHovered = false
    @State private var isBottomHandleHovered = false
    @State private var activeDragStartedWithOption: Bool?
    @State private var activeDragStartY: CGFloat?
    @FocusState private var isTextFieldFocused: Bool

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        ZStack(alignment: .topLeading) {
            backgroundShape

            contentBody
                .padding(.horizontal, 9)
                .padding(.vertical, blockHeight < 22 ? 1 : 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(12, blockHeight))
        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                onBeginEdit()
            }
        )
        .onTapGesture {
            onSelect()
        }
        .gesture(bodyMoveOrOptionCopyGesture)
        .overlay(alignment: .top) {
            resizeHandle(edge: .top, isHovered: $isTopHandleHovered)
        }
        .overlay(alignment: .bottom) {
            resizeHandle(edge: .bottom, isHovered: $isBottomHandleHovered)
        }
        .contextMenu {
            Button("Edit Description") {
                onBeginEdit()
            }
            Button("Copy Block") {
                onCopy()
            }
            Divider()
            Button("Delete Block", role: .destructive) {
                onDelete()
            }
        }
        .onAppear {
            if isEditing {
                startInlineEdit()
            }
        }
        .onChange(of: isEditing) { _, editing in
            if editing {
                startInlineEdit()
            } else {
                isTextFieldFocused = false
            }
        }
        .onChange(of: isTextFieldFocused) { _, focused in
            if !focused && isEditing {
                onCommitEdit(draftTitle)
            }
        }
        .onDisappear {
            if isTopHandleHovered {
                NSCursor.pop()
                isTopHandleHovered = false
            }
            if isBottomHandleHovered {
                NSCursor.pop()
                isBottomHandleHovered = false
            }
        }
    }

    private var backgroundShape: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(
                isSelected
                    ? Color.primary.opacity(0.085)
                    : Color.secondary.opacity(isHovered ? 0.13 : 0.09)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.55),
                        style: StrokeStyle(lineWidth: isSelected ? 1.5 : 1.15, dash: [5, 3])
                    )
            )
    }

    @ViewBuilder
    private var contentBody: some View {
        if isEditing {
            HStack(spacing: 6) {
                TextField("What are you working on?", text: $draftTitle)
                    .textFieldStyle(.plain)
                    .font(.caption)
                    .focused($isTextFieldFocused)
                    .onSubmit {
                        onCommitEdit(draftTitle)
                    }

                Button("Done") {
                    onCommitEdit(draftTitle)
                }
                .buttonStyle(.borderless)
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        } else if blockHeight < 24 {
            HStack(spacing: 6) {
                Text(block.title)
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundStyle(.primary.opacity(0.85))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isHovered || isSelected {
                    hoverActionButtons
                } else {
                    Text(compactRangeText)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(block.title)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.primary.opacity(0.88))
                        .lineLimit(2)

                    Spacer(minLength: 4)

                    if isHovered || isSelected {
                        hoverActionButtons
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

    private var hoverActionButtons: some View {
        HStack(spacing: 4) {
            Button(action: onBeginEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Edit description")

            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Copy block (⌘C / ⌥-drag)")

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .help("Delete block")
        }
    }

    private var bodyMoveOrOptionCopyGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("planner-grid"))
            .onChanged { value in
                guard !isEditing else { return }
                let isOption: Bool
                if let captured = activeDragStartedWithOption {
                    isOption = captured
                } else {
                    isOption = NSEvent.modifierFlags.contains(.option)
                    activeDragStartedWithOption = isOption
                    activeDragStartY = value.startLocation.y
                }
                let deltaY = value.location.y - (activeDragStartY ?? value.startLocation.y)
                onMoveChanged(deltaY, value.location.y, isOption)
            }
            .onEnded { value in
                guard !isEditing else { return }
                let wasActive = activeDragStartedWithOption != nil
                let deltaY = value.location.y - (activeDragStartY ?? value.startLocation.y)
                activeDragStartedWithOption = nil
                activeDragStartY = nil
                guard wasActive else { return }
                onMoveEnded(deltaY, value.location.y)
            }
    }

    private func resizeHandle(edge: ManualBlockResizeEdge, isHovered: Binding<Bool>) -> some View {
        Color.clear
            .frame(height: 6)
            .contentShape(Rectangle())
            .onHover { hovering in
                if hovering && !isHovered.wrappedValue {
                    isHovered.wrappedValue = true
                    NSCursor.resizeUpDown.push()
                } else if !hovering && isHovered.wrappedValue {
                    isHovered.wrappedValue = false
                    NSCursor.pop()
                }
            }
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .named("planner-grid"))
                    .onChanged { value in
                        guard !isEditing else { return }
                        onResizeChanged(edge, value.location.y)
                    }
                    .onEnded { value in
                        guard !isEditing else { return }
                        onResizeEnded(edge, value.location.y)
                    }
            )
    }

    private var compactRangeText: String {
        let start = Self.timeFormatter.string(from: displayRange.start)
        let end = Self.timeFormatter.string(from: displayRange.end)
        let mins = max(1, Int((displayRange.duration / 60).rounded()))
        return "\(start) – \(end) (\(mins)m)"
    }

    private func startInlineEdit() {
        draftTitle = (isNewlyCreated && block.title == "Untitled") ? "" : block.title
        DispatchQueue.main.async {
            isTextFieldFocused = true
        }
    }
}
