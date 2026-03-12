// AnnotationType.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - AnnotationType

/// The kind of annotation attached to an Ingot or Bar.
enum AnnotationType: String, Codable, CaseIterable, Sendable {

    /// A question or query about the annotated content.
    case question

    /// A general comment or observation.
    case comment

    /// An instruction or directive for TTS playback behaviour.
    case instruction

    /// A human-readable display name.
    var displayName: String {
        switch self {
        case .question:    return "Question"
        case .comment:     return "Comment"
        case .instruction: return "Instruction"
        }
    }

    /// The SF Symbol name for this annotation type.
    var iconName: String {
        switch self {
        case .question:    return "questionmark.circle"
        case .comment:     return "text.bubble"
        case .instruction: return "list.bullet.rectangle"
        }
    }
}
