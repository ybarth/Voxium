// WordExporter.swift
// Voxium – Phase 12 Document Export
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - WordExporter

/// Exports Voxium content to .docx (OOXML) format by generating the required
/// XML structure and packaging it as a ZIP archive.
struct WordExporter: DocumentExporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedFormats: Set<DocumentFormat> { [.docx] }

    func export(entries: [ExportEntry], options: ExportOptions) async throws -> Data {
        let builder = DocxBuilder(entries: entries, options: options)
        return try builder.build()
    }
}

// MARK: - DocxBuilder

/// Constructs the OOXML .docx archive with all required files.
private final class DocxBuilder {

    private let entries: [ExportEntry]
    private let options: ExportOptions
    private var commentCounter: Int = 0
    private var comments: [(id: Int, author: String, text: String)] = []

    init(entries: [ExportEntry], options: ExportOptions) {
        self.entries = entries
        self.options = options
    }

    // MARK: – Build

    func build() throws -> Data {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Voxium_DocxExport_\(UUID().uuidString)")

        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            // Create directory structure.
            let wordDir = tempDir.appendingPathComponent("word")
            let relsDir = tempDir.appendingPathComponent("_rels")
            let wordRelsDir = wordDir.appendingPathComponent("_rels")

            try FileManager.default.createDirectory(at: wordDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: relsDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: wordRelsDir, withIntermediateDirectories: true)

            // Generate and write all files.
            try writeContentTypes(to: tempDir)
            try writeRootRels(to: relsDir)
            try writeWordRels(to: wordRelsDir)
            try writeDocumentXML(to: wordDir)
            try writeStylesXML(to: wordDir)

            if !comments.isEmpty {
                try writeCommentsXML(to: wordDir)
            }

            // Zip the directory into .docx.
            let docxData = try zipDirectory(tempDir)

            // Clean up.
            try? FileManager.default.removeItem(at: tempDir)

            return docxData
        } catch let error as DocumentExportError {
            try? FileManager.default.removeItem(at: tempDir)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: tempDir)
            throw DocumentExportError.exportFailed(error.localizedDescription)
        }
    }

    // MARK: – [Content_Types].xml

    private func writeContentTypes(to dir: URL) throws {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
          <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
        """
        if !comments.isEmpty {
            xml += """
              <Override PartName="/word/comments.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.comments+xml"/>
            """
        }
        xml += """
        </Types>
        """

        try xml.write(
            to: dir.appendingPathComponent("[Content_Types].xml"),
            atomically: true,
            encoding: .utf8
        )
    }

    // MARK: – _rels/.rels

    private func writeRootRels(to relsDir: URL) throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
        </Relationships>
        """

        try xml.write(
            to: relsDir.appendingPathComponent(".rels"),
            atomically: true,
            encoding: .utf8
        )
    }

    // MARK: – word/_rels/document.xml.rels

    private func writeWordRels(to wordRelsDir: URL) throws {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        """
        if !comments.isEmpty {
            xml += """
              <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/comments" Target="comments.xml"/>
            """
        }
        xml += """
        </Relationships>
        """

        try xml.write(
            to: wordRelsDir.appendingPathComponent("document.xml.rels"),
            atomically: true,
            encoding: .utf8
        )
    }

    // MARK: – word/document.xml

    private func writeDocumentXML(to wordDir: URL) throws {
        var body = ""

        for entry in entries {
            body += buildParagraph(for: entry)
        }

        let xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
                    xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <w:body>
        \(body)
          </w:body>
        </w:document>
        """

        try xml.write(
            to: wordDir.appendingPathComponent("document.xml"),
            atomically: true,
            encoding: .utf8
        )
    }

    /// Builds OOXML paragraph elements for an export entry.
    private func buildParagraph(for entry: ExportEntry) -> String {
        var paragraphs = ""

        // Paragraph properties: style based on hierarchy level.
        let styleId = styleForLevel(entry.hierarchyLevel)
        let pPr = "      <w:pPr><w:pStyle w:val=\"\(styleId)\"/></w:pPr>\n"

        // Build runs for the text content.
        var textContent = ""

        if options.includeBarNumbers, let barNum = entry.barNumber {
            textContent += "[Bar \(barNum)] "
        }

        if options.includeTimestamps {
            textContent += "[--:--:--] "
        }

        textContent += entry.text

        // Colour run properties.
        let rPr: String
        if options.includeColorFormatting, let color = entry.color {
            let hex = colorToHex(color)
            rPr = "        <w:rPr><w:color w:val=\"\(hex)\"/></w:rPr>\n"
        } else {
            rPr = ""
        }

        // Escape XML special characters.
        let escapedText = escapeXML(textContent)

        paragraphs += """
            <w:p>
        \(pPr)      <w:r>
        \(rPr)        <w:t xml:space="preserve">\(escapedText)</w:t>
              </w:r>
            </w:p>

        """

        // Handle annotations.
        if options.includeAnnotations {
            for annotation in entry.annotations {
                switch options.annotationStyle {
                case .comment:
                    commentCounter += 1
                    comments.append((
                        id: commentCounter,
                        author: "Voxium",
                        text: "[\(annotation.type.displayName)] \(annotation.content)"
                    ))

                case .inline:
                    let prefix = annotationPrefix(for: annotation.type)
                    let annotationText = escapeXML("\(prefix): \(annotation.content)")
                    paragraphs += """
            <w:p>
              <w:pPr><w:pStyle w:val="AnnotationText"/></w:pPr>
              <w:r>
                <w:rPr><w:i/><w:color w:val="666666"/></w:rPr>
                <w:t xml:space="preserve">\(annotationText)</w:t>
              </w:r>
            </w:p>

        """

                case .footnote:
                    let prefix = annotationPrefix(for: annotation.type)
                    let annotationText = escapeXML("\(prefix): \(annotation.content)")
                    paragraphs += """
            <w:p>
              <w:pPr><w:pStyle w:val="FootnoteText"/></w:pPr>
              <w:r>
                <w:rPr><w:sz w:val="18"/><w:color w:val="888888"/></w:rPr>
                <w:t xml:space="preserve">\(annotationText)</w:t>
              </w:r>
            </w:p>

        """

                case .omit:
                    break
                }
            }
        }

        return paragraphs
    }

    // MARK: – word/styles.xml

    private func writeStylesXML(to wordDir: URL) throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:style w:type="paragraph" w:styleId="Heading1">
            <w:name w:val="heading 1"/>
            <w:pPr><w:outlineLvl w:val="0"/></w:pPr>
            <w:rPr><w:b/><w:sz w:val="36"/></w:rPr>
          </w:style>
          <w:style w:type="paragraph" w:styleId="Heading2">
            <w:name w:val="heading 2"/>
            <w:pPr><w:outlineLvl w:val="1"/></w:pPr>
            <w:rPr><w:b/><w:sz w:val="32"/></w:rPr>
          </w:style>
          <w:style w:type="paragraph" w:styleId="Heading3">
            <w:name w:val="heading 3"/>
            <w:pPr><w:outlineLvl w:val="2"/></w:pPr>
            <w:rPr><w:b/><w:sz w:val="28"/></w:rPr>
          </w:style>
          <w:style w:type="paragraph" w:styleId="Normal">
            <w:name w:val="Normal"/>
            <w:rPr><w:sz w:val="24"/></w:rPr>
          </w:style>
          <w:style w:type="paragraph" w:styleId="AnnotationText">
            <w:name w:val="Annotation Text"/>
            <w:rPr><w:i/><w:sz w:val="20"/><w:color w:val="666666"/></w:rPr>
          </w:style>
          <w:style w:type="paragraph" w:styleId="FootnoteText">
            <w:name w:val="Footnote Text"/>
            <w:rPr><w:sz w:val="18"/><w:color w:val="888888"/></w:rPr>
          </w:style>
        </w:styles>
        """

        try xml.write(
            to: wordDir.appendingPathComponent("styles.xml"),
            atomically: true,
            encoding: .utf8
        )
    }

    // MARK: – word/comments.xml

    private func writeCommentsXML(to wordDir: URL) throws {
        var commentsXML = ""
        for comment in comments {
            let escapedText = escapeXML(comment.text)
            commentsXML += """
              <w:comment w:id="\(comment.id)" w:author="\(escapeXML(comment.author))" w:date="\(isoDate())">
                <w:p>
                  <w:r>
                    <w:t>\(escapedText)</w:t>
                  </w:r>
                </w:p>
              </w:comment>

            """
        }

        let xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:comments xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
        \(commentsXML)</w:comments>
        """

        try xml.write(
            to: wordDir.appendingPathComponent("comments.xml"),
            atomically: true,
            encoding: .utf8
        )
    }

    // MARK: – ZIP

    /// Zips the directory into a .docx file using the `ditto` command.
    private func zipDirectory(_ dir: URL) throws -> Data {
        let zipURL = dir.appendingPathExtension("docx")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-ck", "--sequesterRsrc", dir.path, zipURL.path]

        let errorPipe = Pipe()
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errorString = String(data: errorData, encoding: .utf8) ?? "Unknown"
            throw DocumentExportError.renderingFailed("ZIP failed: \(errorString)")
        }

        let data = try Data(contentsOf: zipURL)
        try? FileManager.default.removeItem(at: zipURL)

        return data
    }

    // MARK: – Helpers

    private func styleForLevel(_ level: Int) -> String {
        switch level {
        case 0: return "Heading1"
        case 1: return "Heading2"
        case 2: return "Heading3"
        default: return "Normal"
        }
    }

    private func colorToHex(_ color: CodableColor) -> String {
        let r = Int(max(0, min(255, color.r * 255)))
        let g = Int(max(0, min(255, color.g * 255)))
        let b = Int(max(0, min(255, color.b * 255)))
        return String(format: "%02X%02X%02X", r, g, b)
    }

    private func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private func annotationPrefix(for type: AnnotationType) -> String {
        switch type {
        case .question:    return "Question"
        case .comment:     return "Comment"
        case .instruction: return "Instruction"
        }
    }

    private func isoDate() -> String {
        let formatter = ISO8601DateFormatter()
        return formatter.string(from: Date())
    }
}
