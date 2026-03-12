// VoiceProfile.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Foundation
import SwiftData

// MARK: - VoiceProfile

/// A saved TTS voice configuration, wrapping an `AVSpeechSynthesisVoice`
/// identifier with customised rate, pitch, and volume settings.
@Model
final class VoiceProfile {

    // MARK: Identity

    @Attribute(.unique) var id: UUID
    var name: String

    // MARK: Voice Configuration

    /// The `AVSpeechSynthesisVoice.identifier` string.
    var voiceIdentifier: String

    /// Speech rate (0.0 – 1.0). Default is `AVSpeechUtteranceDefaultSpeechRate`.
    var rate: Float

    /// Pitch multiplier (0.5 – 2.0). Default is 1.0.
    var pitchMultiplier: Float

    /// Audio volume (0.0 – 1.0). Default is 1.0.
    var volume: Float

    /// Whether this profile is the system-wide default.
    var isDefault: Bool

    // MARK: Init

    init(
        id: UUID = UUID(),
        name: String = "Default",
        voiceIdentifier: String = "",
        rate: Float = AVSpeechUtteranceDefaultSpeechRate,
        pitchMultiplier: Float = 1.0,
        volume: Float = 1.0,
        isDefault: Bool = false
    ) {
        self.id = id
        self.name = name
        self.voiceIdentifier = voiceIdentifier
        self.rate = rate
        self.pitchMultiplier = pitchMultiplier
        self.volume = volume
        self.isDefault = isDefault
    }

    // MARK: Convenience

    /// Resolve the `AVSpeechSynthesisVoice` from the stored identifier.
    /// Returns `nil` if the voice is no longer available on this system.
    var voice: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice(identifier: voiceIdentifier)
    }
}
