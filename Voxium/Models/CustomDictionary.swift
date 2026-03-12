// CustomDictionary.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - CustomDictionary

/// A named collection of custom vocabulary terms that improves speech-to-text
/// accuracy for domain-specific language.
@Model
final class CustomDictionary {

    // MARK: Identity

    @Attribute(.unique) var id: UUID
    var name: String

    // MARK: Terms

    /// The list of custom vocabulary terms.
    @Attribute(.transformable(by: StringArrayTransformer.self))
    var terms: [String]

    /// Whether this dictionary is currently active and applied to STT recognition.
    var isActive: Bool

    // MARK: Init

    init(
        id: UUID = UUID(),
        name: String = "",
        terms: [String] = [],
        isActive: Bool = true
    ) {
        self.id = id
        self.name = name
        self.terms = terms
        self.isActive = isActive
    }
}

// MARK: - Value Transformer

/// Transforms `[String]` to/from `Data` for SwiftData storage.
final class StringArrayTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let strings = value as? [String] else { return nil }
        return try? JSONEncoder().encode(strings)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([String].self, from: data)
    }

    static let name = NSValueTransformerName("StringArrayTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            StringArrayTransformer(),
            forName: name
        )
    }
}
