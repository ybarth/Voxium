// PDFExporter.swift
// Voxium – Phase 12 Document Export
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import CoreGraphics
import CoreText
import Foundation

// MARK: - PDFExporter

/// Exports Voxium content to PDF using Core Graphics.
/// Renders text with ingot colours, handles page breaks, and includes
/// annotations as footnotes or margin notes.
struct PDFExporter: DocumentExporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedFormats: Set<DocumentFormat> { [.pdf] }

    func export(entries: [ExportEntry], options: ExportOptions) async throws -> Data {
        let renderer = PDFRenderer(entries: entries, options: options)
        return try renderer.render()
    }
}

// MARK: - PDFRenderer

/// Handles the actual rendering of entries into a PDF document using CGContext.
private final class PDFRenderer {

    // MARK: – Configuration

    private let entries: [ExportEntry]
    private let options: ExportOptions

    /// Page layout constants.
    private let margins = NSEdgeInsets(top: 72, left: 72, bottom: 72, right: 72)
    private let headerHeight: CGFloat = 20
    private let footerHeight: CGFloat = 20
    private let lineSpacing: CGFloat = 4
    private let paragraphSpacing: CGFloat = 12
    private let footnoteSpacing: CGFloat = 8

    /// Font sizes for different hierarchy levels.
    private let headingFontSizes: [Int: CGFloat] = [
        0: 18,  // H1
        1: 16,  // H2
        2: 14,  // H3
        3: 13,  // Body (deep hierarchy)
    ]

    private let bodyFontSize: CGFloat = 12
    private let footnoteFontSize: CGFloat = 9
    private let headerFooterFontSize: CGFloat = 9

    // MARK: – State

    private var pageSize: CGSize
    private var printableWidth: CGFloat
    private var printableHeight: CGFloat
    private var currentY: CGFloat = 0
    private var currentPage: Int = 0
    private var footnotes: [(index: Int, text: String)] = []
    private var footnoteCounter: Int = 0

    // MARK: – Init

    init(entries: [ExportEntry], options: ExportOptions) {
        self.entries = entries
        self.options = options
        self.pageSize = options.pageSize.cgSize
        self.printableWidth = pageSize.width - margins.left - margins.right
        self.printableHeight = pageSize.height - margins.top - margins.bottom - headerHeight - footerHeight
    }

    // MARK: – Render

    func render() throws -> Data {
        let data = NSMutableData()

        guard let consumer = CGDataConsumer(data: data as CFMutableData) else {
            throw DocumentExportError.renderingFailed("Failed to create PDF data consumer")
        }

        var mediaBox = CGRect(origin: .zero, size: pageSize)

        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw DocumentExportError.renderingFailed("Failed to create PDF context")
        }

        // Begin first page.
        beginPage(context: context)

        // Render entries.
        for entry in entries {
            try renderEntry(entry, context: context)
        }

        // Render any remaining footnotes.
        if !footnotes.isEmpty {
            renderFootnotes(context: context)
        }

        // End last page.
        endPage(context: context)
        context.closePDF()

        return data as Data
    }

    // MARK: – Page Management

    private func beginPage(context: CGContext) {
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        context.beginPDFPage(nil)
        currentPage += 1
        currentY = pageSize.height - margins.top - headerHeight

        // Draw header.
        drawHeader(context: context)
    }

    private func endPage(context: CGContext) {
        drawFooter(context: context)
        context.endPDFPage()
    }

    private func newPageIfNeeded(context: CGContext, requiredHeight: CGFloat) {
        let bottomLimit = margins.bottom + footerHeight + footnoteReserve()
        if currentY - requiredHeight < bottomLimit {
            // Render footnotes before ending the page.
            if !footnotes.isEmpty {
                renderFootnotes(context: context)
            }
            endPage(context: context)
            beginPage(context: context)
        }
    }

    private func footnoteReserve() -> CGFloat {
        guard !footnotes.isEmpty else { return 0 }
        return CGFloat(footnotes.count) * (footnoteFontSize + footnoteSpacing) + 20
    }

    // MARK: – Header / Footer

    private func drawHeader(context: CGContext) {
        let headerY = pageSize.height - margins.top
        let font = CTFontCreateWithName("Helvetica" as CFString, headerFooterFontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.gray.cgColor,
        ]
        let headerText = NSAttributedString(string: "Voxium Export", attributes: attributes)
        let line = CTLineCreateWithAttributedString(headerText)

        context.saveGState()
        context.textPosition = CGPoint(x: margins.left, y: headerY)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private func drawFooter(context: CGContext) {
        let footerY = margins.bottom
        let font = CTFontCreateWithName("Helvetica" as CFString, headerFooterFontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.gray.cgColor,
        ]

        // Page number (right-aligned).
        let pageText = NSAttributedString(string: "Page \(currentPage)", attributes: attributes)
        let pageLine = CTLineCreateWithAttributedString(pageText)
        let pageWidth = CTLineGetTypographicBounds(pageLine, nil, nil, nil)

        context.saveGState()
        context.textPosition = CGPoint(x: pageSize.width - margins.right - pageWidth, y: footerY)
        CTLineDraw(pageLine, context)
        context.restoreGState()
    }

    // MARK: – Entry Rendering

    private func renderEntry(_ entry: ExportEntry, context: CGContext) throws {
        // Determine font size based on hierarchy level.
        let fontSize = headingFontSizes[entry.hierarchyLevel] ?? bodyFontSize
        let isBold = entry.hierarchyLevel < 2

        let fontName = isBold ? "Helvetica-Bold" : "Helvetica"
        let font = CTFontCreateWithName(fontName as CFString, fontSize, nil)

        // Determine text colour.
        let textColor: CGColor
        if options.includeColorFormatting, let codableColor = entry.color {
            textColor = codableColor.nsColor.cgColor
        } else {
            textColor = NSColor.black.cgColor
        }

        // Build the text string.
        var displayText = ""

        if options.includeBarNumbers, let barNum = entry.barNumber {
            displayText += "[Bar \(barNum)] "
        }

        if options.includeTimestamps {
            displayText += "[--:--:--] "
        }

        displayText += entry.text

        // Handle inline annotations.
        if options.includeAnnotations && options.annotationStyle == .inline {
            for annotation in entry.annotations {
                let prefix = annotationPrefix(for: annotation.type)
                displayText += "\n\(prefix): \(annotation.content)"
            }
        }

        // Handle footnote annotations.
        if options.includeAnnotations && options.annotationStyle == .footnote {
            for annotation in entry.annotations {
                footnoteCounter += 1
                let prefix = annotationPrefix(for: annotation.type)
                displayText += " [\(footnoteCounter)]"
                footnotes.append((index: footnoteCounter, text: "\(prefix): \(annotation.content)"))
            }
        }

        // Create attributed string.
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle,
        ]

        let attributedText = NSAttributedString(string: displayText, attributes: attributes)

        // Calculate text height.
        let frameSetter = CTFramesetterCreateWithAttributedString(attributedText)
        let suggestedSize = CTFramesetterSuggestFrameSizeWithConstraints(
            frameSetter,
            CFRange(location: 0, length: attributedText.length),
            nil,
            CGSize(width: printableWidth, height: .greatestFiniteMagnitude),
            nil
        )

        // Check for page break.
        newPageIfNeeded(context: context, requiredHeight: suggestedSize.height + paragraphSpacing)

        // Draw the text.
        let textRect = CGRect(
            x: margins.left,
            y: currentY - suggestedSize.height,
            width: printableWidth,
            height: suggestedSize.height
        )

        let path = CGPath(rect: textRect, transform: nil)
        let frame = CTFramesetterCreateFrame(
            frameSetter,
            CFRange(location: 0, length: attributedText.length),
            path,
            nil
        )

        context.saveGState()
        CTFrameDraw(frame, context)
        context.restoreGState()

        currentY -= suggestedSize.height + paragraphSpacing
    }

    // MARK: – Footnotes

    private func renderFootnotes(context: CGContext) {
        guard !footnotes.isEmpty else { return }

        // Draw a separator line.
        currentY -= 10
        context.saveGState()
        context.setStrokeColor(NSColor.gray.cgColor)
        context.setLineWidth(0.5)
        context.move(to: CGPoint(x: margins.left, y: currentY))
        context.addLine(to: CGPoint(x: margins.left + printableWidth * 0.3, y: currentY))
        context.strokePath()
        context.restoreGState()
        currentY -= 8

        let font = CTFontCreateWithName("Helvetica" as CFString, footnoteFontSize, nil)

        for footnote in footnotes {
            let text = "[\(footnote.index)] \(footnote.text)"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.darkGray.cgColor,
            ]
            let attrText = NSAttributedString(string: text, attributes: attributes)
            let line = CTLineCreateWithAttributedString(attrText)

            // Check for page break.
            let lineHeight = footnoteFontSize + footnoteSpacing
            if currentY - lineHeight < margins.bottom + footerHeight {
                endPage(context: context)
                beginPage(context: context)
            }

            context.saveGState()
            context.textPosition = CGPoint(x: margins.left, y: currentY)
            CTLineDraw(line, context)
            context.restoreGState()

            currentY -= lineHeight
        }

        footnotes.removeAll()
    }

    // MARK: – Helpers

    private func annotationPrefix(for type: AnnotationType) -> String {
        switch type {
        case .question:    return "Question"
        case .comment:     return "Comment"
        case .instruction: return "Instruction"
        }
    }
}
