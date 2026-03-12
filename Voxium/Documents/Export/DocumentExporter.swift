// DocumentExporter.swift
// Voxium – Phase 12 Document Export
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - DocumentExporter Protocol

/// A type that can export Voxium content to a specific document format.
protocol DocumentExporter: Sendable {

    /// The set of document formats this exporter can produce.
    var supportedFormats: Set<DocumentFormat> { get }

    /// Exports the given entries to the target format using the provided options.
    func export(entries: [ExportEntry], options: ExportOptions) async throws -> Data
}

// MARK: - ExportEntry

/// A single entry to be included in the exported document, representing
/// a bar or ingot-level chunk of text with its associated metadata.
struct ExportEntry: Sendable {

    /// The text content of this entry.
    var text: String

    /// The optional colour associated with this entry's ingot.
    var color: CodableColor?

    /// Annotations attached to this entry.
    var annotations: [ExportAnnotation]

    /// The bar number (one-based) within the source ingot, if applicable.
    var barNumber: Int?

    /// The hierarchy level: 0 = top level, 1 = child, etc.
    var hierarchyLevel: Int

    /// An optional display name for this entry (e.g. ingot preview).
    var entryName: String?
}

// MARK: - ExportAnnotation

/// An annotation to be included in the exported document.
struct ExportAnnotation: Sendable {

    /// The annotation type (question, comment, instruction).
    var type: AnnotationType

    /// The annotation's text content.
    var content: String

    /// Optional text range (character offsets) within the entry's text.
    var textRange: Range<Int>?
}

// MARK: - ExportOptions

/// Configuration options that control how the document is exported.
struct ExportOptions: Sendable {

    /// Whether to include annotations in the output.
    var includeAnnotations: Bool

    /// How annotations should be rendered.
    var annotationStyle: AnnotationExportStyle

    /// Whether to include bar numbers.
    var includeBarNumbers: Bool

    /// Whether to include timestamps as prefixes.
    var includeTimestamps: Bool

    /// Whether to apply colour formatting from ingot colours.
    var includeColorFormatting: Bool

    /// The page size for paginated formats (PDF, Word).
    var pageSize: PageSize

    /// Creates default export options.
    init(
        includeAnnotations: Bool = true,
        annotationStyle: AnnotationExportStyle = .footnote,
        includeBarNumbers: Bool = false,
        includeTimestamps: Bool = false,
        includeColorFormatting: Bool = true,
        pageSize: PageSize = .letter
    ) {
        self.includeAnnotations = includeAnnotations
        self.annotationStyle = annotationStyle
        self.includeBarNumbers = includeBarNumbers
        self.includeTimestamps = includeTimestamps
        self.includeColorFormatting = includeColorFormatting
        self.pageSize = pageSize
    }
}

// MARK: - AnnotationExportStyle

/// Controls how annotations are rendered in the exported document.
enum AnnotationExportStyle: String, Codable, CaseIterable, Sendable {

    /// Annotations appear as footnotes at the bottom of the page.
    case footnote

    /// Annotations appear inline within the text.
    case inline

    /// Annotations appear as comments (e.g. Word comments, HTML comments).
    case comment

    /// Annotations are excluded from the export.
    case omit

    var displayName: String {
        switch self {
        case .footnote: return "Footnotes"
        case .inline:   return "Inline"
        case .comment:  return "Comments"
        case .omit:     return "Omit"
        }
    }
}

// MARK: - PageSize

/// Supported page sizes for paginated document export.
enum PageSize: String, Codable, CaseIterable, Sendable {

    case letter
    case a4
    case legal

    /// The page dimensions in points (1/72 inch).
    var cgSize: CGSize {
        switch self {
        case .letter: return CGSize(width: 612, height: 792)   // 8.5 x 11 inches
        case .a4:     return CGSize(width: 595, height: 842)   // 210 x 297 mm
        case .legal:  return CGSize(width: 612, height: 1008)  // 8.5 x 14 inches
        }
    }

    var displayName: String {
        switch self {
        case .letter: return "US Letter"
        case .a4:     return "A4"
        case .legal:  return "US Legal"
        }
    }
}

// MARK: - DocumentExportError

/// Errors that can occur during document export.
enum DocumentExportError: LocalizedError, Sendable {

    /// The requested format is not supported by any registered exporter.
    case unsupportedFormat(DocumentFormat)

    /// The export produced no output data.
    case emptyOutput

    /// A rendering or serialisation error occurred.
    case renderingFailed(String)

    /// A general export failure.
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let format):
            return "Unsupported export format: \(format.displayName)"
        case .emptyOutput:
            return "Export produced no output"
        case .renderingFailed(let detail):
            return "Rendering failed: \(detail)"
        case .exportFailed(let message):
            return "Export failed: \(message)"
        }
    }
}

// MARK: - DocumentExportService

/// Coordinator that resolves IngotString entries into ExportEntry arrays
/// and dispatches to the appropriate exporter for the requested format.
final class DocumentExportService: Sendable {

    // MARK: – Registered Exporters

    private let exporters: [any DocumentExporter]

    /// Creates the service with the default set of exporters.
    init() {
        self.exporters = [
            PDFExporter(),
            WordExporter(),
            MarkdownExporter(),
            RTFExporter(),
            PlainTextExporter(),
        ]
    }

    /// Creates the service with a custom set of exporters (useful for testing).
    init(exporters: [any DocumentExporter]) {
        self.exporters = exporters
    }

    // MARK: – Export

    /// Exports the content of an IngotString to the given format.
    ///
    /// - Parameters:
    ///   - ingotString: The string to export.
    ///   - ingots: All available ingots (used to resolve entry references).
    ///   - format: The desired output format.
    ///   - options: Export configuration options.
    /// - Returns: The exported document data.
    func export(
        ingotString: IngotString,
        ingots: [Ingot],
        format: DocumentFormat,
        options: ExportOptions
    ) async throws -> Data {
        guard let exporter = exporters.first(where: { $0.supportedFormats.contains(format) }) else {
            throw DocumentExportError.unsupportedFormat(format)
        }

        let entries = resolveEntries(from: ingotString, ingots: ingots, options: options)
        let data = try await exporter.export(entries: entries, options: options)

        guard !data.isEmpty else {
            throw DocumentExportError.emptyOutput
        }

        return data
    }

    // MARK: – Entry Resolution

    /// Converts IngotString entries into ExportEntry instances by resolving
    /// ingot references and extracting text, colours, and annotations.
    private func resolveEntries(
        from ingotString: IngotString,
        ingots: [Ingot],
        options: ExportOptions
    ) -> [ExportEntry] {
        let sortedEntries = ingotString.entries.sorted { $0.sortOrder < $1.sortOrder }
        let ingotMap = Dictionary(uniqueKeysWithValues: ingots.map { ($0.id, $0) })

        return sortedEntries.compactMap { entry in
            guard let ingot = ingotMap[entry.ingotID] else { return nil }

            // Determine the text to export (full or bar sub-range).
            let text: String
            let bars = ingot.bars.sorted { $0.sortOrder < $1.sortOrder }

            if let barStart = entry.barRangeStart, let barEnd = entry.barRangeEnd, !bars.isEmpty {
                let selectedBars = bars.filter { $0.sortOrder >= barStart && $0.sortOrder <= barEnd }
                text = selectedBars.map(\.text).joined(separator: "\n\n")
            } else {
                text = ingot.rawText
            }

            // Collect annotations if requested.
            var exportAnnotations: [ExportAnnotation] = []
            if options.includeAnnotations && entry.includeAnnotations {
                exportAnnotations = ingot.annotations.map { annotation in
                    ExportAnnotation(
                        type: annotation.annotationType,
                        content: annotation.content,
                        textRange: nil
                    )
                }
            }

            // Determine hierarchy level from parent chain.
            var hierarchyLevel = 0
            var current = ingot.parent
            while current != nil {
                hierarchyLevel += 1
                current = current?.parent
            }

            return ExportEntry(
                text: text,
                color: ingot.color,
                annotations: exportAnnotations,
                barNumber: entry.barRangeStart.map { $0 + 1 },
                hierarchyLevel: hierarchyLevel,
                entryName: ingot.textPreview
            )
        }
    }

    // MARK: – Query

    /// Returns the set of all formats supported across all registered exporters.
    var supportedFormats: Set<DocumentFormat> {
        exporters.reduce(into: Set<DocumentFormat>()) { result, exporter in
            result.formUnion(exporter.supportedFormats)
        }
    }
}
