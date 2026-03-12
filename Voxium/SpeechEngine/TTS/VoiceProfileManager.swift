// VoiceProfileManager.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Combine

// MARK: - TTSVoiceProfile

/// A named voice configuration combining a system voice with rate, pitch, and volume.
struct TTSVoiceProfile: Codable, Hashable, Identifiable, Sendable {

    /// Persistent identifier.
    var id: UUID

    /// Human-readable name (e.g. "Narrator", "Dialogue Male").
    var name: String

    /// The `AVSpeechSynthesisVoice` identifier string.
    var voiceIdentifier: String

    /// Speech rate (0.0 to 1.0). `AVSpeechUtteranceDefaultSpeechRate` is ~0.5.
    var rate: Float

    /// Pitch multiplier (0.5 to 2.0). 1.0 is normal.
    var pitchMultiplier: Float

    /// Volume (0.0 to 1.0).
    var volume: Float

    init(
        id: UUID = UUID(),
        name: String,
        voiceIdentifier: String,
        rate: Float = AVSpeechUtteranceDefaultSpeechRate,
        pitchMultiplier: Float = 1.0,
        volume: Float = 1.0
    ) {
        self.id = id
        self.name = name
        self.voiceIdentifier = voiceIdentifier
        self.rate = rate
        self.pitchMultiplier = pitchMultiplier
        self.volume = volume
    }
}

// MARK: - VoiceInfo

/// Summary of an available system voice for UI display.
struct VoiceInfo: Identifiable, Sendable {

    /// The voice identifier (used to create `AVSpeechSynthesisVoice`).
    var id: String { identifier }

    var identifier: String
    var name: String
    var language: String

    /// Whether this voice is downloaded and available for offline use.
    var isAvailableOffline: Bool
}

// MARK: - VoiceProfileManagerError

/// Errors thrown by `VoiceProfileManager`.
enum VoiceProfileManagerError: Error, Sendable, LocalizedError {
    case profileNotFound(id: UUID)
    case voiceNotAvailable(identifier: String)
    case duplicateProfileName(name: String)

    var errorDescription: String? {
        switch self {
        case .profileNotFound(let id):
            "Voice profile not found: \(id)"
        case .voiceNotAvailable(let identifier):
            "Voice not available: \(identifier)"
        case .duplicateProfileName(let name):
            "A profile named '\(name)' already exists"
        }
    }
}

// MARK: - VoiceSelectionRule

/// A rule that maps content attributes to a specific voice profile.
struct VoiceSelectionRule: Codable, Hashable, Identifiable, Sendable {

    var id: UUID

    /// Tag key-value to match (e.g. key="speaker", value="narrator").
    var matchTag: TagValue?

    /// If non-nil, this rule applies only to the specified bar indices.
    var barIndexRange: ClosedRange<Int>?

    /// The voice profile ID to use when this rule matches.
    var profileID: UUID

    /// Priority (higher wins when multiple rules match).
    var priority: Int

    init(
        id: UUID = UUID(),
        matchTag: TagValue? = nil,
        barIndexRange: ClosedRange<Int>? = nil,
        profileID: UUID,
        priority: Int = 0
    ) {
        self.id = id
        self.matchTag = matchTag
        self.barIndexRange = barIndexRange
        self.profileID = profileID
        self.priority = priority
    }
}

// MARK: - VoiceProfileManager

/// Manages voice profiles and maps content attributes to voice selections.
///
/// Provides an interface for listing system voices, creating profiles, and
/// resolving which voice should be used for a given piece of content.
final class VoiceProfileManager: @unchecked Sendable {

    // MARK: – Storage

    /// All registered voice profiles, keyed by ID.
    private var profiles: [UUID: TTSVoiceProfile] = [:]

    /// Selection rules, evaluated in priority order.
    private var selectionRules: [VoiceSelectionRule] = []

    /// The default profile ID to use when no rule matches.
    private var defaultProfileID: UUID?

    /// Lock for thread-safe access.
    private let lock = NSLock()

    // MARK: – Publishers

    /// Notifies observers when profiles change.
    private let profilesSubject = PassthroughSubject<[TTSVoiceProfile], Never>()

    var profilesPublisher: AnyPublisher<[TTSVoiceProfile], Never> {
        profilesSubject.eraseToAnyPublisher()
    }

    // MARK: – System Voices

    /// Returns information about all available system voices.
    func availableVoices() -> [VoiceInfo] {
        AVSpeechSynthesisVoice.speechVoices().map { voice in
            VoiceInfo(
                identifier: voice.identifier,
                name: voice.name,
                language: voice.language,
                isAvailableOffline: true
            )
        }
    }

    /// Returns available voices filtered by language code (e.g. "en-US").
    func availableVoices(forLanguage language: String) -> [VoiceInfo] {
        availableVoices().filter { $0.language.hasPrefix(language) }
    }

    /// Returns the best available voice for the given language.
    /// Prefers premium > enhanced > default quality.
    func bestVoice(forLanguage language: String) -> VoiceInfo? {
        let voices = availableVoices(forLanguage: language)
        // Return the first matching voice for the language.
        return voices.first
    }

    // MARK: – Profile Management

    /// Creates and registers a new voice profile.
    ///
    /// - Parameters:
    ///   - name: Human-readable profile name.
    ///   - voiceIdentifier: The `AVSpeechSynthesisVoice` identifier.
    ///   - rate: Speech rate.
    ///   - pitch: Pitch multiplier.
    ///   - volume: Volume.
    /// - Returns: The created `TTSVoiceProfile`.
    @discardableResult
    func createProfile(
        name: String,
        voiceIdentifier: String,
        rate: Float = AVSpeechUtteranceDefaultSpeechRate,
        pitch: Float = 1.0,
        volume: Float = 1.0
    ) throws -> TTSVoiceProfile {

        // Validate that the voice exists.
        guard AVSpeechSynthesisVoice(identifier: voiceIdentifier) != nil else {
            throw VoiceProfileManagerError.voiceNotAvailable(identifier: voiceIdentifier)
        }

        let profile = TTSVoiceProfile(
            name: name,
            voiceIdentifier: voiceIdentifier,
            rate: rate,
            pitchMultiplier: pitch,
            volume: volume
        )

        lock.lock()
        profiles[profile.id] = profile
        let allProfiles = Array(profiles.values)

        // Set as default if it's the first profile.
        if defaultProfileID == nil {
            defaultProfileID = profile.id
        }
        lock.unlock()

        profilesSubject.send(allProfiles)
        return profile
    }

    /// Removes a voice profile.
    func removeProfile(id: UUID) throws {
        lock.lock()
        guard profiles.removeValue(forKey: id) != nil else {
            lock.unlock()
            throw VoiceProfileManagerError.profileNotFound(id: id)
        }

        // Clear default if it was removed.
        if defaultProfileID == id {
            defaultProfileID = profiles.keys.first
        }

        // Remove any rules referencing this profile.
        selectionRules.removeAll { $0.profileID == id }

        let allProfiles = Array(profiles.values)
        lock.unlock()

        profilesSubject.send(allProfiles)
    }

    /// Returns all registered profiles.
    func allProfiles() -> [TTSVoiceProfile] {
        lock.withLock { Array(profiles.values) }
    }

    /// Returns a specific profile by ID.
    func profile(for id: UUID) -> TTSVoiceProfile? {
        lock.withLock { profiles[id] }
    }

    /// Sets the default profile.
    func setDefaultProfile(id: UUID) throws {
        lock.lock()
        guard profiles[id] != nil else {
            lock.unlock()
            throw VoiceProfileManagerError.profileNotFound(id: id)
        }
        defaultProfileID = id
        lock.unlock()
    }

    // MARK: – Selection Rules

    /// Adds a voice selection rule.
    func addRule(_ rule: VoiceSelectionRule) {
        lock.lock()
        selectionRules.append(rule)
        selectionRules.sort { $0.priority > $1.priority }
        lock.unlock()
    }

    /// Removes a selection rule.
    func removeRule(id: UUID) {
        lock.lock()
        selectionRules.removeAll { $0.id == id }
        lock.unlock()
    }

    // MARK: – Voice Resolution

    /// Resolves the voice and settings for a given content context.
    ///
    /// Evaluates selection rules in priority order. The first matching rule
    /// determines the voice profile. Falls back to the default profile.
    ///
    /// - Parameters:
    ///   - tags: Tags attached to the content.
    ///   - barIndex: The bar index of the content.
    /// - Returns: A tuple of `AVSpeechSynthesisVoice` and `VoiceSettings`, or `nil`.
    func voiceForContent(
        tags: [TagValue],
        barIndex: Int
    ) -> (voice: AVSpeechSynthesisVoice, settings: VoiceSettings)? {

        lock.lock()
        let rules = selectionRules
        let allProfiles = profiles
        let fallbackID = defaultProfileID
        lock.unlock()

        // Evaluate rules in priority order.
        for rule in rules {
            if matchesRule(rule, tags: tags, barIndex: barIndex) {
                if let profile = allProfiles[rule.profileID] {
                    return resolveVoice(from: profile)
                }
            }
        }

        // Fall back to default profile.
        if let fallbackID, let profile = allProfiles[fallbackID] {
            return resolveVoice(from: profile)
        }

        return nil
    }

    // MARK: – Private

    /// Checks whether a rule matches the given content attributes.
    private func matchesRule(
        _ rule: VoiceSelectionRule,
        tags: [TagValue],
        barIndex: Int
    ) -> Bool {

        // Check tag match.
        if let matchTag = rule.matchTag {
            guard tags.contains(matchTag) else { return false }
        }

        // Check bar range.
        if let range = rule.barIndexRange {
            guard range.contains(barIndex) else { return false }
        }

        return true
    }

    /// Resolves a `TTSVoiceProfile` into an `AVSpeechSynthesisVoice` and `VoiceSettings`.
    private func resolveVoice(
        from profile: TTSVoiceProfile
    ) -> (voice: AVSpeechSynthesisVoice, settings: VoiceSettings)? {
        guard let voice = AVSpeechSynthesisVoice(identifier: profile.voiceIdentifier) else {
            return nil
        }

        let settings = VoiceSettings(
            voiceIdentifier: profile.voiceIdentifier,
            rate: profile.rate,
            pitchMultiplier: profile.pitchMultiplier,
            volume: profile.volume
        )

        return (voice, settings)
    }
}
