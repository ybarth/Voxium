// PDFImporter.swift
// Voxium – Phase 11 Document Import
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import PDFKit
import Vision
import AppKit

// MARK: - PDFImporter

/// Imports PDF documents using PDFKit for text extraction.
/// Falls back to Vision OCR for scanned pages with no embedded text.
struct PDFImporter: DocumentImporter, Sendable {

    // MARK: – Protocol Conformance

    var supportedExtensions: Set<String> { ["pdf"] }

    func extractText(from url: URL) async throws -> ImportedDocument {
        guard let pdfDocument = PDFDocument(url: url) else {
            throw DocumentImportError.corruptFile(url, "Unable to open as PDF")
        }

        let pageCount = pdfDocument.pageCount
        guard pageCount > 0 else {
            throw DocumentImportError.emptyContent(url)
        }

        var rawText = ""
        var hints: [StructuralHint] = []
        var metadata: [String: String] = [:]

        // Extract metadata from document attributes.
        if let attributes = pdfDocument.documentAttributes {
            if let title = attributes[PDFDocumentAttribute.titleAttribute] as? String, !title.isEmpty {
                metadata["title"] = title
            }
            if let author = attributes[PDFDocumentAttribute.authorAttribute] as? String, !author.isEmpty {
                metadata["author"] = author
            }
            if let subject = attributes[PDFDocumentAttribute.subjectAttribute] as? String, !subject.isEmpty {
                metadata["subject"] = subject
            }
            if let creator = attributes[PDFDocumentAttribute.creatorAttribute] as? String, !creator.isEmpty {
                metadata["creator"] = creator
            }
        }
        metadata["pageCount"] = "\(pageCount)"

        // Process each page.
        for pageIndex in 0..<pageCount {
            guard let page = pdfDocument.page(at: pageIndex) else { continue }

            // Insert page break hint between pages (not before the first page).
            if pageIndex > 0 {
                let breakStart = rawText.count
                rawText += "\n"
                hints.append(StructuralHint(
                    type: .pageBreak,
                    range: breakStart..<rawText.count
                ))
            }

            // Attempt text extraction from embedded text layer.
            var pageText = page.string ?? ""

            // If the page has no text, attempt OCR via Vision framework.
            if pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                pageText = await ocrPage(page)
            }

            // Parse the page text into paragraphs.
            let paragraphs = splitIntoParagraphs(pageText)
            for paragraph in paragraphs {
                let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }

                let start = rawText.count
                rawText += trimmed + "\n\n"
                let end = rawText.count

                hints.append(StructuralHint(
                    type: .paragraph,
                    range: start..<end
                ))
            }
        }

        // Trim trailing whitespace.
        rawText = rawText.trimmingCharacters(in: .whitespacesAndNewlines)

        return ImportedDocument(
            rawText: rawText,
            structuralHints: hints,
            sourceFormat: .pdf,
            metadata: metadata
        )
    }

    // MARK: – OCR Fallback

    /// Renders a PDF page as an image and runs Vision OCR to extract text.
    private func ocrPage(_ page: PDFPage) async -> String {
        // Render the page to a CGImage at 2x resolution for better OCR accuracy.
        let pageRect = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2.0
        let size = CGSize(width: pageRect.width * scale, height: pageRect.height * scale)

        let image = NSImage(size: size)
        image.lockFocus()
        guard let context = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return ""
        }
        context.setFillColor(.white)
        context.fill(CGRect(origin: .zero, size: size))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        image.unlockFocus()

        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let cgImage = bitmap.cgImage else {
            return ""
        }

        // Run Vision text recognition.
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                guard error == nil,
                      let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: "")
                    return
                }

                let lines = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: "")
            }
        }
    }

    // MARK: – Paragraph Splitting

    /// Splits page text into paragraphs by detecting double-newlines or
    /// significant vertical whitespace patterns.
    private func splitIntoParagraphs(_ text: String) -> [String] {
        let cleaned = text.replacingOccurrences(of: "\r\n", with: "\n")
        // Split on double newlines or more.
        let components = cleaned.components(separatedBy: "\n\n")
        return components.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}
