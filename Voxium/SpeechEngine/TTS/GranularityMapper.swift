// GranularityMapper.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import NaturalLanguage

// MARK: - GranularityContext

/// All structural indices containing a given word.
struct GranularityContext: Sendable, Equatable {

    /// The word index this context describes.
    var wordIndex: Int

    /// Index of the containing clause, or `nil` if not determined.
    var clauseIndex: Int?

    /// Index of the containing sentence, or `nil` if not determined.
    var sentenceIndex: Int?

    /// Index of the containing paragraph, or `nil` if not determined.
    var paragraphIndex: Int?

    /// Index of the containing bar, or `nil` if not determined.
    var barIndex: Int?
}

// MARK: - GranularityMap

/// O(1) lookup table mapping word indices to their containing structural units
/// at every granularity level.
///
/// Built from `[ParsedSpan]` and NLTagger analysis. Each word index maps to
/// the index of its containing clause, sentence, paragraph, and bar.
final class GranularityMap: @unchecked Sendable {

    // MARK: – Lookup Tables

    /// Word index -> clause index. -1 or nil means no clause mapping.
    private let clauseTable: [Int?]

    /// Word index -> sentence index.
    private let sentenceTable: [Int?]

    /// Word index -> paragraph index.
    private let paragraphTable: [Int?]

    /// Word index -> bar index.
    private let barTable: [Int?]

    /// Total number of words in the map.
    let wordCount: Int

    /// Total number of clauses.
    let clauseCount: Int

    /// Total number of sentences.
    let sentenceCount: Int

    /// Total number of paragraphs.
    let paragraphCount: Int

    /// Total number of bars.
    let barCount: Int

    // MARK: – Init

    init(
        clauseTable: [Int?],
        sentenceTable: [Int?],
        paragraphTable: [Int?],
        barTable: [Int?],
        clauseCount: Int,
        sentenceCount: Int,
        paragraphCount: Int,
        barCount: Int
    ) {
        precondition(
            clauseTable.count == sentenceTable.count
            && sentenceTable.count == paragraphTable.count
            && paragraphTable.count == barTable.count,
            "All lookup tables must have the same count (one entry per word)"
        )
        self.clauseTable = clauseTable
        self.sentenceTable = sentenceTable
        self.paragraphTable = paragraphTable
        self.barTable = barTable
        self.wordCount = clauseTable.count
        self.clauseCount = clauseCount
        self.sentenceCount = sentenceCount
        self.paragraphCount = paragraphCount
        self.barCount = barCount
    }

    // MARK: – Lookups

    /// Returns the clause index containing the word at `wordIndex`, or `nil`.
    func clauseIndex(forWordIndex wordIndex: Int) -> Int? {
        guard wordIndex >= 0, wordIndex < wordCount else { return nil }
        return clauseTable[wordIndex]
    }

    /// Returns the sentence index containing the word at `wordIndex`, or `nil`.
    func sentenceIndex(forWordIndex wordIndex: Int) -> Int? {
        guard wordIndex >= 0, wordIndex < wordCount else { return nil }
        return sentenceTable[wordIndex]
    }

    /// Returns the paragraph index containing the word at `wordIndex`, or `nil`.
    func paragraphIndex(forWordIndex wordIndex: Int) -> Int? {
        guard wordIndex >= 0, wordIndex < wordCount else { return nil }
        return paragraphTable[wordIndex]
    }

    /// Returns the bar index containing the word at `wordIndex`, or `nil`.
    func barIndex(forWordIndex wordIndex: Int) -> Int? {
        guard wordIndex >= 0, wordIndex < wordCount else { return nil }
        return barTable[wordIndex]
    }

    /// Returns the full `GranularityContext` for the word at `wordIndex`.
    func allContaining(wordIndex: Int) -> GranularityContext {
        GranularityContext(
            wordIndex: wordIndex,
            clauseIndex: clauseIndex(forWordIndex: wordIndex),
            sentenceIndex: sentenceIndex(forWordIndex: wordIndex),
            paragraphIndex: paragraphIndex(forWordIndex: wordIndex),
            barIndex: barIndex(forWordIndex: wordIndex)
        )
    }
}

// MARK: - GranularityMapper

/// Builds a `GranularityMap` from `[ParsedSpan]` and NLTagger analysis.
///
/// The mapper cross-references word-level spans with coarser structural spans
/// (clause, sentence, paragraph, bar) to build O(1) lookup tables.
enum GranularityMapper {

    // MARK: – Public API

    /// Builds a `GranularityMap` from parsed spans and the source text.
    ///
    /// - Parameters:
    ///   - parsedSpans: The array of `ParsedSpan` from the text parser, covering
    ///     words, clauses, sentences, paragraphs, and bars.
    ///   - text: The original source text (used for NLTagger fallback).
    /// - Returns: A fully-populated `GranularityMap`.
    static func build(parsedSpans: [ParsedSpan], text: String) -> GranularityMap {

        // Separate spans by granularity.
        let wordSpans = parsedSpans
            .filter { $0.granularity == .word }
            .sorted { $0.startOffset < $1.startOffset }

        let clauseSpans = parsedSpans
            .filter { $0.granularity == .clause }
            .sorted { $0.startOffset < $1.startOffset }

        let sentenceSpans: [ParsedSpan]
        let parsedSentences = parsedSpans
            .filter { $0.granularity == .sentence }
            .sorted { $0.startOffset < $1.startOffset }

        if parsedSentences.isEmpty {
            // Fallback: use NLTagger to enumerate sentences.
            sentenceSpans = enumerateSentences(in: text)
        } else {
            sentenceSpans = parsedSentences
        }

        let paragraphSpans = parsedSpans
            .filter { $0.granularity == .paragraph }
            .sorted { $0.startOffset < $1.startOffset }

        let barSpans = parsedSpans
            .filter { $0.granularity == .bar }
            .sorted { $0.startOffset < $1.startOffset }

        // Build lookup tables.
        let wordCount = wordSpans.count

        var clauseTable = [Int?](repeating: nil, count: wordCount)
        var sentenceTable = [Int?](repeating: nil, count: wordCount)
        var paragraphTable = [Int?](repeating: nil, count: wordCount)
        var barTable = [Int?](repeating: nil, count: wordCount)

        // For each word, find its containing unit at each level.
        for (wordIdx, word) in wordSpans.enumerated() {
            let wordMid = word.startOffset + word.length / 2

            clauseTable[wordIdx] = findContainingSpanIndex(
                spans: clauseSpans, characterPosition: wordMid
            )
            sentenceTable[wordIdx] = findContainingSpanIndex(
                spans: sentenceSpans, characterPosition: wordMid
            )
            paragraphTable[wordIdx] = findContainingSpanIndex(
                spans: paragraphSpans, characterPosition: wordMid
            )
            barTable[wordIdx] = findContainingSpanIndex(
                spans: barSpans, characterPosition: wordMid
            )
        }

        return GranularityMap(
            clauseTable: clauseTable,
            sentenceTable: sentenceTable,
            paragraphTable: paragraphTable,
            barTable: barTable,
            clauseCount: clauseSpans.count,
            sentenceCount: sentenceSpans.count,
            paragraphCount: paragraphSpans.count,
            barCount: barSpans.count
        )
    }

    // MARK: – Private Helpers

    /// Finds the index of the span containing `characterPosition` using binary search.
    ///
    /// - Parameters:
    ///   - spans: Sorted array of spans at a single granularity level.
    ///   - characterPosition: The character offset to locate.
    /// - Returns: The index of the containing span, or `nil`.
    private static func findContainingSpanIndex(
        spans: [ParsedSpan],
        characterPosition: Int
    ) -> Int? {
        // Binary search: find the last span whose startOffset <= characterPosition.
        var low = 0
        var high = spans.count - 1
        var candidate: Int?

        while low <= high {
            let mid = (low + high) / 2
            if spans[mid].startOffset <= characterPosition {
                candidate = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        // Verify the candidate actually contains the position.
        if let idx = candidate {
            let span = spans[idx]
            if characterPosition >= span.startOffset && characterPosition < span.endOffset {
                return idx
            }
        }

        return nil
    }

    /// Uses `NLTagger` to enumerate sentence boundaries in the text as a fallback
    /// when no sentence-level `ParsedSpan` are available.
    private static func enumerateSentences(in text: String) -> [ParsedSpan] {
        let tagger = NLTagger(tagSchemes: [.tokenType])
        tagger.string = text

        var sentences: [ParsedSpan] = []
        var sentenceIndex = 0

        tagger.enumerateTags(
            in: text.startIndex ..< text.endIndex,
            unit: .sentence,
            scheme: .tokenType,
            options: [.omitWhitespace]
        ) { _, tokenRange in
            let start = text.distance(from: text.startIndex, to: tokenRange.lowerBound)
            let end = text.distance(from: text.startIndex, to: tokenRange.upperBound)
            sentences.append(ParsedSpan(
                granularity: .sentence,
                startOffset: start,
                endOffset: end,
                confidence: 0.9
            ))
            sentenceIndex += 1
            return true
        }

        return sentences
    }
}
