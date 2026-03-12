// CaptureStage.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - CaptureStage

/// Stage 1: Channel-specific preprocessing of raw text.
///
/// Cleans and normalises the incoming text depending on the ingestion channel:
/// - **Clipboard**: trims whitespace, normalises line endings.
/// - **Screen OCR**: removes common OCR artefacts (doubled spaces, stray line breaks).
/// - **Dictation**: placeholder for future AI-driven transcription correction.
/// - **Document import**: preserves structural hints and extracts basic metadata.
/// - **Quick capture**: minimal trim.
struct CaptureStage: SmelterStage {

    let stageName = "CaptureStage"

    private let logger = Logger(subsystem: "com.voxium.smelter", category: "CaptureStage")

    func process(_ context: SmelterContext) async throws -> SmelterContext {
        var ctx = context
        logger.info("Processing channel: \(ctx.channel.rawValue)")

        switch ctx.channel {
        case .clipboard:
            ctx = processClipboard(ctx)

        case .quickCapture:
            ctx = processQuickCapture(ctx)

        case .screenOCR:
            ctx = processScreenOCR(ctx)

        case .dictation:
            ctx = processDictation(ctx)

        case .documentImport:
            ctx = processDocumentImport(ctx)
        }

        // Validate we still have non-empty text after cleaning.
        if ctx.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ctx.addError(
                stage: stageName,
                description: "Text is empty after preprocessing.",
                isFatal: true
            )
        }

        return ctx
    }

    // MARK: – Channel Processors

    /// Clipboard: trim whitespace, normalise line endings, detect encoding issues.
    private func processClipboard(_ context: SmelterContext) -> SmelterContext {
        var ctx = context

        // Trim leading/trailing whitespace and newlines.
        var text = ctx.rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        // Normalise Windows line endings (CR+LF) to Unix (LF).
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")

        // Detect and flag potential encoding artefacts (replacement character).
        if text.contains("\u{FFFD}") {
            ctx.addError(
                stage: stageName,
                description: "Clipboard text contains Unicode replacement characters (possible encoding issue)."
            )
            // Non-fatal: continue with the text as-is.
        }

        // Collapse runs of 3+ newlines into 2.
        text = collapseExcessiveNewlines(text, maxConsecutive: 2)

        ctx.rawText = text
        ctx.metadata["capture.source"] = "clipboard"
        return ctx
    }

    /// Quick capture: minimal trim, preserve user intent.
    private func processQuickCapture(_ context: SmelterContext) -> SmelterContext {
        var ctx = context
        ctx.rawText = ctx.rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        ctx.metadata["capture.source"] = "quickCapture"
        return ctx
    }

    /// Screen OCR: clean up common OCR artefacts.
    private func processScreenOCR(_ context: SmelterContext) -> SmelterContext {
        var ctx = context
        var text = ctx.rawText

        // Normalise line endings.
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")

        // OCR commonly inserts extra spaces between words.
        // Collapse runs of 2+ spaces (within a line) into a single space.
        text = collapseHorizontalSpaces(text)

        // OCR may break words across lines incorrectly. Rejoin hyphenated
        // line-break sequences (e.g. "exam-\nple" -> "example").
        text = rejoinHyphenatedLineBreaks(text)

        // Remove stray single-character lines that are likely artefacts.
        text = removeStrayLines(text, maxLength: 1)

        // Final trim.
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        ctx.rawText = text
        ctx.metadata["capture.source"] = "screenOCR"
        return ctx
    }

    /// Dictation: placeholder for AI-driven transcription correction.
    private func processDictation(_ context: SmelterContext) -> SmelterContext {
        var ctx = context

        // Minimal normalisation for now.
        var text = ctx.rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")

        // TODO: Phase 7+ — send to AIRouter for transcriptionCorrection /
        // dictationFormatting to fix homophones, punctuation, capitalisation.
        ctx.rawText = text
        ctx.metadata["capture.source"] = "dictation"

        if let fileURL = ctx.audioRecordingFileURL {
            ctx.metadata["capture.audioFile"] = fileURL
        }

        return ctx
    }

    /// Document import: preserve structural hints, extract metadata.
    private func processDocumentImport(_ context: SmelterContext) -> SmelterContext {
        var ctx = context
        var text = ctx.rawText

        // Normalise line endings.
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")

        // Trim but preserve internal structure.
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        ctx.rawText = text
        ctx.metadata["capture.source"] = "documentImport"

        // Record structural hint statistics for downstream stages.
        if !ctx.structuralHints.isEmpty {
            let hintCounts = Dictionary(
                grouping: ctx.structuralHints,
                by: { hintTypeKey($0.type) }
            ).mapValues { $0.count }

            for (key, count) in hintCounts {
                ctx.metadata["capture.hints.\(key)"] = "\(count)"
            }
        }

        return ctx
    }

    // MARK: – Hint Helpers

    /// Returns a stable string key for a `StructuralHintType` case, used for metadata keys.
    private func hintTypeKey(_ type: StructuralHintType) -> String {
        switch type {
        case .heading(let level): return "heading\(level)"
        case .pageBreak:          return "pageBreak"
        case .listItem(let ordered): return ordered ? "orderedListItem" : "unorderedListItem"
        case .codeBlock:          return "codeBlock"
        case .blockquote:         return "blockquote"
        case .paragraph:          return "paragraph"
        case .tableRow:           return "tableRow"
        }
    }

    // MARK: – Text Cleaning Utilities

    /// Collapses runs of consecutive newlines beyond `maxConsecutive` into
    /// exactly `maxConsecutive` newlines.
    private func collapseExcessiveNewlines(_ text: String, maxConsecutive: Int) -> String {
        let pattern = "\n{\(maxConsecutive + 1),}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return text
        }
        let replacement = String(repeating: "\n", count: maxConsecutive)
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }

    /// Collapses runs of 2+ horizontal spaces into a single space on each line.
    private func collapseHorizontalSpaces(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        let cleaned = lines.map { line -> String in
            guard let regex = try? NSRegularExpression(pattern: " {2,}") else {
                return line
            }
            let range = NSRange(line.startIndex..., in: line)
            return regex.stringByReplacingMatches(in: line, range: range, withTemplate: " ")
        }
        return cleaned.joined(separator: "\n")
    }

    /// Rejoins words that were hyphenated across a line break by OCR.
    /// "exam-\nple" becomes "example".
    private func rejoinHyphenatedLineBreaks(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "(\\w)-\\n(\\w)") else {
            return text
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: "$1$2")
    }

    /// Removes lines whose trimmed length is at most `maxLength`, unless the
    /// line is empty (preserved for paragraph breaks).
    private func removeStrayLines(_ text: String, maxLength: Int) -> String {
        let lines = text.components(separatedBy: "\n")
        let filtered = lines.filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty || trimmed.count > maxLength
        }
        return filtered.joined(separator: "\n")
    }
}
