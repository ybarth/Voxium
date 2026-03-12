// IngotStringEntry.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - IngotStringEntry

/// A single entry in an `IngotString` playlist, referencing an Ingot by ID
/// with optional bar-range narrowing and playback overrides.
struct IngotStringEntry: Codable, Hashable, Sendable {

    /// The persistent identifier of the referenced Ingot.
    var ingotID: UUID

    /// Optional start of the bar range (inclusive). `nil` means from the first bar.
    var barRangeStart: Int?

    /// Optional end of the bar range (inclusive). `nil` means through the last bar.
    var barRangeEnd: Int?

    /// An optional voice profile override for this entry.
    var overrideVoiceProfileID: UUID?

    /// Seconds of silence to insert before this entry begins playing.
    var pauseBefore: TimeInterval

    /// Whether spoken annotations should be included during playback.
    var includeAnnotations: Bool

    /// Position of this entry within the string's ordering.
    var sortOrder: Int

    init(
        ingotID: UUID,
        barRangeStart: Int? = nil,
        barRangeEnd: Int? = nil,
        overrideVoiceProfileID: UUID? = nil,
        pauseBefore: TimeInterval = 0.0,
        includeAnnotations: Bool = false,
        sortOrder: Int = 0
    ) {
        self.ingotID = ingotID
        self.barRangeStart = barRangeStart
        self.barRangeEnd = barRangeEnd
        self.overrideVoiceProfileID = overrideVoiceProfileID
        self.pauseBefore = pauseBefore
        self.includeAnnotations = includeAnnotations
        self.sortOrder = sortOrder
    }
}
