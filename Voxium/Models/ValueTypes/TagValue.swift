// TagValue.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - TagValue

/// A simple key-value tag that can be attached to Ingots, Bars, and IngotStrings.
struct TagValue: Codable, Hashable, Sendable {

    /// The tag's key (e.g. "category", "priority", "language").
    var key: String

    /// The tag's value (e.g. "email", "high", "en-US").
    var value: String

    init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

// MARK: - CustomStringConvertible

extension TagValue: CustomStringConvertible {
    var description: String {
        "\(key):\(value)"
    }
}
