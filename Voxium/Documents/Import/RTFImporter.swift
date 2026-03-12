// RTFImporter.swift
// Voxium – Phase 11 Document Import
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import Foundation

// MARK: - RTFImporter

/// Imports Rich Text Format (.rtf) documents using `NSAttributedString` for parsing.
/// Detects paragraphs from paragraph style attributes and infers headings from
/// font size and bold patterns.
struct RTFImporter: DocumentImporter, Sendable {

    // MARK: – Configuration

    /// Font sizes at or above this threshold with bold weight are treated as headings.
    private static let headingThresholds: [(minSize: CGFloat, level: Int)] = [
        (24.0, 1),
        (20.0, 2),
        (17.0, 3),
        (15.0, 4),
        (13.0, 5),
        (12.0, 6),
    ]

    // MARK: – Protocol Conformance

    var supportedExtensions: Set<String> { ["rtf"] }

    func extractText(from url: URL) async throws -> ImportedDocument {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw DocumentImportError.importFailed("Cannot read RTF file: \(error.localizedDescription)")
        }

        // Parse RTF using NSAttributedString.
        var documentAttributes: NSDictionary?
        let attributedString: NSAttributedString
        do {
            attributedString = try NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: &documentAttributes
            )
        } catch {
            throw DocumentImportError.corruptFile(url, "RTF parsing failed: \(error.localizedDescription)")
        }

        let fullText = attributedString.string
        guard !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyContent(url)
        }

        // Extract metadata from document attributes.
        var metadata: [String: String] = [:]
        if let attrs = documentAttributes as? [NSAttributedString.DocumentAttributeKey: Any] {
            if let title = attrs[.title] as? String, !title.isEmpty {
                metadata["title"] = title
            }
            if let author = attrs[.author] as? String, !author.isEmpty {
                metadata["author"] = author
            }
            if let company = attrs[.company] as? String, !company.isEmpty {
                metadata["company"] = company
            }
            if let comment = attrs[.comment] as? String, !comment.isEmpty {
                metadata["comment"] = comment
            }
        }

        // Analyse attributed paragraphs for structural hints.
        let result = analyseParagraphs(in: attributedString)

        return ImportedDocument(
            rawText: result.rawText,
            structuralHints: result.hints,
            sourceFormat: .rtf,
            metadata: metadata
        )
    }

    // MARK: – Paragraph Analysis

    private struct AnalysisResult {
        var rawText: String
        var hints: [StructuralHint]
    }

    /// Splits the attributed string into paragraphs and generates structural hints
    /// based on font attributes.
    private func analyseParagraphs(in attributedString: NSAttributedString) -> AnalysisResult {
        let fullText = attributedString.string as NSString
        var rawText = ""
        var hints: [StructuralHint] = []

        // Enumerate by paragraph.
        fullText.enumerateSubstrings(
            in: NSRange(location: 0, length: fullText.length),
            options: .byParagraphs
        ) { substring, substringRange, _, _ in
            guard let paragraph = substring,
                  !paragraph.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return
            }

            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            let start = rawText.count
            rawText += trimmed + "\n\n"
            let end = rawText.count

            // Determine the dominant font attributes for this paragraph.
            let hintType = self.classifyParagraph(
                in: attributedString,
                range: substringRange
            )

            hints.append(StructuralHint(type: hintType, range: start..<end))
        }

        rawText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        return AnalysisResult(rawText: rawText, hints: hints)
    }

    /// Classifies a paragraph as heading or body text based on its font attributes.
    private func classifyParagraph(
        in attributedString: NSAttributedString,
        range: NSRange
    ) -> StructuralHintType {
        guard range.length > 0 else { return .paragraph }

        // Sample the font at the start of the paragraph.
        let sampleLocation = range.location
        let effectiveRange = NSRangePointer.allocate(capacity: 1)
        defer { effectiveRange.deallocate() }

        guard let font = attributedString.attribute(
            .font,
            at: sampleLocation,
            effectiveRange: effectiveRange
        ) as? NSFont else {
            return .paragraph
        }

        let fontSize = font.pointSize
        let isBold = font.fontDescriptor.symbolicTraits.contains(.bold)

        // Check against heading thresholds (largest first).
        if isBold {
            for threshold in Self.headingThresholds {
                if fontSize >= threshold.minSize {
                    return .heading(level: threshold.level)
                }
            }
        }

        // Check paragraph style for list detection.
        if let paragraphStyle = attributedString.attribute(
            .paragraphStyle,
            at: sampleLocation,
            effectiveRange: nil
        ) as? NSParagraphStyle {
            // If the paragraph has text lists, mark as list item.
            if !paragraphStyle.textLists.isEmpty {
                return .listItem(ordered: false)
            }
            // Indented text with a head indent may be a blockquote.
            if paragraphStyle.headIndent > 30 && paragraphStyle.firstLineHeadIndent > 30 {
                return .blockquote
            }
        }

        return .paragraph
    }
}
