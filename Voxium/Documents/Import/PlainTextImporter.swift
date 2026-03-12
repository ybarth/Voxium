// PlainTextImporter.swift
// Voxium – Phase 11 Document Import
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - PlainTextImporter

/// Imports plain text (.txt) documents, splitting on double-newlines for paragraphs
/// and applying heuristics to detect potential headings.
struct PlainTextImporter: DocumentImporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedExtensions: Set<String> { ["txt", "text"] }

    func extractText(from url: URL) async throws -> ImportedDocument {
        let source: String
        do {
            source = try String(contentsOf: url, encoding: .utf8)
        } catch {
            // Retry with other encodings.
            do {
                source = try String(contentsOf: url, encoding: .isoLatin1)
            } catch {
                throw DocumentImportError.importFailed(
                    "Cannot read text file: \(error.localizedDescription)"
                )
            }
        }

        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyContent(url)
        }

        let normalized = source.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let paragraphs = splitIntoParagraphs(normalized)
        var rawText = ""
        var hints: [StructuralHint] = []
        var metadata: [String: String] = [:]

        // Attempt to infer a title from the first paragraph.
        var foundTitle = false

        for (index, paragraph) in paragraphs.enumerated() {
            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            let start = rawText.count
            rawText += trimmed + "\n\n"
            let end = rawText.count

            // Classify the paragraph.
            let hintType = classifyParagraph(
                trimmed,
                index: index,
                totalCount: paragraphs.count,
                nextParagraph: index + 1 < paragraphs.count ? paragraphs[index + 1] : nil
            )

            hints.append(StructuralHint(type: hintType, range: start..<end))

            // Use the first heading as the title.
            if !foundTitle, case .heading = hintType {
                metadata["title"] = trimmed
                foundTitle = true
            }
        }

        rawText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        return ImportedDocument(
            rawText: rawText,
            structuralHints: hints,
            sourceFormat: .plainText,
            metadata: metadata
        )
    }

    // MARK: – Paragraph Splitting

    /// Splits text into paragraphs on double-newlines.
    private func splitIntoParagraphs(_ text: String) -> [String] {
        // Split on two or more consecutive newlines.
        let pattern = "\n{2,}"
        let components = text.components(separatedBy: pattern)
        return components.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Alternative split using regex for cases where the simple split misses patterns.
    private func splitIntoParagraphsRegex(_ text: String) -> [String] {
        let regex = try? NSRegularExpression(pattern: "\\n\\s*\\n", options: [])
        let nsText = text as NSString
        let matches = regex?.matches(in: text, range: NSRange(location: 0, length: nsText.length)) ?? []

        var paragraphs: [String] = []
        var lastEnd = 0

        for match in matches {
            let range = NSRange(location: lastEnd, length: match.range.location - lastEnd)
            let paragraph = nsText.substring(with: range)
            if !paragraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                paragraphs.append(paragraph)
            }
            lastEnd = match.range.location + match.range.length
        }

        // Capture remaining text.
        if lastEnd < nsText.length {
            let remaining = nsText.substring(from: lastEnd)
            if !remaining.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                paragraphs.append(remaining)
            }
        }

        return paragraphs
    }

    // MARK: – Paragraph Classification

    /// Applies heuristics to classify a paragraph as a heading, list item, or body text.
    private func classifyParagraph(
        _ text: String,
        index: Int,
        totalCount: Int,
        nextParagraph: String?
    ) -> StructuralHintType {
        let lines = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // Single-line checks for headings.
        if lines.count == 1 {
            let line = lines[0]

            // ALL CAPS lines that are reasonably short are likely headings.
            if isAllCaps(line) && line.count <= 80 && line.count >= 2 {
                return .heading(level: isFirstParagraph(index) ? 1 : 2)
            }

            // Short lines (under ~60 chars) at the very start are likely titles.
            if isFirstParagraph(index) && line.count <= 60 {
                return .heading(level: 1)
            }

            // Short lines followed by a longer paragraph might be section headers.
            if line.count <= 60, !line.hasSuffix("."), !line.hasSuffix(","),
               let next = nextParagraph,
               next.trimmingCharacters(in: .whitespacesAndNewlines).count > line.count * 2 {
                return .heading(level: 2)
            }

            // Lines with underline-style separators (===== or -----)
            if let next = nextParagraph?.trimmingCharacters(in: .whitespaces) {
                if next.allSatisfy({ $0 == "=" }) && next.count >= 3 {
                    return .heading(level: 1)
                }
                if next.allSatisfy({ $0 == "-" }) && next.count >= 3 {
                    return .heading(level: 2)
                }
            }
        }

        // Multi-line: check if all lines start with bullet-like prefixes.
        let allBullets = lines.allSatisfy { line in
            line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ")
        }
        if allBullets && !lines.isEmpty {
            return .listItem(ordered: false)
        }

        // Check for numbered list pattern.
        let allNumbered = lines.allSatisfy { line in
            isNumberedListItem(line)
        }
        if allNumbered && !lines.isEmpty {
            return .listItem(ordered: true)
        }

        return .paragraph
    }

    // MARK: – Character Heuristics

    /// Returns `true` if the text is primarily uppercase letters.
    private func isAllCaps(_ text: String) -> Bool {
        let letters = text.filter(\.isLetter)
        guard !letters.isEmpty else { return false }
        let uppercased = letters.filter(\.isUppercase)
        return Double(uppercased.count) / Double(letters.count) > 0.8
    }

    /// Returns `true` if this is the first meaningful paragraph.
    private func isFirstParagraph(_ index: Int) -> Bool {
        index == 0
    }

    /// Returns `true` if the line matches a numbered list pattern (e.g. "1. ", "12) ").
    private func isNumberedListItem(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        // Pattern: digit(s) followed by . or ) and a space.
        guard let first = trimmed.first, first.isNumber else { return false }
        for (i, char) in trimmed.enumerated() {
            if char == "." || char == ")" {
                let nextIndex = trimmed.index(trimmed.startIndex, offsetBy: i + 1, limitedBy: trimmed.endIndex)
                if let nextIndex, nextIndex < trimmed.endIndex, trimmed[nextIndex] == " " {
                    return true
                }
                return false
            }
            if !char.isNumber { return false }
        }
        return false
    }
}
