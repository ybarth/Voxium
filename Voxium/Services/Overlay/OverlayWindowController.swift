// OverlayWindowController.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import os

// MARK: - HighlightItem

/// Describes a single highlight to be drawn on the overlay.
struct HighlightItem: Sendable, Identifiable {

    let id = UUID()

    /// The screen rectangle to highlight.
    let rect: CGRect

    /// Fill colour with opacity.
    let color: NSColor

    /// Border colour (if any).
    let borderColor: NSColor?

    /// Border width.
    let borderWidth: CGFloat

    /// Corner radius.
    let cornerRadius: CGFloat

    init(
        rect: CGRect,
        color: NSColor = NSColor.systemYellow.withAlphaComponent(0.3),
        borderColor: NSColor? = NSColor.systemYellow,
        borderWidth: CGFloat = 2.0,
        cornerRadius: CGFloat = 4.0
    ) {
        self.rect = rect
        self.color = color
        self.borderColor = borderColor
        self.borderWidth = borderWidth
        self.cornerRadius = cornerRadius
    }
}

// MARK: - OverlayWindowController

/// Manages a transparent NSPanel that floats above all windows to display
/// text highlights and selection indicators.
///
/// The panel ignores mouse events so it never interferes with the user's
/// interaction with underlying applications.
@MainActor
final class OverlayWindowController {

    // MARK: – Properties

    /// The transparent overlay panel.
    private var panel: NSPanel?

    /// The custom view that draws highlights.
    private var highlightView: OverlayHighlightView?

    /// Whether the overlay is currently visible.
    private(set) var isVisible: Bool = false

    private let logger = Logger(subsystem: "com.voxium.app", category: "OverlayWindowController")

    // MARK: – Init

    init() {}

    // MARK: – Public API

    /// Show the overlay with the given highlight items.
    /// - Parameter highlights: The rectangles to highlight on screen.
    func show(highlights: [HighlightItem]) {
        guard !highlights.isEmpty else {
            hide()
            return
        }

        let screen = bestScreen(for: highlights)
        let screenFrame = screen.frame

        if panel == nil {
            createPanel(frame: screenFrame)
        }

        guard let panel, let highlightView else { return }

        // Reposition panel to cover the target screen.
        panel.setFrame(screenFrame, display: false)

        // Convert highlight rects from screen coordinates to panel-local coordinates.
        let localHighlights = highlights.map { item in
            HighlightItem(
                rect: CGRect(
                    x: item.rect.origin.x - screenFrame.origin.x,
                    y: item.rect.origin.y - screenFrame.origin.y,
                    width: item.rect.width,
                    height: item.rect.height
                ),
                color: item.color,
                borderColor: item.borderColor,
                borderWidth: item.borderWidth,
                cornerRadius: item.cornerRadius
            )
        }

        highlightView.highlights = localHighlights
        highlightView.needsDisplay = true

        panel.orderFrontRegardless()
        isVisible = true

        logger.debug("Overlay shown with \(highlights.count) highlight(s) on screen: \(screen.localizedName)")
    }

    /// Hide the overlay.
    func hide() {
        panel?.orderOut(nil)
        highlightView?.highlights = []
        isVisible = false
        logger.debug("Overlay hidden.")
    }

    /// Update the overlay with new highlight items (animated).
    func update(highlights: [HighlightItem]) {
        guard !highlights.isEmpty else {
            hide()
            return
        }

        if !isVisible {
            show(highlights: highlights)
            return
        }

        let screen = bestScreen(for: highlights)
        let screenFrame = screen.frame

        guard let panel, let highlightView else { return }

        panel.setFrame(screenFrame, display: false)

        let localHighlights = highlights.map { item in
            HighlightItem(
                rect: CGRect(
                    x: item.rect.origin.x - screenFrame.origin.x,
                    y: item.rect.origin.y - screenFrame.origin.y,
                    width: item.rect.width,
                    height: item.rect.height
                ),
                color: item.color,
                borderColor: item.borderColor,
                borderWidth: item.borderWidth,
                cornerRadius: item.cornerRadius
            )
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            highlightView.animator().highlights = localHighlights
        }

        highlightView.needsDisplay = true
    }

    /// Tear down the overlay panel completely.
    func teardown() {
        hide()
        panel?.close()
        panel = nil
        highlightView = nil
    }

    // MARK: – Private

    /// Creates the transparent overlay panel.
    private func createPanel(frame: NSRect) {
        let overlayPanel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        overlayPanel.isOpaque = false
        overlayPanel.backgroundColor = .clear
        overlayPanel.hasShadow = false
        overlayPanel.level = .screenSaver
        overlayPanel.ignoresMouseEvents = true
        overlayPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        overlayPanel.isReleasedWhenClosed = false
        overlayPanel.hidesOnDeactivate = false

        let view = OverlayHighlightView(frame: frame)
        view.autoresizingMask = [.width, .height]
        overlayPanel.contentView = view

        self.panel = overlayPanel
        self.highlightView = view
    }

    /// Determines the best screen to display the overlay on based on where
    /// the majority of highlights are located.
    private func bestScreen(for highlights: [HighlightItem]) -> NSScreen {
        guard let screens = NSScreen.screens as [NSScreen]?, !screens.isEmpty else {
            return NSScreen.main ?? NSScreen.screens.first!
        }

        // For a single highlight, pick the screen it's on.
        if highlights.count == 1 {
            let rect = highlights[0].rect
            for screen in screens {
                if screen.frame.contains(rect.origin) {
                    return screen
                }
            }
        }

        // For multiple highlights, pick the screen that contains the most highlights.
        var screenCounts: [Int: Int] = [:]  // screen hash -> count
        var screenMap: [Int: NSScreen] = [:]

        for screen in screens {
            let hash = screen.hash
            screenMap[hash] = screen
            screenCounts[hash] = 0
        }

        for item in highlights {
            for screen in screens {
                if screen.frame.intersects(item.rect) {
                    screenCounts[screen.hash, default: 0] += 1
                }
            }
        }

        if let bestHash = screenCounts.max(by: { $0.value < $1.value })?.key,
           let bestScreen = screenMap[bestHash] {
            return bestScreen
        }

        return NSScreen.main ?? screens[0]
    }
}
