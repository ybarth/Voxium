// HighlightLayerManager.swift
// Voxium – Phase 8 Highlighting
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import SwiftUI

// MARK: - HighlightLayerManager

/// Produces `[HighlightLayer]` from a parsed text structure and the current
/// playback position. The manager determines which spans at each granularity
/// level contain the current word and builds appropriately coloured layers.
///
/// Colour assignments follow the Forge theme:
///   - **word**: moltenOrange, strong opacity
///   - **clause**: moltenOrange, medium-low opacity
///   - **sentence**: sparkGold, medium opacity
///   - **paragraph**: emberRed, light opacity
///   - **bar**: anvilGray, subtle opacity
///   - **ingot**: forgeBlack, very subtle opacity
@Observable
final class HighlightLayerManager {

    // MARK: – Configuration

    /// Controls which granularity levels are visible. Toggle individual levels
    /// on or off to declutter the display.
    var visibleGranularities: Set<TextGranularity> = Set(TextGranularity.allCases)

    /// Per-granularity colour overrides. Falls back to defaults if absent.
    var colorOverrides: [TextGranularity: NSColor] = [:]

    /// Per-granularity opacity overrides. Falls back to defaults if absent.
    var opacityOverrides: [TextGranularity: CGFloat] = [:]

    // MARK: – Defaults

    /// Default colour for each granularity level.
    static let defaultColors: [TextGranularity: NSColor] = [
        .word:      NSColor(ForgeTheme.moltenOrange),
        .clause:    NSColor(ForgeTheme.moltenOrange),
        .sentence:  NSColor(ForgeTheme.sparkGold),
        .paragraph: NSColor(ForgeTheme.emberRed),
        .bar:       NSColor(ForgeTheme.anvilGray),
        .ingot:     NSColor(ForgeTheme.forgeBlack)
    ]

    /// Default opacity for each granularity level.
    static let defaultOpacities: [TextGranularity: CGFloat] = [
        .word:      0.45,
        .clause:    0.20,
        .sentence:  0.18,
        .paragraph: 0.12,
        .bar:       0.08,
        .ingot:     0.04
    ]

    // MARK: – Layer Generation

    /// Updates the highlight layers based on the current playback position.
    ///
    /// - Parameters:
    ///   - wordIndex: The index of the currently-spoken word within the
    ///     flat array of word-level `ParsedSpan`s. Pass `nil` to clear highlights.
    ///   - parsedSpans: The full array of parsed spans at all granularity levels.
    /// - Returns: An array of `HighlightLayer` to pass to `HighlightableTextView`,
    ///   ordered from coarsest to finest.
    func updatePosition(
        wordIndex: Int?,
        parsedSpans: [ParsedSpan]
    ) -> [HighlightLayer] {
        guard let wordIndex else {
            return []
        }

        // Separate spans by granularity.
        let spansByGranularity = Dictionary(grouping: parsedSpans, by: \.granularity)

        // Find the current word span.
        let wordSpans = (spansByGranularity[.word] ?? [])
            .sorted { $0.startOffset < $1.startOffset }

        guard wordIndex >= 0, wordIndex < wordSpans.count else {
            return []
        }

        let currentWordSpan = wordSpans[wordIndex]
        let wordMidpoint = currentWordSpan.startOffset + currentWordSpan.length / 2

        // For each granularity level, find the span that contains the current
        // word position and build a highlight layer.
        var layers: [HighlightLayer] = []

        // Process from coarsest to finest.
        let orderedGranularities: [TextGranularity] = [.ingot, .bar, .paragraph, .sentence, .clause, .word]

        for granularity in orderedGranularities {
            guard visibleGranularities.contains(granularity) else { continue }

            let spansAtLevel = spansByGranularity[granularity] ?? []

            // Find the span(s) that contain the current word midpoint.
            let activeSpans = spansAtLevel.filter { span in
                wordMidpoint >= span.startOffset && wordMidpoint < span.endOffset
            }

            guard !activeSpans.isEmpty else { continue }

            let color = colorOverrides[granularity]
                ?? Self.defaultColors[granularity]
                ?? NSColor.gray

            let opacity = opacityOverrides[granularity]
                ?? Self.defaultOpacities[granularity]
                ?? 0.1

            let ranges = activeSpans.map { span in
                NSRange(location: span.startOffset, length: span.length)
            }

            layers.append(HighlightLayer(
                granularity: granularity,
                ranges: ranges,
                color: color,
                opacity: opacity
            ))
        }

        return layers
    }

    /// Produces highlight layers from a granularity map (provided by the
    /// playback engine), where each entry maps a granularity to its active range.
    ///
    /// - Parameters:
    ///   - wordIndex: The index of the currently-spoken word.
    ///   - granularityMap: A dictionary mapping each granularity to the `NSRange`
    ///     of the enclosing span at that level.
    /// - Returns: An array of `HighlightLayer`.
    func updatePosition(
        wordIndex: Int,
        granularityMap: [TextGranularity: NSRange]
    ) -> [HighlightLayer] {
        var layers: [HighlightLayer] = []

        let orderedGranularities: [TextGranularity] = [.ingot, .bar, .paragraph, .sentence, .clause, .word]

        for granularity in orderedGranularities {
            guard visibleGranularities.contains(granularity) else { continue }
            guard let range = granularityMap[granularity], range.length > 0 else { continue }

            let color = colorOverrides[granularity]
                ?? Self.defaultColors[granularity]
                ?? NSColor.gray

            let opacity = opacityOverrides[granularity]
                ?? Self.defaultOpacities[granularity]
                ?? 0.1

            layers.append(HighlightLayer(
                granularity: granularity,
                ranges: [range],
                color: color,
                opacity: opacity
            ))
        }

        return layers
    }

    // MARK: – Configuration Helpers

    /// Resets all colour and opacity overrides to defaults.
    func resetToDefaults() {
        colorOverrides = [:]
        opacityOverrides = [:]
        visibleGranularities = Set(TextGranularity.allCases)
    }

    /// Sets the colour for a specific granularity level.
    func setColor(_ color: NSColor, for granularity: TextGranularity) {
        colorOverrides[granularity] = color
    }

    /// Sets the opacity for a specific granularity level.
    func setOpacity(_ opacity: CGFloat, for granularity: TextGranularity) {
        opacityOverrides[granularity] = max(0, min(1, opacity))
    }

    /// Toggles visibility of a specific granularity level.
    func toggleVisibility(for granularity: TextGranularity) {
        if visibleGranularities.contains(granularity) {
            visibleGranularities.remove(granularity)
        } else {
            visibleGranularities.insert(granularity)
        }
    }

    /// The effective colour for a granularity level (override or default).
    func effectiveColor(for granularity: TextGranularity) -> NSColor {
        colorOverrides[granularity]
            ?? Self.defaultColors[granularity]
            ?? NSColor.gray
    }

    /// The effective opacity for a granularity level (override or default).
    func effectiveOpacity(for granularity: TextGranularity) -> CGFloat {
        opacityOverrides[granularity]
            ?? Self.defaultOpacities[granularity]
            ?? 0.1
    }
}
