// AudioRecording.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - AudioRecording

/// Represents an audio recording linked to an Ingot, typically from dictation.
/// Stores the file path and time-aligned transcription segments.
@Model
final class AudioRecording {

    // MARK: Identity & Timestamps

    @Attribute(.unique) var id: UUID
    var createdAt: Date

    // MARK: Audio File

    /// The file path (relative or absolute) to the audio file on disk.
    var fileURL: String

    /// The total duration of the recording in seconds.
    var duration: TimeInterval

    // MARK: Transcription

    /// Time-aligned transcription segments produced by the STT engine.
    @Attribute(.transformable(by: TranscriptionSegmentArrayTransformer.self))
    var transcriptionSegments: [TranscriptionSegment]

    // MARK: Relationships

    /// The Ingot that owns this recording.
    @Relationship(inverse: \Ingot.audioRecording)
    var ingot: Ingot?

    // MARK: Init

    init(
        id: UUID = UUID(),
        fileURL: String = "",
        duration: TimeInterval = 0,
        transcriptionSegments: [TranscriptionSegment] = []
    ) {
        self.id = id
        self.createdAt = Date()
        self.fileURL = fileURL
        self.duration = duration
        self.transcriptionSegments = transcriptionSegments
    }
}

// MARK: - Value Transformer

/// Transforms `[TranscriptionSegment]` to/from `Data` for SwiftData storage.
final class TranscriptionSegmentArrayTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let segments = value as? [TranscriptionSegment] else { return nil }
        return try? JSONEncoder().encode(segments)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([TranscriptionSegment].self, from: data)
    }

    static let name = NSValueTransformerName("TranscriptionSegmentArrayTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            TranscriptionSegmentArrayTransformer(),
            forName: name
        )
    }
}
