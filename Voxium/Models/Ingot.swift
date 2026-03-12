// Ingot.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - Ingot

/// The core data unit in Voxium. An Ingot holds a piece of captured text,
/// its visual and organisational metadata, and relationships to Bars,
/// annotations, snapshots, and audio recordings.
@Model
final class Ingot {

    // MARK: Identity & Timestamps

    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var modifiedAt: Date

    // MARK: Content

    /// The full raw text content of this Ingot.
    var rawText: String

    /// How this Ingot was ingested (stored as a raw String for SwiftData compatibility).
    var channelRawValue: String

    /// Parsed text spans serialised as JSON (Codable transformable).
    @Attribute(.transformable(by: ParsedSpanArrayTransformer.self))
    var parsedSpans: [ParsedSpan]

    // MARK: Appearance

    /// Serialised `CodableColor` data. Use the `color` computed property instead.
    var colorData: Data?

    /// An optional visual texture for this Ingot.
    @Attribute(.transformable(by: TextureSourceTransformer.self))
    var texture: TextureSource?

    // MARK: Organisation

    /// Tags attached directly to this Ingot.
    @Attribute(.transformable(by: TagValueArrayTransformer.self))
    var tags: [TagValue]

    /// Display ordering among siblings.
    var sortOrder: Int

    /// Arbitrary key-value metadata for extensibility.
    @Attribute(.transformable(by: StringDictionaryTransformer.self))
    var metadata: [String: String]

    // MARK: Relationships

    /// Optional parent Ingot for hierarchical organisation.
    @Relationship var parent: Ingot?

    /// Child Ingots. Deleting this Ingot cascades to children.
    @Relationship(deleteRule: .cascade, inverse: \Ingot.parent)
    var children: [Ingot]

    /// The Bars (sub-segments) belonging to this Ingot.
    @Relationship(deleteRule: .cascade)
    var bars: [Bar]

    /// The scheme applied to this Ingot for processing rules.
    @Relationship var appliedScheme: IngotScheme?

    /// An optional linked audio recording (dictation source).
    @Relationship(deleteRule: .cascade)
    var audioRecording: AudioRecording?

    /// Historical snapshots of this Ingot's content.
    @Relationship(deleteRule: .cascade)
    var snapshots: [IngotSnapshot]

    /// Annotations attached to this Ingot.
    @Relationship(deleteRule: .cascade)
    var annotations: [Annotation]

    // MARK: Init

    init(
        id: UUID = UUID(),
        rawText: String = "",
        channel: IngestionChannel = .clipboard,
        parsedSpans: [ParsedSpan] = [],
        colorData: Data? = nil,
        texture: TextureSource? = nil,
        tags: [TagValue] = [],
        sortOrder: Int = 0,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.rawText = rawText
        self.channelRawValue = channel.rawValue
        self.parsedSpans = parsedSpans
        self.colorData = colorData
        self.texture = texture
        self.tags = tags
        self.sortOrder = sortOrder
        self.metadata = metadata
        self.children = []
        self.bars = []
        self.snapshots = []
        self.annotations = []
    }

    // MARK: Computed Properties

    /// The ingestion channel as a typed enum.
    var channel: IngestionChannel {
        get { IngestionChannel(rawValue: channelRawValue) ?? .clipboard }
        set { channelRawValue = newValue.rawValue }
    }

    /// The colour decoded from `colorData`.
    var color: CodableColor? {
        get { CodableColor.fromData(colorData) }
        set { colorData = newValue?.toData() }
    }

    /// The number of Bars in this Ingot.
    var barCount: Int {
        bars.count
    }

    /// A short preview of the raw text, truncated to 120 characters.
    var textPreview: String {
        if rawText.count <= 120 {
            return rawText
        }
        return String(rawText.prefix(117)) + "..."
    }
}

// MARK: - Value Transformers

/// Transforms `[ParsedSpan]` to/from `Data` for SwiftData storage.
final class ParsedSpanArrayTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let spans = value as? [ParsedSpan] else { return nil }
        return try? JSONEncoder().encode(spans)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([ParsedSpan].self, from: data)
    }

    static let name = NSValueTransformerName("ParsedSpanArrayTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            ParsedSpanArrayTransformer(),
            forName: name
        )
    }
}

/// Transforms `TextureSource?` to/from `Data` for SwiftData storage.
final class TextureSourceTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let source = value as? TextureSource else { return nil }
        return try? JSONEncoder().encode(source)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode(TextureSource.self, from: data)
    }

    static let name = NSValueTransformerName("TextureSourceTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            TextureSourceTransformer(),
            forName: name
        )
    }
}

/// Transforms `[TagValue]` to/from `Data` for SwiftData storage.
final class TagValueArrayTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let tags = value as? [TagValue] else { return nil }
        return try? JSONEncoder().encode(tags)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([TagValue].self, from: data)
    }

    static let name = NSValueTransformerName("TagValueArrayTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            TagValueArrayTransformer(),
            forName: name
        )
    }
}

/// Transforms `[String: String]` to/from `Data` for SwiftData storage.
final class StringDictionaryTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let dict = value as? [String: String] else { return nil }
        return try? JSONEncoder().encode(dict)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }

    static let name = NSValueTransformerName("StringDictionaryTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            StringDictionaryTransformer(),
            forName: name
        )
    }
}
