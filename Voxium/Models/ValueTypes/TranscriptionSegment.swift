// TranscriptionSegment.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - TranscriptionSegment

/// A time-aligned segment of a speech-to-text transcription.
struct TranscriptionSegment: Codable, Hashable, Sendable {

    /// The transcribed text for this segment.
    var text: String

    /// The timestamp (in seconds) within the audio where this segment begins.
    var audioTimestamp: TimeInterval

    /// The duration (in seconds) of this segment.
    var duration: TimeInterval

    /// Confidence of the primary transcription, from 0.0 to 1.0.
    var confidence: Float

    /// Alternative transcriptions the recogniser considered.
    var alternatives: [String]

    init(
        text: String,
        audioTimestamp: TimeInterval,
        duration: TimeInterval,
        confidence: Float = 1.0,
        alternatives: [String] = []
    ) {
        self.text = text
        self.audioTimestamp = audioTimestamp
        self.duration = duration
        self.confidence = confidence
        self.alternatives = alternatives
    }
}
