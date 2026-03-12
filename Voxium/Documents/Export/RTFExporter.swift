// RTFExporter.swift
// Voxium – Phase 12 Document Export
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import Foundation

// MARK: - RTFExporter

/// Exports Voxium content to Rich Text Format (.rtf) using NSAttributedString.
/// Maps hierarchy levels to font sizes, applies ingot colours as text foreground,
/// and renders annotations as italic bracketed text.
struct RTFExporter: DocumentExporter, Sendable {

    // MARK: – Configuration

    /// Font sizes for hierarchy levels.
    private static let headingFontSizes: [Int: CGFloat] = [
        0: 24,  // H1
        1: 20,  // H2
        2: 17,  // H3
        3: 15,  // H4
        4: 13,  // H5
    ]

    private static let bodyFontSize: CGFloat = 12
    private static let annotationFontSize: CGFloat = 10

    // MARK: – Protocol Conformance

    var supportedFormats: Set<DocumentFormat> { [.rtf] }

    func export(entries: [ExportEntry], options: ExportOptions) async throws -> Data {
        let attributed = buildAttributedString(entries: entries, options: options)

        guard attributed.length > 0 else {
            throw DocumentExportError.emptyOutput
        }

        let documentAttributes: [NSAttributedString.DocumentAttributeKey: Any] = [
            .documentType: NSAttributedString.DocumentType.rtf,
            .characterEncoding: String.Encoding.utf8.rawValue,
            .title: "Voxium Export",
        ]

        do {
            let data = try attributed.data(
                from: NSRange(location: 0, length: attributed.length),
                documentAttributes: documentAttributes
            )
            return data
        } catch {
            throw DocumentExportError.renderingFailed("RTF serialisation failed: \(error.localizedDescription)")
        }
    }

    // MARK: – Attributed String Builder

    /// Builds an NSMutableAttributedString representing the full export document.
    private func buildAttributedString(
        entries: [ExportEntry],
        options: ExportOptions
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()

        for (index, entry) in entries.enumerated() {
            if index > 0 {
                // Add spacing between entries.
                result.append(NSAttributedString(string: "\n\n"))
            }

            appendEntry(entry, to: result, options: options)
        }

        return result
    }

    /// Appends a single ExportEntry to the attributed string.
    private func appendEntry(
        _ entry: ExportEntry,
        to result: NSMutableAttributedString,
        options: ExportOptions
    ) {
        // Determine font.
        let fontSize = Self.headingFontSizes[entry.hierarchyLevel] ?? Self.bodyFontSize
        let isHeading = entry.hierarchyLevel < 3
        let font: NSFont

        if isHeading {
            font = NSFont.boldSystemFont(ofSize: fontSize)
        } else {
            font = NSFont.systemFont(ofSize: fontSize)
        }

        // Determine text colour.
        let textColor: NSColor
        if options.includeColorFormatting, let codableColor = entry.color {
            textColor = codableColor.nsColor
        } else {
            textColor = .textColor
        }

        // Build paragraph style.
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = 4
        paragraphStyle.paragraphSpacingBefore = isHeading ? 12 : 6
        paragraphStyle.paragraphSpacing = 6

        // Build the text content.
        var textContent = ""

        // Optional entry name as heading.
        if isHeading, let name = entry.entryName, !name.isEmpty {
            let headingAttributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: paragraphStyle,
            ]
            result.append(NSAttributedString(string: name + "\n", attributes: headingAttributes))
        }

        // Bar number prefix.
        if options.includeBarNumbers, let barNum = entry.barNumber {
            textContent += "[Bar \(barNum)] "
        }

        // Timestamp prefix.
        if options.includeTimestamps {
            textContent += "[--:--:--] "
        }

        textContent += entry.text

        // Body text attributes.
        let bodyFont = isHeading ? NSFont.systemFont(ofSize: Self.bodyFontSize) : font
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle,
        ]

        result.append(NSAttributedString(string: textContent, attributes: bodyAttributes))

        // Annotations.
        if options.includeAnnotations && !entry.annotations.isEmpty {
            appendAnnotations(entry.annotations, to: result, style: options.annotationStyle)
        }
    }

    /// Appends annotations to the attributed string in the specified style.
    private func appendAnnotations(
        _ annotations: [ExportAnnotation],
        to result: NSMutableAttributedString,
        style: AnnotationExportStyle
    ) {
        guard style != .omit else { return }

        let annotationFont = NSFont(
            descriptor: NSFont.systemFont(ofSize: Self.annotationFontSize)
                .fontDescriptor.withSymbolicTraits(.italic),
            size: Self.annotationFontSize
        ) ?? NSFont.systemFont(ofSize: Self.annotationFontSize)

        let annotationColor: NSColor = .secondaryLabelColor

        let annotationParagraphStyle = NSMutableParagraphStyle()
        annotationParagraphStyle.paragraphSpacingBefore = 4
        annotationParagraphStyle.firstLineHeadIndent = 20

        let attributes: [NSAttributedString.Key: Any] = [
            .font: annotationFont,
            .foregroundColor: annotationColor,
            .paragraphStyle: annotationParagraphStyle,
        ]

        for annotation in annotations {
            let label = annotationLabel(for: annotation.type)
            let text: String

            switch style {
            case .inline:
                text = "\n\(label): \(annotation.content)"
            case .footnote:
                text = "\n[\(label): \(annotation.content)]"
            case .comment:
                text = "\n[\(label): \(annotation.content)]"
            case .omit:
                continue
            }

            result.append(NSAttributedString(string: text, attributes: attributes))
        }
    }

    // MARK: – Helpers

    private func annotationLabel(for type: AnnotationType) -> String {
        switch type {
        case .question:    return "Q"
        case .comment:     return "C"
        case .instruction: return "I"
        }
    }
}
