// OverlayHighlightView.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import QuartzCore

// MARK: - OverlayHighlightView

/// A transparent NSView that draws highlight rectangles over screen content.
/// Supports multiple highlights with different colours and opacities, and
/// animatable transitions between highlight positions.
final class OverlayHighlightView: NSView {

    // MARK: – Properties

    /// The current set of highlights to draw.
    var highlights: [HighlightItem] = [] {
        didSet {
            needsDisplay = true
        }
    }

    /// Whether to animate transitions between highlight states.
    var animateTransitions: Bool = true

    /// Duration of transition animations in seconds.
    var transitionDuration: CFTimeInterval = 0.25

    /// Sublayers used for animatable highlights.
    private var highlightLayers: [CAShapeLayer] = []

    // MARK: – Init

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    // MARK: – Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        // Clear the entire view.
        context.clear(bounds)

        for item in highlights {
            drawHighlight(item, in: context)
        }
    }

    /// Draws a single highlight rectangle using Core Graphics.
    private func drawHighlight(_ item: HighlightItem, in context: CGContext) {
        let rect = item.rect
        let cornerRadius = item.cornerRadius

        // Create the rounded rect path.
        let path = CGPath(
            roundedRect: rect,
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )

        // Fill.
        context.setFillColor(item.color.cgColor)
        context.addPath(path)
        context.fillPath()

        // Border.
        if let borderColor = item.borderColor, item.borderWidth > 0 {
            context.setStrokeColor(borderColor.cgColor)
            context.setLineWidth(item.borderWidth)
            context.addPath(path)
            context.strokePath()
        }
    }

    // MARK: – Layer-Based Animation

    /// Updates highlights with smooth layer-based animations.
    /// Call this instead of directly setting `highlights` when animation is desired.
    func updateHighlightsAnimated(_ newHighlights: [HighlightItem]) {
        guard let layer else {
            highlights = newHighlights
            return
        }

        // Remove excess layers.
        while highlightLayers.count > newHighlights.count {
            let removed = highlightLayers.removeLast()
            removed.removeFromSuperlayer()
        }

        // Add new layers if needed.
        while highlightLayers.count < newHighlights.count {
            let shapeLayer = CAShapeLayer()
            layer.addSublayer(shapeLayer)
            highlightLayers.append(shapeLayer)
        }

        // Animate each layer to its new position.
        CATransaction.begin()
        CATransaction.setAnimationDuration(transitionDuration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))

        for (index, item) in newHighlights.enumerated() {
            let shapeLayer = highlightLayers[index]

            let path = CGPath(
                roundedRect: item.rect,
                cornerWidth: item.cornerRadius,
                cornerHeight: item.cornerRadius,
                transform: nil
            )

            shapeLayer.path = path
            shapeLayer.fillColor = item.color.cgColor
            shapeLayer.strokeColor = item.borderColor?.cgColor
            shapeLayer.lineWidth = item.borderWidth
        }

        CATransaction.commit()

        // Update the stored highlights (without triggering needsDisplay since layers handle it).
        self.highlights = newHighlights
    }

    /// Fade out all highlight layers.
    func fadeOutHighlights(duration: CFTimeInterval = 0.3, completion: (() -> Void)? = nil) {
        guard let layer else {
            highlights = []
            completion?()
            return
        }

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock { [weak self] in
            self?.removeAllHighlightLayers()
            self?.highlights = []
            completion?()
        }

        for shapeLayer in highlightLayers {
            shapeLayer.opacity = 0
        }

        CATransaction.commit()
    }

    // MARK: – Private Helpers

    /// Removes all highlight sublayers.
    private func removeAllHighlightLayers() {
        for shapeLayer in highlightLayers {
            shapeLayer.removeFromSuperlayer()
        }
        highlightLayers.removeAll()
    }

    // MARK: – Hit Testing

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Always pass through mouse events.
        return nil
    }

    // MARK: – Accessibility

    override func isAccessibilityElement() -> Bool {
        false
    }
}
