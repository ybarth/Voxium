// IngestionChannel.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - IngestionChannel

/// Describes how an Ingot was captured / ingested into Voxium.
enum IngestionChannel: String, Codable, CaseIterable, Sendable {

    /// Text copied from the system clipboard.
    case clipboard

    /// Captured via the quick-capture hotkey / overlay.
    case quickCapture

    /// Extracted from the screen via OCR.
    case screenOCR

    /// Transcribed from live dictation.
    case dictation

    /// Imported from a document file (PDF, DOCX, etc.).
    case documentImport

    /// A human-readable display name.
    var displayName: String {
        switch self {
        case .clipboard:       return "Clipboard"
        case .quickCapture:    return "Quick Capture"
        case .screenOCR:       return "Screen OCR"
        case .dictation:       return "Dictation"
        case .documentImport:  return "Document Import"
        }
    }
}
