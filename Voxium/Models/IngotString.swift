// IngotString.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - IngotString

/// An ordered playlist of Ingot references, used to compose longer narrations
/// from multiple Ingots (or bar sub-ranges within them).
@Model
final class IngotString {

    // MARK: Identity & Timestamps

    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date

    // MARK: Entries

    /// The ordered list of entries referencing Ingots and optional bar ranges.
    @Attribute(.transformable(by: IngotStringEntryArrayTransformer.self))
    var entries: [IngotStringEntry]

    // MARK: Metadata

    /// An optional user-facing description of this string.
    var descriptionText: String?

    /// Tags for organisational purposes.
    @Attribute(.transformable(by: TagValueArrayTransformer.self))
    var tags: [TagValue]

    // MARK: Init

    init(
        id: UUID = UUID(),
        name: String = "",
        entries: [IngotStringEntry] = [],
        descriptionText: String? = nil,
        tags: [TagValue] = []
    ) {
        self.id = id
        self.name = name
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.entries = entries
        self.descriptionText = descriptionText
        self.tags = tags
    }

    // MARK: Computed Properties

    /// The number of entries in this string.
    var entryCount: Int {
        entries.count
    }

    /// A rough estimate of the total duration in seconds, assuming ~150 words per minute
    /// and an average word length of 5 characters. This is a placeholder heuristic.
    var totalEstimatedDuration: TimeInterval {
        // Sum pauses plus a rough text-length estimate would require Ingot access.
        // For now, sum the explicit pauses; actual duration computed at playback time.
        entries.reduce(0.0) { $0 + $1.pauseBefore }
    }
}

// MARK: - Value Transformer

/// Transforms `[IngotStringEntry]` to/from `Data` for SwiftData storage.
final class IngotStringEntryArrayTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let entries = value as? [IngotStringEntry] else { return nil }
        return try? JSONEncoder().encode(entries)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([IngotStringEntry].self, from: data)
    }

    static let name = NSValueTransformerName("IngotStringEntryArrayTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            IngotStringEntryArrayTransformer(),
            forName: name
        )
    }
}
