// DocumentFormat.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import UniformTypeIdentifiers

// MARK: - DocumentFormat

/// Supported document formats for import into Voxium.
enum DocumentFormat: String, Codable, CaseIterable, Sendable {
    case pdf
    case docx
    case markdown
    case rtf
    case plainText

    /// The conventional file extension for this format.
    var fileExtension: String {
        switch self {
        case .pdf:       return "pdf"
        case .docx:      return "docx"
        case .markdown:  return "md"
        case .rtf:       return "rtf"
        case .plainText: return "txt"
        }
    }

    /// The Uniform Type Identifier for this format.
    var utType: UTType {
        switch self {
        case .pdf:       return .pdf
        case .docx:      return UTType("org.openxmlformats.wordprocessingml.document") ?? .data
        case .markdown:  return UTType("net.daringfireball.markdown") ?? .plainText
        case .rtf:       return .rtf
        case .plainText: return .plainText
        }
    }

    /// A human-readable display name.
    var displayName: String {
        switch self {
        case .pdf:       return "PDF"
        case .docx:      return "Word Document"
        case .markdown:  return "Markdown"
        case .rtf:       return "Rich Text"
        case .plainText: return "Plain Text"
        }
    }
}
