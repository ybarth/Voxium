// ParsedSpan.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - ParsedSpan

/// Represents a contiguous span of text identified during parsing, along with
/// its granularity level and the parser's confidence.
struct ParsedSpan: Codable, Hashable, Sendable {

    /// The granularity of this span (word, sentence, paragraph, etc.).
    var granularity: TextGranularity

    /// Start character offset (inclusive) within the parent text.
    var startOffset: Int

    /// End character offset (exclusive) within the parent text.
    var endOffset: Int

    /// Parser confidence in this span boundary, from 0.0 to 1.0.
    var confidence: Float

    init(
        granularity: TextGranularity,
        startOffset: Int,
        endOffset: Int,
        confidence: Float = 1.0
    ) {
        self.granularity = granularity
        self.startOffset = startOffset
        self.endOffset = endOffset
        self.confidence = confidence
    }

    /// The length of this span in characters.
    var length: Int {
        endOffset - startOffset
    }
}
