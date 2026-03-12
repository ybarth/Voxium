// IngotScheme.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - IngotScheme

/// A named set of processing rules that can be applied to Ingots.
/// Schemes define how text is parsed, tagged, coloured, split, and annotated.
@Model
final class IngotScheme {

    // MARK: Identity & Timestamps

    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date

    // MARK: Configuration

    /// A natural-language description of what this scheme does (shown to the user
    /// and optionally used as a prompt for AI-assisted rule generation).
    var naturalLanguageDescription: String

    /// The compiled rule set, stored as a Codable array.
    @Attribute(.transformable(by: SchemeRuleArrayTransformer.self))
    var compiledRules: [SchemeRule]

    /// Whether this scheme is the default applied to newly created Ingots.
    var isDefault: Bool

    // MARK: Init

    init(
        id: UUID = UUID(),
        name: String = "",
        naturalLanguageDescription: String = "",
        compiledRules: [SchemeRule] = [],
        isDefault: Bool = false
    ) {
        self.id = id
        self.name = name
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.naturalLanguageDescription = naturalLanguageDescription
        self.compiledRules = compiledRules
        self.isDefault = isDefault
    }
}

// MARK: - Value Transformer

/// Transforms `[SchemeRule]` to/from `Data` for SwiftData storage.
final class SchemeRuleArrayTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let rules = value as? [SchemeRule] else { return nil }
        return try? JSONEncoder().encode(rules)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([SchemeRule].self, from: data)
    }

    static let name = NSValueTransformerName("SchemeRuleArrayTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            SchemeRuleArrayTransformer(),
            forName: name
        )
    }
}
