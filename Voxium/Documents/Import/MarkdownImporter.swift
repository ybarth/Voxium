// MarkdownImporter.swift
// Voxium – Phase 11 Document Import
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - MarkdownImporter

/// Imports Markdown (.md) documents using regex-based parsing to detect
/// headings, code blocks, blockquotes, lists, and paragraphs.
/// No external dependencies required.
struct MarkdownImporter: DocumentImporter, Sendable {

    // MARK: – Configuration

    /// When `true`, Markdown formatting characters are stripped from the raw text.
    /// When `false`, the raw Markdown source is preserved as-is.
    var stripFormatting: Bool = true

    // MARK: – Protocol Conformance

    var supportedExtensions: Set<String> { ["md", "markdown", "mdown", "mkd"] }

    func extractText(from url: URL) async throws -> ImportedDocument {
        let source: String
        do {
            source = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw DocumentImportError.importFailed("Cannot read file: \(error.localizedDescription)")
        }

        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyContent(url)
        }

        let lines = source.components(separatedBy: "\n")
        var rawText = ""
        var hints: [StructuralHint] = []
        var metadata: [String: String] = [:]

        var inCodeBlock = false
        var codeBlockStart = 0
        var codeBlockContent = ""
        var pendingParagraph = ""
        var pendingParagraphStart = 0

        // Extract title from first H1 heading if present.
        var foundTitle = false

        for line in lines {
            // Fenced code block toggle.
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                if inCodeBlock {
                    // End code block.
                    inCodeBlock = false
                    let start = codeBlockStart
                    let text = stripFormatting ? codeBlockContent : "```\n" + codeBlockContent + "```"
                    rawText += text + "\n\n"
                    hints.append(StructuralHint(
                        type: .codeBlock,
                        range: start..<rawText.count
                    ))
                    codeBlockContent = ""
                } else {
                    // Start code block.
                    flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                                   rawText: &rawText, hints: &hints)
                    inCodeBlock = true
                    codeBlockStart = rawText.count
                }
                continue
            }

            if inCodeBlock {
                codeBlockContent += line + "\n"
                continue
            }

            // Blank line: flush pending paragraph.
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                               rawText: &rawText, hints: &hints)
                continue
            }

            // Heading: # through ######
            if let headingMatch = matchHeading(line) {
                flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                               rawText: &rawText, hints: &hints)

                let start = rawText.count
                let content = stripFormatting ? headingMatch.text : line
                rawText += content + "\n\n"
                hints.append(StructuralHint(
                    type: .heading(level: headingMatch.level),
                    range: start..<rawText.count
                ))

                if !foundTitle && headingMatch.level == 1 {
                    metadata["title"] = headingMatch.text
                    foundTitle = true
                }
                continue
            }

            // Blockquote: > prefix
            if line.trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                               rawText: &rawText, hints: &hints)

                let start = rawText.count
                let content: String
                if stripFormatting {
                    content = line.trimmingCharacters(in: .whitespaces)
                        .dropFirst()  // Remove ">"
                        .trimmingCharacters(in: .whitespaces)
                } else {
                    content = line
                }
                rawText += content + "\n\n"
                hints.append(StructuralHint(
                    type: .blockquote,
                    range: start..<rawText.count
                ))
                continue
            }

            // Unordered list item: - or * prefix
            if matchUnorderedListItem(line) {
                flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                               rawText: &rawText, hints: &hints)

                let start = rawText.count
                let content: String
                if stripFormatting {
                    content = stripListPrefix(line, ordered: false)
                } else {
                    content = line
                }
                rawText += content + "\n"
                hints.append(StructuralHint(
                    type: .listItem(ordered: false),
                    range: start..<rawText.count
                ))
                continue
            }

            // Ordered list item: 1. prefix
            if matchOrderedListItem(line) {
                flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                               rawText: &rawText, hints: &hints)

                let start = rawText.count
                let content: String
                if stripFormatting {
                    content = stripListPrefix(line, ordered: true)
                } else {
                    content = line
                }
                rawText += content + "\n"
                hints.append(StructuralHint(
                    type: .listItem(ordered: true),
                    range: start..<rawText.count
                ))
                continue
            }

            // Regular text: accumulate into a paragraph.
            if pendingParagraph.isEmpty {
                pendingParagraphStart = rawText.count
            }
            let lineContent = stripFormatting ? stripInlineFormatting(line) : line
            pendingParagraph += (pendingParagraph.isEmpty ? "" : " ") + lineContent
        }

        // Flush any remaining content.
        if inCodeBlock {
            let text = stripFormatting ? codeBlockContent : "```\n" + codeBlockContent + "```"
            rawText += text + "\n\n"
            hints.append(StructuralHint(
                type: .codeBlock,
                range: codeBlockStart..<rawText.count
            ))
        }
        flushParagraph(&pendingParagraph, start: &pendingParagraphStart,
                       rawText: &rawText, hints: &hints)

        rawText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        return ImportedDocument(
            rawText: rawText,
            structuralHints: hints,
            sourceFormat: .markdown,
            metadata: metadata
        )
    }

    // MARK: – Helpers

    /// Flushes accumulated paragraph text into the raw text and creates a hint.
    private func flushParagraph(
        _ paragraph: inout String,
        start: inout Int,
        rawText: inout String,
        hints: inout [StructuralHint]
    ) {
        let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            paragraph = ""
            return
        }

        let actualStart = start
        rawText += trimmed + "\n\n"
        hints.append(StructuralHint(
            type: .paragraph,
            range: actualStart..<rawText.count
        ))
        paragraph = ""
    }

    // MARK: – Heading

    private struct HeadingMatch {
        let level: Int
        let text: String
    }

    /// Matches ATX-style headings: # Heading through ###### Heading.
    private func matchHeading(_ line: String) -> HeadingMatch? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("#") else { return nil }

        var level = 0
        for char in trimmed {
            if char == "#" {
                level += 1
            } else {
                break
            }
        }
        guard level >= 1, level <= 6 else { return nil }

        let text = String(trimmed.dropFirst(level))
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            .trimmingCharacters(in: .whitespaces)

        guard !text.isEmpty else { return nil }
        return HeadingMatch(level: level, text: text)
    }

    // MARK: – Lists

    private func matchUnorderedListItem(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ")
    }

    private func matchOrderedListItem(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        // Match patterns like "1. ", "12. ", "123. "
        guard let dotIndex = trimmed.firstIndex(of: ".") else { return false }
        let prefix = trimmed[trimmed.startIndex..<dotIndex]
        guard !prefix.isEmpty, prefix.allSatisfy(\.isNumber) else { return false }
        let afterDot = trimmed.index(after: dotIndex)
        guard afterDot < trimmed.endIndex, trimmed[afterDot] == " " else { return false }
        return true
    }

    private func stripListPrefix(_ line: String, ordered: Bool) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if ordered {
            // Remove "N. " prefix.
            if let dotIndex = trimmed.firstIndex(of: ".") {
                let afterDot = trimmed.index(after: dotIndex)
                if afterDot < trimmed.endIndex {
                    return String(trimmed[trimmed.index(after: afterDot)...])
                        .trimmingCharacters(in: .whitespaces)
                }
            }
            return trimmed
        } else {
            // Remove "- ", "* ", or "+ " prefix.
            if trimmed.count > 2 {
                return String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            }
            return trimmed
        }
    }

    // MARK: – Inline Formatting

    /// Strips common inline Markdown formatting: bold, italic, code, links, images.
    private func stripInlineFormatting(_ text: String) -> String {
        var result = text

        // Bold + italic (***text*** or ___text___)
        result = result.replacingOccurrences(
            of: #"\*{3}(.+?)\*{3}"#, with: "$1",
            options: .regularExpression)
        result = result.replacingOccurrences(
            of: #"_{3}(.+?)_{3}"#, with: "$1",
            options: .regularExpression)

        // Bold (**text** or __text__)
        result = result.replacingOccurrences(
            of: #"\*{2}(.+?)\*{2}"#, with: "$1",
            options: .regularExpression)
        result = result.replacingOccurrences(
            of: #"_{2}(.+?)_{2}"#, with: "$1",
            options: .regularExpression)

        // Italic (*text* or _text_)
        result = result.replacingOccurrences(
            of: #"\*(.+?)\*"#, with: "$1",
            options: .regularExpression)
        result = result.replacingOccurrences(
            of: #"_(.+?)_"#, with: "$1",
            options: .regularExpression)

        // Inline code (`text`)
        result = result.replacingOccurrences(
            of: #"`(.+?)`"#, with: "$1",
            options: .regularExpression)

        // Links [text](url)
        result = result.replacingOccurrences(
            of: #"\[(.+?)\]\(.+?\)"#, with: "$1",
            options: .regularExpression)

        // Images ![alt](url) → alt text
        result = result.replacingOccurrences(
            of: #"!\[(.+?)\]\(.+?\)"#, with: "$1",
            options: .regularExpression)

        // Strikethrough ~~text~~
        result = result.replacingOccurrences(
            of: #"~~(.+?)~~"#, with: "$1",
            options: .regularExpression)

        return result
    }
}
