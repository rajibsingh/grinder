import AppKit
import SwiftUI

/// Controls the main Grinder NSWindow's always-on-top level, Spaces visibility,
/// initial top-right screen placement, and global Show/Hide toggling.
@MainActor
final class MainWindowController {
    private weak var window: NSWindow?
    private var hasPositionedInitially = false
    private var currentAlwaysOnTop: Bool = true

    func attach(window: NSWindow, alwaysOnTop: Bool) {
        let isNewWindow = self.window !== window
        self.window = window
        self.currentAlwaysOnTop = alwaysOnTop

        configureAppearance(of: window)
        applyAlwaysOnTop(alwaysOnTop)

        if isNewWindow && !hasPositionedInitially {
            hasPositionedInitially = true
            positionTopRight(window: window)
        }
    }

    func applyAlwaysOnTop(_ enabled: Bool) {
        currentAlwaysOnTop = enabled
        guard let window else { return }
        window.level = enabled ? .floating : .normal
        window.collectionBehavior = enabled
            ? [.canJoinAllSpaces, .fullScreenAuxiliary]
            : [.managed]
    }

    func toggleVisibility() {
        guard let window else {
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        if window.isVisible && !window.isMiniaturized && NSApp.isActive {
            window.orderOut(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func configureAppearance(of window: NSWindow) {
        window.isMovableByWindowBackground = true
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.zoomButton)?.isHidden = true
    }

    private func positionTopRight(window: NSWindow) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visibleFrame = screen.visibleFrame
        let inset: CGFloat = 20
        let windowSize = window.frame.size
        let origin = NSPoint(
            x: visibleFrame.maxX - windowSize.width - inset,
            y: visibleFrame.maxY - windowSize.height - inset
        )
        window.setFrameOrigin(origin)
    }
}

/// Invisible NSView bridge that passes the enclosing NSWindow to MainWindowController.
struct MainWindowAccessor: NSViewRepresentable {
    let controller: MainWindowController
    let alwaysOnTop: Bool

    func makeNSView(context: Context) -> NSView {
        let view = WindowObservingView()
        view.onAttach = { [controller] window in
            Task { @MainActor in
                controller.attach(window: window, alwaysOnTop: alwaysOnTop)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let window = nsView.window {
            controller.attach(window: window, alwaysOnTop: alwaysOnTop)
        }
    }

    private final class WindowObservingView: NSView {
        var onAttach: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                onAttach?(window)
            }
        }
    }
}
