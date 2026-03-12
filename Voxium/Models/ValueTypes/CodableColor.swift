// CodableColor.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import SwiftUI

// MARK: - CodableColor

/// A lightweight, Codable representation of a colour with RGBA Float components.
/// Bridges between `NSColor` (AppKit) and `Color` (SwiftUI).
struct CodableColor: Codable, Hashable, Sendable {

    // MARK: Components

    var r: Float
    var g: Float
    var b: Float
    var a: Float

    // MARK: Init

    init(r: Float, g: Float, b: Float, a: Float = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// Create from an `NSColor`. Converts to the `sRGB` colour space first.
    init(nsColor: NSColor) {
        let converted = nsColor.usingColorSpace(.sRGB) ?? nsColor
        self.r = Float(converted.redComponent)
        self.g = Float(converted.greenComponent)
        self.b = Float(converted.blueComponent)
        self.a = Float(converted.alphaComponent)
    }

    // MARK: Conversions

    /// Convert to an `NSColor`.
    var nsColor: NSColor {
        NSColor(
            srgbRed: CGFloat(r),
            green: CGFloat(g),
            blue: CGFloat(b),
            alpha: CGFloat(a)
        )
    }

    /// Convert to a SwiftUI `Color`.
    var color: Color {
        Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b), opacity: Double(a))
    }

    // MARK: Serialisation Helpers

    /// Encode this colour to `Data` suitable for storage in a SwiftData model.
    func toData() -> Data? {
        try? JSONEncoder().encode(self)
    }

    /// Decode a `CodableColor` from `Data`.
    static func fromData(_ data: Data?) -> CodableColor? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(CodableColor.self, from: data)
    }

    // MARK: Presets

    static let white = CodableColor(r: 1, g: 1, b: 1, a: 1)
    static let black = CodableColor(r: 0, g: 0, b: 0, a: 1)
    static let clear = CodableColor(r: 0, g: 0, b: 0, a: 0)
}
