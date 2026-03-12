// OCRService.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import CoreGraphics
import Foundation
import Vision
import os

// MARK: - RecognizedTextBlock

/// A single block of text recognized by the Vision framework, with its
/// bounding box in normalised image coordinates and confidence score.
struct RecognizedTextBlock: Sendable, Identifiable {

    let id = UUID()

    /// The recognised text content.
    let text: String

    /// Bounding box in normalised image coordinates (origin bottom-left,
    /// values 0..1). Use `VNImageRectForNormalizedRect` to convert to pixels.
    let boundingBox: CGRect

    /// The recogniser's confidence in this result, from 0.0 to 1.0.
    let confidence: Float
}

// MARK: - OCRRecognitionLevel

/// Maps to `VNRequestTextRecognitionLevel`.
enum OCRRecognitionLevel: Sendable {
    /// Faster but less accurate.
    case fast
    /// Slower but more accurate.
    case accurate
}

// MARK: - OCRError

enum OCRError: Error, Sendable, LocalizedError {
    case noTextFound
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .noTextFound:
            return "No text was found in the provided image."
        case .recognitionFailed(let message):
            return "OCR recognition failed: \(message)"
        }
    }
}

// MARK: - OCRService

/// Extracts text from images using the Vision framework's `VNRecognizeTextRequest`.
enum OCRService {

    private static let logger = Logger(subsystem: "com.voxium.app", category: "OCRService")

    // MARK: – Public API

    /// Recognise text in a CGImage.
    /// - Parameters:
    ///   - image: The source image.
    ///   - level: Recognition quality vs speed tradeoff.
    ///   - languages: BCP-47 language codes to prioritise (default: `["en-US"]`).
    ///   - minimumConfidence: Discard results below this confidence threshold.
    /// - Returns: An array of `RecognizedTextBlock` ordered by reading direction.
    /// - Throws: `OCRError` on failure.
    static func recognizeText(
        in image: CGImage,
        level: OCRRecognitionLevel = .accurate,
        languages: [String] = ["en-US"],
        minimumConfidence: Float = 0.0
    ) throws -> [RecognizedTextBlock] {

        var recognizedBlocks: [RecognizedTextBlock] = []
        var recognitionError: Error?

        let request = VNRecognizeTextRequest { request, error in
            if let error {
                recognitionError = error
                return
            }

            guard let observations = request.results as? [VNRecognizedTextObservation] else {
                return
            }

            for observation in observations {
                guard let topCandidate = observation.topCandidates(1).first else { continue }

                let block = RecognizedTextBlock(
                    text: topCandidate.string,
                    boundingBox: observation.boundingBox,
                    confidence: topCandidate.confidence
                )

                recognizedBlocks.append(block)
            }
        }

        // Configure recognition level.
        switch level {
        case .fast:
            request.recognitionLevel = .fast
        case .accurate:
            request.recognitionLevel = .accurate
        }

        request.recognitionLanguages = languages
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: image, options: [:])

        do {
            try handler.perform([request])
        } catch {
            logger.error("VNImageRequestHandler failed: \(error.localizedDescription)")
            throw OCRError.recognitionFailed(error.localizedDescription)
        }

        if let err = recognitionError {
            logger.error("VNRecognizeTextRequest failed: \(err.localizedDescription)")
            throw OCRError.recognitionFailed(err.localizedDescription)
        }

        // Filter by minimum confidence.
        let filtered = recognizedBlocks.filter { $0.confidence >= minimumConfidence }

        if filtered.isEmpty {
            throw OCRError.noTextFound
        }

        logger.debug("OCR recognized \(filtered.count) text block(s).")
        return filtered
    }

    /// Convenience: recognise all text in an image and return a single joined string.
    /// - Parameters:
    ///   - image: The source image.
    ///   - level: Recognition level.
    /// - Returns: All recognised text joined by newlines.
    static func recognizeAllText(
        in image: CGImage,
        level: OCRRecognitionLevel = .accurate
    ) throws -> String {
        let blocks = try recognizeText(in: image, level: level)
        return blocks.map(\.text).joined(separator: "\n")
    }

    /// Convert a normalised Vision bounding box to pixel coordinates
    /// within an image of the given size.
    static func pixelRect(
        for normalisedBox: CGRect,
        imageWidth: Int,
        imageHeight: Int
    ) -> CGRect {
        VNImageRectForNormalizedRect(
            normalisedBox,
            imageWidth,
            imageHeight
        )
    }
}
