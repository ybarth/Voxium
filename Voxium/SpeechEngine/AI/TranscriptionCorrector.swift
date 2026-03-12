// TranscriptionCorrector.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - TranscriptionCorrectorError

/// Errors thrown by `TranscriptionCorrector`.
enum TranscriptionCorrectorError: Error, Sendable, LocalizedError {
    case noProviderAvailable
    case correctionFailed(detail: String)
    case emptyInput

    var errorDescription: String? {
        switch self {
        case .noProviderAvailable:
            "No AI provider is available for transcription correction"
        case .correctionFailed(let detail):
            "Transcription correction failed: \(detail)"
        case .emptyInput:
            "Cannot correct empty text"
        }
    }
}

// MARK: - CorrectionContext

/// Contextual information provided to the AI for more accurate correction.
struct CorrectionContext: Sendable {

    /// Text that appeared before the transcription (for continuity context).
    var precedingText: String

    /// Custom vocabulary terms the user has defined.
    var customTerms: [String]

    /// The subject domain, if known (e.g. "medical", "legal", "technical").
    var domain: String?

    /// The target language / locale.
    var locale: Locale

    init(
        precedingText: String = "",
        customTerms: [String] = [],
        domain: String? = nil,
        locale: Locale = .current
    ) {
        self.precedingText = precedingText
        self.customTerms = customTerms
        self.domain = domain
        self.locale = locale
    }
}

// MARK: - TranscriptionCorrector

/// AI-powered post-processing of raw speech-to-text output.
///
/// Sends raw transcription text to an AI provider along with context
/// (preceding text, custom dictionary terms, domain) and returns a corrected
/// version with improved homophones, punctuation, and formatting.
final class TranscriptionCorrector: Sendable {

    // MARK: – Private State

    /// The AI provider used for correction requests.
    private let provider: any AIProvider

    private let logger = Logger(subsystem: "com.voxium.app", category: "TranscriptionCorrector")

    // MARK: – Init

    /// Creates a corrector backed by the given AI provider.
    ///
    /// - Parameter provider: An `AIProvider` that supports the `.transcriptionCorrection` function.
    init(provider: any AIProvider) {
        self.provider = provider
    }

    // MARK: – Public API

    /// Corrects raw transcription text using AI.
    ///
    /// The AI fixes homophones, punctuation, capitalisation, and formatting
    /// based on the provided context.
    ///
    /// - Parameters:
    ///   - rawText: The raw transcription from the STT engine.
    ///   - context: Contextual information to guide correction.
    /// - Returns: The corrected text.
    func correct(
        rawText: String,
        context: CorrectionContext = CorrectionContext()
    ) async throws -> String {
        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranscriptionCorrectorError.emptyInput
        }

        guard provider.supports(.transcriptionCorrection) else {
            throw TranscriptionCorrectorError.noProviderAvailable
        }

        let systemPrompt = buildSystemPrompt(context: context)
        let userPrompt = buildUserPrompt(rawText: rawText, context: context)

        let request = AIRequest(
            function: .transcriptionCorrection,
            systemPrompt: systemPrompt,
            userPrompt: userPrompt,
            temperature: 0.1,
            maxTokens: max(rawText.count * 2, 500),
            responseFormat: .text
        )

        var correctedText = ""
        for try await chunk in provider.complete(request: request, streaming: false) {
            correctedText += chunk.text
        }

        let trimmed = correctedText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            throw TranscriptionCorrectorError.correctionFailed(
                detail: "AI returned empty correction"
            )
        }

        logger.info("Corrected transcription: \(rawText.count) chars → \(trimmed.count) chars")

        return trimmed
    }

    /// Corrects transcription and returns both the corrected text and a list
    /// of changes made.
    ///
    /// - Parameters:
    ///   - rawText: The raw transcription text.
    ///   - context: Contextual information.
    /// - Returns: A tuple of (correctedText, changes).
    func correctWithChangelog(
        rawText: String,
        context: CorrectionContext = CorrectionContext()
    ) async throws -> (correctedText: String, changes: [CorrectionChange]) {
        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranscriptionCorrectorError.emptyInput
        }

        guard provider.supports(.transcriptionCorrection) else {
            throw TranscriptionCorrectorError.noProviderAvailable
        }

        let systemPrompt = buildChangelogSystemPrompt(context: context)
        let userPrompt = buildUserPrompt(rawText: rawText, context: context)

        let request = AIRequest(
            function: .transcriptionCorrection,
            systemPrompt: systemPrompt,
            userPrompt: userPrompt,
            temperature: 0.1,
            maxTokens: max(rawText.count * 3, 1000),
            responseFormat: .json
        )

        let response: CorrectionResponse = try await provider.completeStructured(
            request: request,
            responseType: CorrectionResponse.self
        )

        return (response.correctedText, response.changes)
    }

    // MARK: – Private: Prompt Building

    private func buildSystemPrompt(context: CorrectionContext) -> String {
        var prompt = """
        You are a transcription correction assistant. Your job is to fix errors in speech-to-text output.

        Rules:
        - Fix homophones (their/there/they're, to/too/two, etc.)
        - Add proper punctuation and capitalisation
        - Fix formatting (numbers, dates, abbreviations)
        - Preserve the speaker's intended meaning exactly
        - Do not add, remove, or rephrase content
        - Return ONLY the corrected text with no explanations
        """

        if let domain = context.domain {
            prompt += "\n- The text is from the \(domain) domain. Use domain-appropriate terminology."
        }

        if !context.customTerms.isEmpty {
            let terms = context.customTerms.prefix(100).joined(separator: ", ")
            prompt += "\n- Prefer these custom terms when applicable: \(terms)"
        }

        prompt += "\n- Locale: \(context.locale.identifier)"

        return prompt
    }

    private func buildChangelogSystemPrompt(context: CorrectionContext) -> String {
        var prompt = buildSystemPrompt(context: context)
        prompt += """

        Return a JSON object with this structure:
        {
          "correctedText": "the full corrected text",
          "changes": [
            {
              "original": "original word or phrase",
              "corrected": "corrected word or phrase",
              "reason": "brief reason for the change"
            }
          ]
        }
        """
        return prompt
    }

    private func buildUserPrompt(rawText: String, context: CorrectionContext) -> String {
        var prompt = ""

        if !context.precedingText.isEmpty {
            let preview = String(context.precedingText.suffix(200))
            prompt += "Context (preceding text): \(preview)\n\n"
        }

        prompt += "Transcription to correct:\n\(rawText)"

        return prompt
    }
}

// MARK: - Supporting Types

/// A single change made during correction.
struct CorrectionChange: Codable, Sendable {

    /// The original text that was changed.
    let original: String

    /// The corrected replacement text.
    let corrected: String

    /// A brief explanation of why the change was made.
    let reason: String
}

/// The structured response from a correction-with-changelog request.
struct CorrectionResponse: Codable, Sendable {

    /// The full corrected text.
    let correctedText: String

    /// Individual changes made.
    let changes: [CorrectionChange]
}
