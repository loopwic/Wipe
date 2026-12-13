import AppKit
import Carbon.HIToolbox
import SwiftUI

private final class CoverWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // Borderless windows must cover the menu bar and dock, including on secondary displays.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

@Observable
final class ScreenCovers: ScreenCovering {
    private(set) var controlsVisible = true
    @ObservationIgnored private var windows: [CoverWindow] = []
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var hideAt: CleaningRun.Instant = .now

    func show(for session: CleaningSession) -> Bool {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        let primary = NSScreen.main ?? screens[0]
        // A screen-saver level window covers both menu bar and Dock. Changing
        // presentation options can synchronously change NSScreen.visibleFrame.
        for screen in screens {
            let window = CoverWindow(
                contentRect: screen.frame, styleMask: .borderless,
                backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.backgroundColor = .black
            window.isOpaque = true
            window.hasShadow = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            window.acceptsMouseMovedEvents = true
            window.contentView = NSHostingView(rootView: ScreenCoverView(session: session, covers: self))
            window.setFrame(screen.frame, display: true)
            guard session.run != nil else { return false }
            windows.append(window)
            if screen == primary {
                window.makeKeyAndOrderFront(nil)
            } else {
                window.orderFront(nil)
            }
            guard session.run != nil, window.isVisible else { return false }
        }

        // Local events only. Screen-only mode does not install a global filter.
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .keyDown, .keyUp]
        ) { [weak self, weak session] event in
            if event.type == .keyDown || event.type == .keyUp {
                if event.keyCode == kVK_Escape {
                    session?.escapeChanged(isDown: event.type == .keyDown)
                    return nil
                }
            } else {
                self?.revealControls()
            }
            return event
        }
        revealControls()
        return true
    }

    private func revealControls() {
        hideAt = .now + .seconds(3)
        if !controlsVisible {
            NSCursor.setHiddenUntilMouseMoves(false)
            controlsVisible = true
        }
    }

    func update(at now: CleaningRun.Instant, holdingEscape: Bool) {
        if holdingEscape {
            revealControls()
        } else if controlsVisible && now >= hideAt {
            controlsVisible = false
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    func dismiss() {
        guard monitor != nil || !windows.isEmpty else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NSCursor.setHiddenUntilMouseMoves(false)
        let closing = windows
        windows.removeAll()
        for window in closing {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
    }
}
