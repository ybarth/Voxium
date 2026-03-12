// PlainTextExporter.swift
// Voxium – Phase 12 Document Export
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - PlainTextExporter

/// Exports Voxium content as plain text (.txt).
/// Uses simple string concatenation with optional bar numbers, timestamps,
/// and bracketed annotations.
struct PlainTextExporter: DocumentExporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedFormats: Set<DocumentFormat> { [.plainText] }

    func export(entries: [ExportEntry], options: ExportOptions) async throws -> Data {
        var output = ""

        for (index, entry) in entries.enumerated() {
            if index > 0 {
                // Separate entries with double newlines.
                output += "\n\n"
            }

            output += renderEntry(entry, options: options)
        }

        // Trim and ensure final newline.
        output = output.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"

        guard let data = output.data(using: .utf8) else {
            throw DocumentExportError.renderingFailed("Failed to encode plain text as UTF-8")
        }

        return data
    }

    // MARK: – Entry Rendering

    /// Renders a single ExportEntry as plain text.
    private func renderEntry(_ entry: ExportEntry, options: ExportOptions) -> String {
        var line = ""

        // Timestamp prefix.
        if options.includeTimestamps {
            line += "[--:--:--] "
        }

        // Bar number prefix.
        if options.includeBarNumbers, let barNum = entry.barNumber {
            line += "[Bar \(barNum)] "
        }

        // Entry name as a header for hierarchy level 0-1.
        if entry.hierarchyLevel <= 1, let name = entry.entryName, !name.isEmpty {
            let underline: String
            if entry.hierarchyLevel == 0 {
                underline = String(repeating: "=", count: min(name.count, 60))
            } else {
                underline = String(repeating: "-", count: min(name.count, 60))
            }
            line += "\(name)\n\(underline)\n\n"
        }

        // Body text.
        line += entry.text

        // Annotations.
        if options.includeAnnotations && !entry.annotations.isEmpty &&
           options.annotationStyle != .omit {
            line += "\n"
            line += renderAnnotations(entry.annotations)
        }

        return line
    }

    // MARK: – Annotations

    /// Renders annotations as bracketed text with type prefixes.
    private func renderAnnotations(_ annotations: [ExportAnnotation]) -> String {
        var result = ""

        for annotation in annotations {
            let prefix = annotationPrefix(for: annotation.type)
            result += "\n[\(prefix): \(annotation.content)]"
        }

        return result
    }

    // MARK: – Helpers

    /// Returns a short prefix for annotation types.
    private func annotationPrefix(for type: AnnotationType) -> String {
        switch type {
        case .question:    return "Q"
        case .comment:     return "C"
        case .instruction: return "I"
        }
    }
}
