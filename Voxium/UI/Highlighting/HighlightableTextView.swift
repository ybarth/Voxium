// HighlightableTextView.swift
// Voxium – Phase 8 Highlighting
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import SwiftUI

// MARK: - HighlightLayer

/// A single layer of background highlighting applied to text ranges.
/// Multiple layers are painted from coarsest to finest granularity,
/// with finer layers rendered on top at higher opacity.
struct HighlightLayer: Sendable {

    /// The granularity level this layer represents.
    var granularity: TextGranularity

    /// The character ranges to highlight within the text storage.
    var ranges: [NSRange]

    /// The background colour for this layer.
    var color: NSColor

    /// Opacity applied to the background colour (0.0 – 1.0).
    var opacity: CGFloat
}

// MARK: - HighlightableTextView

/// An `NSViewRepresentable` wrapper around `NSTextView` that supports
/// multi-layer background colour highlighting for TTS playback visualisation.
///
/// Layers are painted coarsest-to-finest (ingot bg -> bar -> paragraph ->
/// sentence -> clause -> word), with finer levels on top at higher opacity.
/// Animated transitions smooth the highlight movement during playback.
struct HighlightableTextView: NSViewRepresentable {

    /// The full attributed string to display (read-only text).
    var attributedText: NSAttributedString

    /// The highlight layers to apply, ordered coarsest to finest.
    var layers: [HighlightLayer]

    /// The character range to scroll into view (current playback position).
    var scrollToRange: NSRange?

    /// Whether to animate highlight transitions.
    var animateTransitions: Bool = true

    // MARK: – NSViewRepresentable

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        guard let textView = scrollView.documentView as? NSTextView else {
            return scrollView
        }

        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.drawsBackground = true
        textView.backgroundColor = NSColor(ForgeTheme.forgeBlack)
        textView.textColor = NSColor(ForgeTheme.steamWhite)
        textView.font = NSFont.systemFont(ofSize: 14, weight: .regular)
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false

        // Store reference for updates.
        context.coordinator.textView = textView

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        guard let textStorage = textView.textStorage else { return }

        // Update text content if changed.
        let currentText = textStorage.string
        let newText = attributedText.string
        if currentText != newText {
            textStorage.setAttributedString(attributedText)
        }

        // Apply highlight layers.
        applyHighlights(to: textStorage, animate: animateTransitions, coordinator: context.coordinator)

        // Scroll to visible range.
        if let range = scrollToRange, range.location != NSNotFound {
            let safeRange = NSRange(
                location: min(range.location, textStorage.length),
                length: min(range.length, textStorage.length - min(range.location, textStorage.length))
            )
            if safeRange.length > 0 {
                textView.scrollRangeToVisible(safeRange)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    // MARK: – Highlight Application

    /// Applies all highlight layers to the text storage.
    /// Layers are applied from coarsest (lowest granularity rank) to finest,
    /// so finer highlights paint on top.
    private func applyHighlights(
        to textStorage: NSTextStorage,
        animate: Bool,
        coordinator: Coordinator
    ) {
        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return }

        textStorage.beginEditing()

        // Clear previous background colours.
        textStorage.removeAttribute(.backgroundColor, range: fullRange)

        // Sort layers by granularity: coarsest first (highest rank), finest last.
        let sortedLayers = layers.sorted { $0.granularity > $1.granularity }

        for layer in sortedLayers {
            let layerColor = layer.color.withAlphaComponent(layer.opacity)

            for range in layer.ranges {
                let safeRange = NSRange(
                    location: min(range.location, textStorage.length),
                    length: min(range.length, textStorage.length - min(range.location, textStorage.length))
                )
                guard safeRange.length > 0 else { continue }
                textStorage.addAttribute(.backgroundColor, value: layerColor, range: safeRange)
            }
        }

        textStorage.endEditing()

        // Trigger animated redraw if transitions enabled.
        if animate, let textView = coordinator.textView {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                context.allowsImplicitAnimation = true
                textView.needsDisplay = true
            }
        }
    }

    // MARK: – Coordinator

    final class Coordinator {
        /// Weak reference to the text view for animation triggers.
        weak var textView: NSTextView?
    }
}

// MARK: - Convenience Initialiser

extension HighlightableTextView {

    /// Creates a `HighlightableTextView` from a plain string with default styling.
    init(
        text: String,
        layers: [HighlightLayer] = [],
        scrollToRange: NSRange? = nil,
        animateTransitions: Bool = true
    ) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .regular),
            .foregroundColor: NSColor(ForgeTheme.steamWhite)
        ]
        self.attributedText = NSAttributedString(string: text, attributes: attributes)
        self.layers = layers
        self.scrollToRange = scrollToRange
        self.animateTransitions = animateTransitions
    }
}

// MARK: - Preview

#Preview("Highlightable Text View") {
    HighlightableTextView(
        text: "The quick brown fox jumps over the lazy dog. This is a sample sentence for testing multi-layer highlights.",
        layers: [
            HighlightLayer(
                granularity: .sentence,
                ranges: [NSRange(location: 0, length: 44)],
                color: NSColor(ForgeTheme.sparkGold),
                opacity: 0.15
            ),
            HighlightLayer(
                granularity: .word,
                ranges: [NSRange(location: 4, length: 5)],
                color: NSColor(ForgeTheme.moltenOrange),
                opacity: 0.4
            )
        ]
    )
    .frame(width: 500, height: 300)
}
