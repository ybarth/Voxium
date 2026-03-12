// ScreenTextFinder.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import CoreGraphics
import Foundation
import os

// MARK: - ScreenTextMatchSource

/// How the text match was found.
enum ScreenTextMatchSource: Sendable {
    /// Found via the Accessibility hierarchy.
    case accessibility
    /// Found via OCR on a screen capture.
    case ocr
}

// MARK: - ScreenTextMatch

/// A text match found on screen, with its screen coordinates and discovery method.
struct ScreenTextMatch: Sendable, Identifiable {

    let id = UUID()

    /// The matched text.
    let text: String

    /// The screen rectangle where the text appears.
    let screenRect: CGRect

    /// How this match was found.
    let source: ScreenTextMatchSource

    /// Confidence score (1.0 for AX matches, variable for OCR).
    let confidence: Float
}

// MARK: - ScreenTextFinder

/// Combines `AXTextDetector` (primary) with `OCRService` (fallback) to find
/// text on screen and return screen coordinates.
@MainActor
final class ScreenTextFinder {

    // MARK: – Cache

    /// Cached results keyed by search text.
    private struct CacheEntry {
        let results: [ScreenTextMatch]
        let timestamp: Date
    }

    /// Cache TTL in seconds.
    private let cacheTTL: TimeInterval = 2.0

    /// In-memory results cache.
    private var cache: [String: CacheEntry] = [:]

    /// Maximum cache entries before eviction.
    private let maxCacheEntries = 50

    private let logger = Logger(subsystem: "com.voxium.app", category: "ScreenTextFinder")

    // MARK: – Init

    init() {}

    // MARK: – Public API

    /// Find text on screen using Accessibility first, falling back to OCR.
    /// - Parameter text: The text to search for.
    /// - Returns: An array of `ScreenTextMatch` with screen coordinates.
    func find(text: String) async -> [ScreenTextMatch] {
        // Check cache first.
        if let cached = cache[text], Date().timeIntervalSince(cached.timestamp) < cacheTTL {
            logger.debug("Cache hit for \"\(text)\" (\(cached.results.count) matches)")
            return cached.results
        }

        var matches: [ScreenTextMatch] = []

        // Primary: Accessibility hierarchy.
        do {
            let axMatches = try AXTextDetector.find(searchText: text)
            matches.append(contentsOf: axMatches.map { match in
                ScreenTextMatch(
                    text: match.text,
                    screenRect: match.screenRect,
                    source: .accessibility,
                    confidence: 1.0
                )
            })
        } catch {
            logger.debug("AXTextDetector failed, falling back to OCR: \(error.localizedDescription)")
        }

        // Fallback: OCR if AX found nothing.
        if matches.isEmpty {
            matches = await ocrFallback(searchText: text)
        }

        // Update cache.
        evictStaleCacheEntries()
        cache[text] = CacheEntry(results: matches, timestamp: Date())

        logger.debug("ScreenTextFinder: \(matches.count) match(es) for \"\(text)\"")
        return matches
    }

    /// Clear the results cache.
    func clearCache() {
        cache.removeAll()
    }

    // MARK: – OCR Fallback

    /// Captures the screen and runs OCR to find the search text.
    private func ocrFallback(searchText: String) async -> [ScreenTextMatch] {
        // Capture the main screen.
        guard let cgImage = try? await ScreenCaptureService.capture(region: .fullScreen()) else {
            logger.debug("OCR fallback: screen capture failed.")
            return []
        }

        guard let blocks = try? OCRService.recognizeText(in: cgImage, level: .fast) else {
            logger.debug("OCR fallback: text recognition failed.")
            return []
        }

        let imageWidth = cgImage.width
        let imageHeight = cgImage.height
        let lowercaseSearch = searchText.lowercased()

        var matches: [ScreenTextMatch] = []

        for block in blocks {
            guard block.text.lowercased().contains(lowercaseSearch) else { continue }

            // Convert normalised bounding box to screen coordinates.
            let pixelRect = OCRService.pixelRect(
                for: block.boundingBox,
                imageWidth: imageWidth,
                imageHeight: imageHeight
            )

            // Convert from image coordinates (origin top-left) to screen coordinates.
            // CGWindowListCreateImage returns coordinates matching the display.
            let screenRect = convertImageRectToScreenRect(pixelRect, imageHeight: imageHeight)

            matches.append(ScreenTextMatch(
                text: block.text,
                screenRect: screenRect,
                source: .ocr,
                confidence: block.confidence
            ))
        }

        return matches
    }

    /// Converts a pixel rect from Vision (origin bottom-left) to screen coordinates
    /// (origin top-left, matching macOS display coordinates).
    private func convertImageRectToScreenRect(_ rect: CGRect, imageHeight: Int) -> CGRect {
        // Vision bounding boxes have origin at bottom-left.
        // Screen coordinates have origin at top-left.
        let flippedY = CGFloat(imageHeight) - rect.origin.y - rect.size.height
        return CGRect(x: rect.origin.x, y: flippedY, width: rect.width, height: rect.height)
    }

    // MARK: – Cache Management

    /// Removes cache entries older than the TTL.
    private func evictStaleCacheEntries() {
        let now = Date()
        cache = cache.filter { now.timeIntervalSince($0.value.timestamp) < cacheTTL }

        // Hard cap on entries.
        if cache.count > maxCacheEntries {
            let sorted = cache.sorted { $0.value.timestamp < $1.value.timestamp }
            let toRemove = sorted.prefix(cache.count - maxCacheEntries)
            for (key, _) in toRemove {
                cache.removeValue(forKey: key)
            }
        }
    }
}
