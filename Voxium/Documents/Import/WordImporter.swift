// WordImporter.swift
// Voxium – Phase 11 Document Import
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - WordImporter

/// Imports .docx (OOXML) documents by unzipping the package and parsing
/// `word/document.xml` with Foundation's XMLParser.
struct WordImporter: DocumentImporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedExtensions: Set<String> { ["docx"] }

    func extractText(from url: URL) async throws -> ImportedDocument {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Voxium_WordImport_\(UUID().uuidString)")

        do {
            // Unzip the .docx file (which is a ZIP archive).
            try unzipDocx(at: url, to: tempDir)

            // Parse the main document XML.
            let documentXMLURL = tempDir
                .appendingPathComponent("word")
                .appendingPathComponent("document.xml")

            guard FileManager.default.fileExists(atPath: documentXMLURL.path) else {
                throw DocumentImportError.corruptFile(url, "Missing word/document.xml")
            }

            let xmlData = try Data(contentsOf: documentXMLURL)
            let parser = DocxXMLParser(data: xmlData)
            let result = parser.parse()

            // Clean up temp directory.
            try? FileManager.default.removeItem(at: tempDir)

            guard !result.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw DocumentImportError.emptyContent(url)
            }

            // Extract metadata from core.xml if available.
            var metadata: [String: String] = [:]
            let coreXMLURL = tempDir
                .appendingPathComponent("docProps")
                .appendingPathComponent("core.xml")
            if FileManager.default.fileExists(atPath: coreXMLURL.path),
               let coreData = try? Data(contentsOf: coreXMLURL) {
                let coreParser = CoreXMLParser(data: coreData)
                metadata = coreParser.parse()
            }

            return ImportedDocument(
                rawText: result.rawText,
                structuralHints: result.hints,
                sourceFormat: .docx,
                metadata: metadata
            )
        } catch let error as DocumentImportError {
            try? FileManager.default.removeItem(at: tempDir)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: tempDir)
            throw DocumentImportError.importFailed(error.localizedDescription)
        }
    }

    // MARK: – Unzip

    /// Unzips the .docx file to a temporary directory using the `ditto` command.
    /// .docx files are ZIP archives, so standard unzipping works.
    private func unzipDocx(at source: URL, to destination: URL) throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-xk", source.path, destination.path]

        let pipe = Pipe()
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errorData = pipe.fileHandleForReading.readDataToEndOfFile()
            let errorString = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            throw DocumentImportError.corruptFile(source, "Unzip failed: \(errorString)")
        }
    }
}

// MARK: - DocxXMLParser

/// Parses `word/document.xml` from an OOXML .docx archive, extracting text
/// content from `<w:t>` elements and structural information from paragraph styles.
private final class DocxXMLParser: NSObject, XMLParserDelegate {

    // MARK: – Types

    struct ParseResult {
        var rawText: String = ""
        var hints: [StructuralHint] = []
    }

    // MARK: – State

    private let data: Data
    private var result = ParseResult()

    // Parsing state.
    private var isInParagraph = false
    private var isInRun = false
    private var isInText = false
    private var currentParagraphText = ""
    private var currentParagraphStyle: String?
    private var paragraphStartOffset = 0

    // MARK: – Init

    init(data: Data) {
        self.data = data
    }

    // MARK: – Parse

    func parse() -> ParseResult {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        parser.parse()
        return result
    }

    // MARK: – XMLParserDelegate

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        switch elementName {
        case "w:p":
            isInParagraph = true
            currentParagraphText = ""
            currentParagraphStyle = nil
            paragraphStartOffset = result.rawText.count

        case "w:pStyle":
            // Detect paragraph style (headings, lists, etc.)
            if let styleVal = attributes["w:val"] {
                currentParagraphStyle = styleVal
            }

        case "w:r":
            isInRun = true

        case "w:t":
            isInText = true

        case "w:numPr":
            // List item detection: paragraphs with <w:numPr> are list items.
            if currentParagraphStyle == nil {
                currentParagraphStyle = "ListParagraph"
            }

        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if isInText && isInRun && isInParagraph {
            currentParagraphText += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        switch elementName {
        case "w:t":
            isInText = false

        case "w:r":
            isInRun = false

        case "w:p":
            isInParagraph = false
            finalizeParagraph()

        default:
            break
        }
    }

    // MARK: – Helpers

    private func finalizeParagraph() {
        let trimmed = currentParagraphText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let start = result.rawText.count
        result.rawText += trimmed + "\n\n"
        let end = result.rawText.count

        let hintType = structuralHintType(for: currentParagraphStyle)
        result.hints.append(StructuralHint(type: hintType, range: start..<end))
    }

    /// Maps a Word paragraph style name to a StructuralHintType.
    private func structuralHintType(for style: String?) -> StructuralHintType {
        guard let style = style?.lowercased() else {
            return .paragraph
        }

        // Heading detection: "heading1", "heading 1", "Heading1", etc.
        if style.hasPrefix("heading") {
            let levelStr = style.replacingOccurrences(of: "heading", with: "")
                .trimmingCharacters(in: .whitespaces)
            if let level = Int(levelStr), (1...6).contains(level) {
                return .heading(level: level)
            }
            return .heading(level: 1)
        }

        // List detection.
        if style.contains("list") || style.contains("bullet") {
            return .listItem(ordered: false)
        }
        if style.contains("number") || style.contains("ordered") {
            return .listItem(ordered: true)
        }

        // Quote detection.
        if style.contains("quote") || style.contains("blockquote") {
            return .blockquote
        }

        return .paragraph
    }
}

// MARK: - CoreXMLParser

/// Parses `docProps/core.xml` from a .docx archive to extract metadata.
private final class CoreXMLParser: NSObject, XMLParserDelegate {

    private let data: Data
    private var metadata: [String: String] = [:]
    private var currentElement: String?
    private var currentText: String = ""

    init(data: Data) {
        self.data = data
    }

    func parse() -> [String: String] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        parser.parse()
        return metadata
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        currentElement = elementName
        currentText = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        switch elementName {
        case "dc:title":    metadata["title"] = trimmed
        case "dc:creator":  metadata["author"] = trimmed
        case "dc:subject":  metadata["subject"] = trimmed
        case "dc:description": metadata["description"] = trimmed
        case "cp:lastModifiedBy": metadata["lastModifiedBy"] = trimmed
        default: break
        }

        currentElement = nil
        currentText = ""
    }
}
