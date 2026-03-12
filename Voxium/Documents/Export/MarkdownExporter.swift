// MarkdownExporter.swift
// Voxium – Phase 12 Document Export
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - MarkdownExporter

/// Exports Voxium content to Markdown format.
/// Maps hierarchy levels to ATX headings, entries to paragraphs,
/// and annotations to blockquotes or HTML comments.
struct MarkdownExporter: DocumentExporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedFormats: Set<DocumentFormat> { [.markdown] }

    func export(entries: [ExportEntry], options: ExportOptions) async throws -> Data {
        var output = ""

        // YAML frontmatter if there are entries with tags or metadata.
        if options.includeAnnotations {
            output += buildFrontmatter(entries: entries)
        }

        // Render each entry.
        for (index, entry) in entries.enumerated() {
            output += renderEntry(entry, index: index, options: options)
        }

        // Trim trailing whitespace.
        output = output.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"

        guard let data = output.data(using: .utf8) else {
            throw DocumentExportError.renderingFailed("Failed to encode Markdown as UTF-8")
        }

        return data
    }

    // MARK: – Frontmatter

    /// Generates YAML frontmatter with metadata from the entries.
    private func buildFrontmatter(entries: [ExportEntry]) -> String {
        let entryNames = entries.compactMap(\.entryName)
        guard !entryNames.isEmpty else { return "" }

        var yaml = "---\n"
        yaml += "title: \"Voxium Export\"\n"
        yaml += "entries: \(entries.count)\n"
        yaml += "exported: \(ISO8601DateFormatter().string(from: Date()))\n"
        yaml += "---\n\n"
        return yaml
    }

    // MARK: – Entry Rendering

    /// Renders a single ExportEntry as Markdown.
    private func renderEntry(_ entry: ExportEntry, index: Int, options: ExportOptions) -> String {
        var md = ""

        // Heading based on hierarchy level.
        let headingPrefix = headingMarker(for: entry.hierarchyLevel)

        // Entry name as heading if available.
        if let name = entry.entryName, !name.isEmpty {
            md += "\(headingPrefix) \(name)\n\n"
        }

        // Bar number prefix.
        var textPrefix = ""
        if options.includeBarNumbers, let barNum = entry.barNumber {
            textPrefix += "**[Bar \(barNum)]** "
        }

        // Timestamp prefix.
        if options.includeTimestamps {
            textPrefix += "`[--:--:--]` "
        }

        // Body text.
        md += textPrefix + entry.text + "\n\n"

        // Annotations.
        if options.includeAnnotations && !entry.annotations.isEmpty {
            md += renderAnnotations(entry.annotations, style: options.annotationStyle)
        }

        return md
    }

    // MARK: – Annotations

    /// Renders annotations in the specified style.
    private func renderAnnotations(
        _ annotations: [ExportAnnotation],
        style: AnnotationExportStyle
    ) -> String {
        var md = ""

        switch style {
        case .footnote:
            // Render as blockquotes with type labels.
            for annotation in annotations {
                let label = annotationLabel(for: annotation.type)
                md += "> **\(label):** \(annotation.content)\n"
            }
            md += "\n"

        case .inline:
            // Render as italic text within the paragraph.
            for annotation in annotations {
                let label = annotationLabel(for: annotation.type)
                md += "*\(label): \(annotation.content)*\n\n"
            }

        case .comment:
            // Render as HTML comments (invisible in rendered Markdown).
            for annotation in annotations {
                let label = annotationLabel(for: annotation.type)
                md += "<!-- \(label): \(annotation.content) -->\n"
            }
            md += "\n"

        case .omit:
            break
        }

        return md
    }

    // MARK: – Helpers

    /// Returns the ATX heading marker for a hierarchy level.
    private func headingMarker(for level: Int) -> String {
        let effectiveLevel = max(1, min(6, level + 1))
        return String(repeating: "#", count: effectiveLevel)
    }

    /// Returns a human-readable label for an annotation type.
    private func annotationLabel(for type: AnnotationType) -> String {
        switch type {
        case .question:    return "Question"
        case .comment:     return "Comment"
        case .instruction: return "Instruction"
        }
    }
}
