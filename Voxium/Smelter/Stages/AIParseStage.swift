// AIParseStage.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import NaturalLanguage
import os.log

// MARK: - AIParseStage

/// Stage 2: AI-driven text parsing and bar draft generation.
///
/// Sends the cleaned text to the AI provider to identify spans at multiple
/// granularity levels (word, clause, sentence, paragraph) and to produce
/// initial bar draft suggestions. Falls back to NLTagger-based parsing if
/// the AI call fails.
struct AIParseStage: SmelterStage {

    let stageName = "AIParseStage"

    /// The AI routing service used for structured completions.
    private let aiRouter: any AIRouting
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "AIParseStage")

    init(aiRouter: any AIRouting) {
        self.aiRouter = aiRouter
    }

    func process(_ context: SmelterContext) async throws -> SmelterContext {
        var ctx = context

        do {
            ctx = try await aiParse(ctx)
            logger.info("AI parse succeeded: \(ctx.parsedSpans.count) spans, \(ctx.bars.count) bar drafts.")
        } catch {
            logger.warning("AI parse failed (\(error.localizedDescription)). Falling back to NLTagger.")
            ctx.addError(
                stage: stageName,
                description: "AI parsing failed: \(error.localizedDescription). Using NLTagger fallback."
            )
            ctx = nlTaggerFallback(ctx)
            logger.info("NLTagger fallback produced \(ctx.parsedSpans.count) spans, \(ctx.bars.count) bar drafts.")
        }

        return ctx
    }

    // MARK: – AI Parsing

    /// Sends the text to the AI provider and parses the structured response.
    private func aiParse(_ context: SmelterContext) async throws -> SmelterContext {
        var ctx = context

        let hintsDescription = buildHintsDescription(ctx.structuralHints)

        let systemPrompt = """
            You are a text analysis engine for Voxium, a TTS-oriented note \
            application. Analyse the provided text and return a JSON object with \
            two arrays: "spans" and "bars".

            Each span has:
            - "granularity": one of "word", "clause", "sentence", "paragraph"
            - "startOffset": integer, inclusive start character offset
            - "endOffset": integer, exclusive end character offset
            - "confidence": float 0.0-1.0

            Each bar draft has:
            - "startOffset": integer, inclusive
            - "endOffset": integer, exclusive
            - "sortOrder": integer (0-based)

            Bars represent logical segments for TTS playback. Prefer sentence or \
            paragraph boundaries. Include spans at ALL granularity levels.
            \(hintsDescription)
            Return ONLY valid JSON.
            """

        let request = AIRequest(
            function: .textParsing,
            systemPrompt: systemPrompt,
            userPrompt: ctx.rawText,
            temperature: 0.1,
            maxTokens: 4096,
            responseFormat: .json
        )

        let response = try await aiRouter.completeStructured(
            request: request,
            responseType: AIParseResponse.self
        )

        ctx.parsedSpans = response.spans.compactMap { dto in
            guard let granularity = TextGranularity(rawValue: dto.granularity),
                  dto.startOffset >= 0,
                  dto.endOffset > dto.startOffset,
                  dto.endOffset <= ctx.rawText.count else {
                return nil
            }
            return ParsedSpan(
                granularity: granularity,
                startOffset: dto.startOffset,
                endOffset: dto.endOffset,
                confidence: dto.confidence
            )
        }

        ctx.bars = response.bars.compactMap { dto in
            guard dto.startOffset >= 0,
                  dto.endOffset > dto.startOffset,
                  dto.endOffset <= ctx.rawText.count else {
                return nil
            }
            return BarDraft(
                startOffset: dto.startOffset,
                endOffset: dto.endOffset,
                sortOrder: dto.sortOrder
            )
        }

        // Ensure bars are sorted.
        ctx.bars.sort { $0.sortOrder < $1.sortOrder }

        return ctx
    }

    /// Build a description of structural hints for the AI prompt.
    private func buildHintsDescription(_ hints: [StructuralHint]) -> String {
        guard !hints.isEmpty else { return "" }

        var desc = "\nThe text was imported from a document with the following structure:\n"
        for hint in hints.prefix(20) {
            let typeLabel = hintTypeLabel(hint.type)
            desc += "- \(typeLabel) at offsets [\(hint.range.lowerBound)-\(hint.range.upperBound)]\n"
        }
        if hints.count > 20 { desc += "- ... and \(hints.count - 20) more\n" }
        desc += "Use these hints to improve span boundary accuracy.\n"
        return desc
    }

    private func hintTypeLabel(_ type: StructuralHintType) -> String {
        switch type {
        case .heading(let level): return "heading (level \(level))"
        case .pageBreak: return "page break"
        case .listItem(let ordered): return ordered ? "ordered list item" : "list item"
        case .codeBlock: return "code block"
        case .blockquote: return "blockquote"
        case .paragraph: return "paragraph"
        case .tableRow: return "table row"
        }
    }

    // MARK: – NLTagger Fallback

    /// Uses Apple's NaturalLanguage framework to produce spans and bars when
    /// AI parsing is unavailable.
    private func nlTaggerFallback(_ context: SmelterContext) -> SmelterContext {
        var ctx = context
        let text = ctx.rawText
        var spans: [ParsedSpan] = []
        var bars: [BarDraft] = []

        // --- Word-level spans ---
        let wordTagger = NLTagger(tagSchemes: [.tokenType])
        wordTagger.string = text
        wordTagger.enumerateTags(
            in: text.startIndex..<text.endIndex,
            unit: .word,
            scheme: .tokenType
        ) { _, range in
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            let end = text.distance(from: text.startIndex, to: range.upperBound)
            spans.append(ParsedSpan(
                granularity: .word,
                startOffset: start,
                endOffset: end,
                confidence: 0.8
            ))
            return true
        }

        // --- Sentence-level spans ---
        let sentenceTagger = NLTagger(tagSchemes: [.tokenType])
        sentenceTagger.string = text
        sentenceTagger.enumerateTags(
            in: text.startIndex..<text.endIndex,
            unit: .sentence,
            scheme: .tokenType
        ) { _, range in
            let start = text.distance(from: text.startIndex, to: range.lowerBound)
            let end = text.distance(from: text.startIndex, to: range.upperBound)
            spans.append(ParsedSpan(
                granularity: .sentence,
                startOffset: start,
                endOffset: end,
                confidence: 0.8
            ))
            return true
        }

        // --- Paragraph-level spans (split on double newlines) ---
        let paragraphPattern = text.components(separatedBy: "\n\n")
        var offset = 0
        for paragraph in paragraphPattern {
            guard !paragraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                offset += paragraph.count + 2 // +2 for "\n\n"
                continue
            }
            let start = offset
            let end = offset + paragraph.count
            spans.append(ParsedSpan(
                granularity: .paragraph,
                startOffset: start,
                endOffset: min(end, text.count),
                confidence: 0.7
            ))

            // Each paragraph becomes a bar draft.
            bars.append(BarDraft(
                startOffset: start,
                endOffset: min(end, text.count),
                sortOrder: bars.count
            ))

            offset = end + 2 // +2 for the "\n\n" separator
        }

        // If no paragraph breaks were found, make the entire text one bar.
        if bars.isEmpty {
            bars.append(BarDraft(
                startOffset: 0,
                endOffset: text.count,
                sortOrder: 0
            ))
        }

        ctx.parsedSpans = spans
        ctx.bars = bars
        return ctx
    }
}

// MARK: - AI Response DTOs

/// The JSON shape returned by the AI provider for text parsing.
private struct AIParseResponse: Codable, Sendable {
    var spans: [SpanDTO]
    var bars: [BarDTO]
}

private struct SpanDTO: Codable, Sendable {
    var granularity: String
    var startOffset: Int
    var endOffset: Int
    var confidence: Float
}

private struct BarDTO: Codable, Sendable {
    var startOffset: Int
    var endOffset: Int
    var sortOrder: Int
}
