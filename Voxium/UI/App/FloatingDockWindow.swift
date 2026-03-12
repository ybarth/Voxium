// FloatingDockWindow.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit

// MARK: - FloatingDockWindow

/// A borderless, always-on-top NSPanel that hosts the Voxium floating dock.
/// The panel floats above all windows, doesn't steal focus, and snaps to
/// screen edges when dragged near them.
final class FloatingDockWindow: NSPanel {

    // MARK: – Edge Snap Configuration

    /// Distance in points from the screen edge at which snapping activates.
    private let snapThreshold: CGFloat = 20

    /// Duration of the snap animation.
    private let snapAnimationDuration: TimeInterval = 0.2

    // MARK: – Dragging State

    private var dragStartLocation: NSPoint = .zero

    // MARK: – Init

    /// Creates the floating dock panel with the specified content size.
    init(contentSize: NSSize = NSSize(width: 320, height: 480)) {
        super.init(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.nonactivatingPanel, .borderless, .utilityWindow],
            backing: .buffered,
            defer: true
        )
        configurePanel()
    }

    // MARK: – NSPanel Overrides

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    // MARK: – Show / Hide

    /// Shows the panel without stealing activation from the current app.
    func showWithoutActivation() {
        orderFrontRegardless()
    }

    /// Hides the panel.
    func dismiss() {
        orderOut(nil)
    }

    // MARK: – Dragging

    override func mouseDown(with event: NSEvent) {
        dragStartLocation = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let screen = screen else { return }

        let currentLocation = event.locationInWindow
        var origin = frame.origin

        origin.x += currentLocation.x - dragStartLocation.x
        origin.y += currentLocation.y - dragStartLocation.y

        // Clamp to visible screen area.
        let visibleFrame = screen.visibleFrame
        origin.x = max(visibleFrame.minX, min(origin.x, visibleFrame.maxX - frame.width))
        origin.y = max(visibleFrame.minY, min(origin.y, visibleFrame.maxY - frame.height))

        setFrameOrigin(origin)
    }

    override func mouseUp(with event: NSEvent) {
        snapToEdgeIfNeeded()
    }

    // MARK: – Private

    private func configurePanel() {
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false   // We handle dragging manually for snap support.
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow

        // Centre on screen initially.
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.maxX - frame.width - 16
            let y = screenFrame.midY - frame.height / 2
            setFrameOrigin(NSPoint(x: x, y: y))
        }
    }

    /// Snaps the panel to the nearest screen edge if within `snapThreshold`.
    private func snapToEdgeIfNeeded() {
        guard let screen = screen else { return }

        let visibleFrame = screen.visibleFrame
        var snappedOrigin = frame.origin
        var didSnap = false

        // Left edge
        if abs(frame.minX - visibleFrame.minX) <= snapThreshold {
            snappedOrigin.x = visibleFrame.minX
            didSnap = true
        }

        // Right edge
        if abs(frame.maxX - visibleFrame.maxX) <= snapThreshold {
            snappedOrigin.x = visibleFrame.maxX - frame.width
            didSnap = true
        }

        // Bottom edge
        if abs(frame.minY - visibleFrame.minY) <= snapThreshold {
            snappedOrigin.y = visibleFrame.minY
            didSnap = true
        }

        // Top edge
        if abs(frame.maxY - visibleFrame.maxY) <= snapThreshold {
            snappedOrigin.y = visibleFrame.maxY - frame.height
            didSnap = true
        }

        guard didSnap else { return }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = snapAnimationDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.animator().setFrameOrigin(snappedOrigin)
        }
    }
}
