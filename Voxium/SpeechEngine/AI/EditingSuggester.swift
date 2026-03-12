// EditingSuggester.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - EditSuggestionType

/// The category of an editing suggestion.
enum EditSuggestionType: String, Codable, Sendable, CaseIterable {

    /// Grammar or syntax correction.
    case grammar

    /// Clarity improvement (awkward phrasing, ambiguity).
    case clarity

    /// Conciseness improvement (removing redundancy, verbosity).
    case conciseness

    /// Style improvement (tone, formality, consistency).
    case style

    /// A human-readable label.
    var displayName: String {
        switch self {
        case .grammar:      return "Grammar"
        case .clarity:       return "Clarity"
        case .conciseness:  return "Conciseness"
        case .style:         return "Style"
        }
    }

    /// SF Symbol name for this type.
    var iconName: String {
        switch self {
        case .grammar:      return "textformat.abc"
        case .clarity:       return "eye"
        case .conciseness:  return "scissors"
        case .style:         return "paintbrush"
        }
    }
}

// MARK: - EditSuggestion

/// A single AI-generated editing suggestion for a range of text.
struct EditSuggestion: Codable, Sendable, Identifiable {

    /// Unique identifier for this suggestion.
    let id: UUID

    /// Character range in the source text (start offset).
    let rangeStart: Int

    /// Character range in the source text (end offset, exclusive).
    let rangeEnd: Int

    /// The original text being suggested for change.
    let originalText: String

    /// The suggested replacement text.
    let suggestedText: String

    /// Why this change is suggested.
    let reason: String

    /// The category of this suggestion.
    let type: EditSuggestionType

    /// The integer range as a Swift `Range<Int>`.
    var range: Range<Int> {
        rangeStart ..< rangeEnd
    }

    init(
        id: UUID = UUID(),
        rangeStart: Int,
        rangeEnd: Int,
        originalText: String,
        suggestedText: String,
        reason: String,
        type: EditSuggestionType
    ) {
        self.id = id
        self.rangeStart = rangeStart
        self.rangeEnd = rangeEnd
        self.originalText = originalText
        self.suggestedText = suggestedText
        self.reason = reason
        self.type = type
    }
}

// MARK: - EditingSuggesterError

/// Errors thrown by `EditingSuggester`.
enum EditingSuggesterError: Error, Sendable, LocalizedError {
    case noProviderAvailable
    case suggestionFailed(detail: String)
    case emptyInput

    var errorDescription: String? {
        switch self {
        case .noProviderAvailable:
            "No AI provider is available for editing suggestions"
        case .suggestionFailed(let detail):
            "Editing suggestion failed: \(detail)"
        case .emptyInput:
            "Cannot suggest edits for empty text"
        }
    }
}

// MARK: - EditingSuggester

/// AI-powered editing suggestions for transcribed or ingested text.
///
/// Sends text and an optional instruction to an AI provider, which analyses
/// the content and returns targeted suggestions for grammar, clarity,
/// conciseness, and style improvements. Users can accept or reject individual
/// suggestions.
final class EditingSuggester: Sendable {

    // MARK: – Private State

    private let provider: any AIProvider
    private let logger = Logger(subsystem: "com.voxium.app", category: "EditingSuggester")

    // MARK: – Init

    /// Creates a suggester backed by the given AI provider.
    ///
    /// - Parameter provider: An `AIProvider` that supports `.editingSuggestions`.
    init(provider: any AIProvider) {
        self.provider = provider
    }

    // MARK: – Public API

    /// Generates editing suggestions for the given text.
    ///
    /// - Parameters:
    ///   - text: The text to analyse for improvements.
    ///   - instruction: Optional user instruction guiding the type of suggestions
    ///     (e.g. "make it more formal", "simplify for a younger audience").
    ///   - types: The categories of suggestions to include. Defaults to all types.
    /// - Returns: An array of `EditSuggestion` values.
    func suggest(
        text: String,
        instruction: String? = nil,
        types: Set<EditSuggestionType> = Set(EditSuggestionType.allCases)
    ) async throws -> [EditSuggestion] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EditingSuggesterError.emptyInput
        }

        guard provider.supports(.editingSuggestions) else {
            throw EditingSuggesterError.noProviderAvailable
        }

        let systemPrompt = buildSystemPrompt(types: types)
        let userPrompt = buildUserPrompt(text: text, instruction: instruction)

        let request = AIRequest(
            function: .editingSuggestions,
            systemPrompt: systemPrompt,
            userPrompt: userPrompt,
            temperature: 0.3,
            maxTokens: max(text.count * 2, 2000),
            responseFormat: .json
        )

        let response: SuggestionResponse = try await provider.completeStructured(
            request: request,
            responseType: SuggestionResponse.self
        )

        // Map raw suggestions to EditSuggestion, resolving character ranges.
        let suggestions = response.suggestions.compactMap { raw -> EditSuggestion? in
            guard let type = EditSuggestionType(rawValue: raw.type) else { return nil }

            // Locate the original text in the source to get accurate ranges.
            let searchRange = text.startIndex ..< text.endIndex
            guard let range = text.range(of: raw.originalText, range: searchRange) else {
                return nil
            }

            let startOffset = text.distance(from: text.startIndex, to: range.lowerBound)
            let endOffset = text.distance(from: text.startIndex, to: range.upperBound)

            return EditSuggestion(
                rangeStart: startOffset,
                rangeEnd: endOffset,
                originalText: raw.originalText,
                suggestedText: raw.suggestedText,
                reason: raw.reason,
                type: type
            )
        }

        logger.info("Generated \(suggestions.count) editing suggestions for \(text.count)-char text")

        return suggestions
    }

    /// Applies accepted suggestions to the source text.
    ///
    /// Suggestions are applied in reverse order of their position to avoid
    /// offset invalidation.
    ///
    /// - Parameters:
    ///   - text: The original text.
    ///   - acceptedSuggestions: The suggestions the user accepted.
    /// - Returns: The text with accepted suggestions applied.
    static func apply(
        suggestions acceptedSuggestions: [EditSuggestion],
        to text: String
    ) -> String {
        // Sort by range start descending so we can apply from end to start.
        let sorted = acceptedSuggestions.sorted { $0.rangeStart > $1.rangeStart }

        var result = text
        for suggestion in sorted {
            let startIndex = result.index(result.startIndex, offsetBy: suggestion.rangeStart, limitedBy: result.endIndex)
            let endIndex = result.index(result.startIndex, offsetBy: suggestion.rangeEnd, limitedBy: result.endIndex)

            guard let start = startIndex, let end = endIndex, start <= end else {
                continue
            }

            result.replaceSubrange(start ..< end, with: suggestion.suggestedText)
        }

        return result
    }

    // MARK: – Private: Prompt Building

    private func buildSystemPrompt(types: Set<EditSuggestionType>) -> String {
        let typeList = types.map(\.rawValue).sorted().joined(separator: ", ")

        return """
        You are an expert text editor. Analyse the provided text and suggest improvements.

        Rules:
        - Only suggest changes in these categories: \(typeList)
        - Each suggestion must reference the exact original text
        - Provide a clear, brief reason for each suggestion
        - Do not suggest changes that alter the meaning
        - Focus on the most impactful improvements

        Return a JSON object:
        {
          "suggestions": [
            {
              "originalText": "exact text from the source",
              "suggestedText": "improved replacement",
              "reason": "brief explanation",
              "type": "grammar|clarity|conciseness|style"
            }
          ]
        }
        """
    }

    private func buildUserPrompt(text: String, instruction: String?) -> String {
        var prompt = "Text to analyse:\n\(text)"

        if let instruction, !instruction.isEmpty {
            prompt += "\n\nUser instruction: \(instruction)"
        }

        return prompt
    }
}

// MARK: - Internal Response Types

/// A raw suggestion from the AI response (before range resolution).
private struct RawSuggestion: Codable, Sendable {
    let originalText: String
    let suggestedText: String
    let reason: String
    let type: String
}

/// The structured AI response containing suggestions.
private struct SuggestionResponse: Codable, Sendable {
    let suggestions: [RawSuggestion]
}
