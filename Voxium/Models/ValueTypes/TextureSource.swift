// TextureSource.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - TextureSource

/// Describes the source of a visual texture applied to an Ingot or Bar.
enum TextureSource: Codable, Hashable, Sendable {

    /// A named asset from the asset catalogue.
    case assetName(String)

    /// Raw image data stored inline.
    case imageData(Data)

    /// An AI-generated texture described by a natural-language prompt.
    case aiPrompt(String)

    /// A two-stop linear gradient between two colours.
    case gradient(CodableColor, CodableColor)
}
