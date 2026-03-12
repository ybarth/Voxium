// DocumentImporter.swift
// Voxium – Phase 11 Document Import
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - DocumentImporter Protocol

/// A type that can import documents of specific formats, extracting raw text
/// and structural hints for downstream processing by the Smelter pipeline.
protocol DocumentImporter: Sendable {

    /// The set of file extensions this importer handles (lowercase, no dot).
    var supportedExtensions: Set<String> { get }

    /// Returns `true` if this importer can handle the file at the given URL.
    func canImport(url: URL) -> Bool

    /// Extracts text and structural metadata from the document at the given URL.
    func extractText(from url: URL) async throws -> ImportedDocument
}

// MARK: - Default canImport

extension DocumentImporter {
    func canImport(url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return supportedExtensions.contains(ext)
    }
}

// MARK: - ImportedDocument

/// The result of importing a document: raw text, structural hints, source format,
/// and key-value metadata extracted from the file.
struct ImportedDocument: Sendable {

    /// The full extracted plain text content.
    var rawText: String

    /// Structural hints describing the layout of the raw text.
    var structuralHints: [StructuralHint]

    /// The format of the source document.
    var sourceFormat: DocumentFormat

    /// Key-value metadata extracted from the document (e.g. author, title, page count).
    var metadata: [String: String]
}

// MARK: - StructuralHint

/// Describes a structural element within the imported document's raw text.
/// The range represents UTF-8 character offsets into `ImportedDocument.rawText`.
struct StructuralHint: Codable, Sendable {

    /// The type of structural element.
    var type: StructuralHintType

    /// The character offset range (start ..< end) within the raw text.
    var range: Range<Int>
}

// MARK: - StructuralHintType

/// The kind of structural element detected during import.
enum StructuralHintType: Codable, Sendable {

    /// A heading at the given level (1 = highest, 6 = lowest).
    case heading(level: Int)

    /// A page break between pages.
    case pageBreak

    /// A list item. `ordered` indicates numbered vs. bullet lists.
    case listItem(ordered: Bool)

    /// A fenced or indented code block.
    case codeBlock

    /// A blockquote.
    case blockquote

    /// A paragraph of body text.
    case paragraph

    /// A row within a table structure.
    case tableRow
}

// MARK: - DocumentImportError

/// Errors that can occur during document import.
enum DocumentImportError: LocalizedError, Sendable {

    /// The file does not exist at the given URL.
    case fileNotFound(URL)

    /// No importer registered for the file's extension.
    case unsupportedFormat(String)

    /// The importer could not extract any text from the file.
    case emptyContent(URL)

    /// The file's internal structure is corrupt or unreadable.
    case corruptFile(URL, String)

    /// A general import failure with an underlying description.
    case importFailed(String)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            return "File not found: \(url.lastPathComponent)"
        case .unsupportedFormat(let ext):
            return "Unsupported document format: .\(ext)"
        case .emptyContent(let url):
            return "No text content could be extracted from: \(url.lastPathComponent)"
        case .corruptFile(let url, let detail):
            return "Corrupt file \(url.lastPathComponent): \(detail)"
        case .importFailed(let message):
            return "Import failed: \(message)"
        }
    }
}

// MARK: - DocumentImportService

/// Coordinator that selects the correct importer based on file extension and
/// orchestrates the import pipeline.
final class DocumentImportService: Sendable {

    // MARK: – Registered Importers

    /// The ordered list of available importers.
    private let importers: [any DocumentImporter]

    /// Creates the service with the default set of importers.
    init() {
        self.importers = [
            PDFImporter(),
            WordImporter(),
            MarkdownImporter(),
            RTFImporter(),
            PlainTextImporter(),
        ]
    }

    /// Creates the service with a custom set of importers (useful for testing).
    init(importers: [any DocumentImporter]) {
        self.importers = importers
    }

    // MARK: – Import

    /// Imports the document at the given URL, selecting the appropriate importer
    /// based on the file extension.
    ///
    /// - Parameter url: The file URL of the document to import.
    /// - Returns: The imported document with text and structural hints.
    /// - Throws: `DocumentImportError` if the file cannot be imported.
    func importDocument(url: URL) async throws -> ImportedDocument {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DocumentImportError.fileNotFound(url)
        }

        let ext = url.pathExtension.lowercased()

        guard let importer = importers.first(where: { $0.canImport(url: url) }) else {
            throw DocumentImportError.unsupportedFormat(ext)
        }

        let document = try await importer.extractText(from: url)

        guard !document.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DocumentImportError.emptyContent(url)
        }

        return document
    }

    // MARK: – Query

    /// Returns the set of all file extensions supported across all registered importers.
    var supportedExtensions: Set<String> {
        importers.reduce(into: Set<String>()) { result, importer in
            result.formUnion(importer.supportedExtensions)
        }
    }

    /// Returns `true` if any registered importer can handle the given URL.
    func canImport(url: URL) -> Bool {
        importers.contains { $0.canImport(url: url) }
    }
}
