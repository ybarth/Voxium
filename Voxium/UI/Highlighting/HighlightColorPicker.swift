// HighlightColorPicker.swift
// Voxium – Phase 8 Highlighting
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import SwiftUI

// MARK: - HighlightColorPicker

/// SwiftUI view for configuring highlight colours and opacities per
/// `TextGranularity` level. Includes a live preview strip showing sample
/// text with the current highlight configuration.
struct HighlightColorPicker: View {

    /// The highlight layer manager whose overrides are being configured.
    @Bindable var manager: HighlightLayerManager

    /// Sample text for the preview strip.
    private let sampleText = "The quick brown fox jumps over the lazy dog. A second sentence follows. And then a third."

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header.
            HStack {
                Text("Highlight Colours")
                    .font(ForgeTheme.titleFont(size: 16))
                    .foregroundStyle(ForgeTheme.steamWhite)
                Spacer()
                Button("Reset to Defaults") {
                    manager.resetToDefaults()
                }
                .buttonStyle(.forgeButton(isPrimary: false))
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            // Per-granularity controls.
            ForEach(displayGranularities, id: \.self) { granularity in
                granularityRow(for: granularity)
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            // Preview strip.
            previewSection
        }
        .padding(16)
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Granularity Row

    @ViewBuilder
    private func granularityRow(for granularity: TextGranularity) -> some View {
        HStack(spacing: 12) {
            // Visibility toggle.
            Toggle(isOn: Binding(
                get: { manager.visibleGranularities.contains(granularity) },
                set: { _ in manager.toggleVisibility(for: granularity) }
            )) {
                EmptyView()
            }
            .toggleStyle(.checkbox)

            // Label.
            Text(granularity.displayName)
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(
                    manager.visibleGranularities.contains(granularity)
                        ? ForgeTheme.steamWhite
                        : ForgeTheme.cooledSteel.opacity(0.5)
                )
                .frame(width: 80, alignment: .leading)

            // Colour picker.
            ColorPicker(
                "",
                selection: colorBinding(for: granularity),
                supportsOpacity: false
            )
            .labelsHidden()
            .disabled(!manager.visibleGranularities.contains(granularity))

            // Opacity slider.
            HStack(spacing: 6) {
                Text("Opacity")
                    .font(ForgeTheme.captionFont(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                Slider(
                    value: opacityBinding(for: granularity),
                    in: 0...1,
                    step: 0.05
                )
                .frame(width: 100)
                .disabled(!manager.visibleGranularities.contains(granularity))

                Text(String(format: "%.0f%%", manager.effectiveOpacity(for: granularity) * 100))
                    .font(ForgeTheme.monoFont(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                    .frame(width: 32, alignment: .trailing)
            }

            // Colour swatch preview.
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(manager.effectiveColor(for: granularity))
                    .opacity(manager.effectiveOpacity(for: granularity)))
                .frame(width: 30, height: 20)
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(ForgeTheme.cooledSteel.opacity(0.3), lineWidth: 0.5)
                )
        }
        .padding(.vertical, 2)
    }

    // MARK: – Preview Section

    @ViewBuilder
    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Preview")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)

            HighlightableTextView(
                text: sampleText,
                layers: previewLayers,
                animateTransitions: false
            )
            .frame(height: 80)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(ForgeTheme.cooledSteel.opacity(0.2), lineWidth: 0.5)
            )
        }
    }

    // MARK: – Bindings

    private func colorBinding(for granularity: TextGranularity) -> Binding<Color> {
        Binding<Color>(
            get: {
                Color(manager.effectiveColor(for: granularity))
            },
            set: { newColor in
                manager.setColor(NSColor(newColor), for: granularity)
            }
        )
    }

    private func opacityBinding(for granularity: TextGranularity) -> Binding<CGFloat> {
        Binding<CGFloat>(
            get: {
                manager.effectiveOpacity(for: granularity)
            },
            set: { newOpacity in
                manager.setOpacity(newOpacity, for: granularity)
            }
        )
    }

    // MARK: – Preview Layers

    /// Generates sample highlight layers for the preview strip, simulating
    /// a playback position partway through the sample text.
    private var previewLayers: [HighlightLayer] {
        var layers: [HighlightLayer] = []

        // Simulate highlighting "brown" (word), "The quick brown fox" (clause/sentence),
        // and the full first sentence (paragraph-level).

        let granularityRanges: [(TextGranularity, NSRange)] = [
            (.paragraph, NSRange(location: 0, length: 45)),
            (.sentence,  NSRange(location: 0, length: 45)),
            (.clause,    NSRange(location: 0, length: 19)),
            (.word,      NSRange(location: 10, length: 5))
        ]

        for (granularity, range) in granularityRanges {
            guard manager.visibleGranularities.contains(granularity) else { continue }
            layers.append(HighlightLayer(
                granularity: granularity,
                ranges: [range],
                color: manager.effectiveColor(for: granularity),
                opacity: manager.effectiveOpacity(for: granularity)
            ))
        }

        return layers
    }

    // MARK: – Display Order

    /// Granularities displayed in the picker, ordered from coarsest to finest.
    private var displayGranularities: [TextGranularity] {
        [.ingot, .bar, .paragraph, .sentence, .clause, .word]
    }
}

// MARK: - TextGranularity + Display Name

extension TextGranularity {

    /// A human-readable display name for the granularity level.
    var displayName: String {
        switch self {
        case .word:      return "Word"
        case .clause:    return "Clause"
        case .sentence:  return "Sentence"
        case .paragraph: return "Paragraph"
        case .bar:       return "Bar"
        case .ingot:     return "Ingot"
        }
    }
}

// MARK: - Preview

#Preview("Highlight Colour Picker") {
    HighlightColorPicker(manager: HighlightLayerManager())
        .frame(width: 520, height: 500)
}
