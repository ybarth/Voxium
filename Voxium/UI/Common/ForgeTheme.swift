// ForgeTheme.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - Forge Colour Palette

/// The "Forge" design language – colours inspired by molten metal, anvils, and embers.
enum ForgeTheme {

    // MARK: – Core Colours

    /// Deep black background.  #141416
    static let forgeBlack  = Color(red: 0x14 / 255.0, green: 0x14 / 255.0, blue: 0x16 / 255.0)

    /// Mid-tone panel surface.  #2E2E38
    static let anvilGray   = Color(red: 0x2E / 255.0, green: 0x2E / 255.0, blue: 0x38 / 255.0)

    /// Primary accent – hot orange.  #FF7300
    static let moltenOrange = Color(red: 0xFF / 255.0, green: 0x73 / 255.0, blue: 0x00 / 255.0)

    /// Warning / destructive.  #D93319
    static let emberRed    = Color(red: 0xD9 / 255.0, green: 0x33 / 255.0, blue: 0x19 / 255.0)

    /// Highlight / selection.  #FFD94D
    static let sparkGold   = Color(red: 0xFF / 255.0, green: 0xD9 / 255.0, blue: 0x4D / 255.0)

    /// Primary text / foreground.  #E5E5EB
    static let steamWhite  = Color(red: 0xE5 / 255.0, green: 0xE5 / 255.0, blue: 0xEB / 255.0)

    /// Secondary / disabled text.  #8C8C99
    static let cooledSteel = Color(red: 0x8C / 255.0, green: 0x8C / 255.0, blue: 0x99 / 255.0)

    // MARK: – Gradients

    /// Ember -> Orange -> Gold sweep, used for progress bars and prominent CTAs.
    static let moltenGradient = LinearGradient(
        colors: [emberRed, moltenOrange, sparkGold],
        startPoint: .leading,
        endPoint: .trailing
    )

    // MARK: – Fonts

    /// Title / heading font.
    static func titleFont(size: CGFloat = 16) -> Font {
        .system(size: size, weight: .bold, design: .rounded)
    }

    /// Body text font.
    static func bodyFont(size: CGFloat = 13) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }

    /// Monospaced font for technical readouts (timecodes, build numbers).
    static func monoFont(size: CGFloat = 11) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }

    /// Caption / small metadata font.
    static func captionFont(size: CGFloat = 10) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }
}

// MARK: - ForgeButtonStyle

/// A forge-themed button style with a subtle glow on hover.
struct ForgeButtonStyle: ButtonStyle {

    var isPrimary: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ForgeTheme.bodyFont(size: 13))
            .foregroundStyle(isPrimary ? ForgeTheme.steamWhite : ForgeTheme.cooledSteel)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isPrimary ? ForgeTheme.moltenOrange : ForgeTheme.anvilGray)
            )
            .opacity(configuration.isPressed ? 0.75 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - ForgeCardModifier

/// Applies the standard Forge card appearance to any view.
struct ForgeCardModifier: ViewModifier {

    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(ForgeTheme.anvilGray)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(ForgeTheme.cooledSteel.opacity(0.25), lineWidth: 1)
            )
    }
}

// MARK: - View Extensions

extension View {

    /// Wraps the view in a Forge-styled card.
    func forgeCard(cornerRadius: CGFloat = 12) -> some View {
        modifier(ForgeCardModifier(cornerRadius: cornerRadius))
    }
}

extension ButtonStyle where Self == ForgeButtonStyle {
    /// Convenience accessor: `.forgeButton()`
    static func forgeButton(isPrimary: Bool = true) -> ForgeButtonStyle {
        ForgeButtonStyle(isPrimary: isPrimary)
    }
}
