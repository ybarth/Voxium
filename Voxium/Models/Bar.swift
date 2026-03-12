// Bar.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - Bar

/// A sub-segment of an Ingot's text. Bars divide an Ingot into discrete,
/// independently styled and tagged chunks for granular TTS control.
@Model
final class Bar {

    // MARK: Identity

    @Attribute(.unique) var id: UUID

    // MARK: Text Range

    /// Start character offset (inclusive) within the parent Ingot's `rawText`.
    var startOffset: Int

    /// End character offset (exclusive) within the parent Ingot's `rawText`.
    var endOffset: Int

    // MARK: Relationships

    /// The Ingot this Bar belongs to.
    @Relationship(inverse: \Ingot.bars)
    var ingot: Ingot?

    // MARK: Appearance Overrides

    /// Optional colour override serialised as `Data`. Falls back to the Ingot colour.
    var overrideColorData: Data?

    /// Optional texture override. Falls back to the Ingot texture.
    @Attribute(.transformable(by: TextureSourceTransformer.self))
    var overrideTexture: TextureSource?

    // MARK: Tags

    /// Tags attached directly to this Bar.
    @Attribute(.transformable(by: TagValueArrayTransformer.self))
    var tags: [TagValue]

    /// When `true`, this Bar also inherits tags from its parent Ingot.
    var inheritsTags: Bool

    // MARK: Parsing

    /// Parsed spans specific to this Bar's text range.
    @Attribute(.transformable(by: ParsedSpanArrayTransformer.self))
    var parsedSpans: [ParsedSpan]

    // MARK: Ordering

    /// Display ordering among sibling Bars within the same Ingot.
    var sortOrder: Int

    // MARK: Init

    init(
        id: UUID = UUID(),
        startOffset: Int = 0,
        endOffset: Int = 0,
        overrideColorData: Data? = nil,
        overrideTexture: TextureSource? = nil,
        tags: [TagValue] = [],
        inheritsTags: Bool = true,
        parsedSpans: [ParsedSpan] = [],
        sortOrder: Int = 0
    ) {
        self.id = id
        self.startOffset = startOffset
        self.endOffset = endOffset
        self.overrideColorData = overrideColorData
        self.overrideTexture = overrideTexture
        self.tags = tags
        self.inheritsTags = inheritsTags
        self.parsedSpans = parsedSpans
        self.sortOrder = sortOrder
    }

    // MARK: Computed Properties

    /// The text substring from the parent Ingot corresponding to this Bar's range.
    var text: String {
        guard let ingot,
              startOffset >= 0,
              endOffset <= ingot.rawText.count,
              startOffset < endOffset else {
            return ""
        }
        let start = ingot.rawText.index(ingot.rawText.startIndex, offsetBy: startOffset)
        let end = ingot.rawText.index(ingot.rawText.startIndex, offsetBy: endOffset)
        return String(ingot.rawText[start..<end])
    }

    /// The effective colour for this Bar, falling back to the Ingot's colour.
    var resolvedColor: CodableColor? {
        if let data = overrideColorData, let color = CodableColor.fromData(data) {
            return color
        }
        return ingot?.color
    }

    /// The effective set of tags, optionally including inherited Ingot tags.
    var resolvedTags: [TagValue] {
        if inheritsTags, let ingotTags = ingot?.tags {
            // Bar-level tags take precedence; append Ingot tags that don't collide on key.
            let barKeys = Set(tags.map(\.key))
            let inherited = ingotTags.filter { !barKeys.contains($0.key) }
            return tags + inherited
        }
        return tags
    }
}
