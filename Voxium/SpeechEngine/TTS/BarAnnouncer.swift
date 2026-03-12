// BarAnnouncer.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation

// MARK: - AnnouncementPosition

/// When to announce a bar number relative to its content.
enum AnnouncementPosition: String, Codable, Sendable, CaseIterable {
    case beforeContent
    case afterContent
    case both
}

// MARK: - AnnouncementConfig

/// Configuration for bar and entry transition announcements.
struct AnnouncementConfig: Codable, Sendable {

    /// Whether bar number announcements are enabled.
    var announceBarNumbers: Bool

    /// When to announce bar numbers relative to bar content.
    var barAnnouncementPosition: AnnouncementPosition

    /// Whether to announce ingot string entry transitions.
    var announceEntryTransitions: Bool

    /// Template for bar announcements. `{bar}` is replaced with the bar number.
    var barTemplate: String

    /// Template for entry transitions. `{entry}` = entry number, `{name}` = entry name.
    var entryTemplate: String

    /// Pause duration (seconds) to insert after an announcement utterance.
    var pauseAfterAnnouncement: TimeInterval

    /// Voice settings to use for announcements (distinct from content voice).
    var voiceSettings: VoiceSettings?

    init(
        announceBarNumbers: Bool = true,
        barAnnouncementPosition: AnnouncementPosition = .beforeContent,
        announceEntryTransitions: Bool = true,
        barTemplate: String = "Bar {bar}.",
        entryTemplate: String = "String entry {entry}: {name}.",
        pauseAfterAnnouncement: TimeInterval = 0.3,
        voiceSettings: VoiceSettings? = nil
    ) {
        self.announceBarNumbers = announceBarNumbers
        self.barAnnouncementPosition = barAnnouncementPosition
        self.announceEntryTransitions = announceEntryTransitions
        self.barTemplate = barTemplate
        self.entryTemplate = entryTemplate
        self.pauseAfterAnnouncement = pauseAfterAnnouncement
        self.voiceSettings = voiceSettings
    }

    /// Default configuration with all announcements enabled.
    static let `default` = AnnouncementConfig()

    /// Silent configuration with all announcements disabled.
    static let silent = AnnouncementConfig(
        announceBarNumbers: false,
        announceEntryTransitions: false
    )
}

// MARK: - AnnotatedUtterance

/// An utterance paired with metadata about its role in the sequence.
struct AnnotatedUtterance: Sendable {

    /// The type of this utterance in the playback sequence.
    enum Kind: Sendable {
        case barAnnouncement(barIndex: Int)
        case entryTransition(entryIndex: Int, entryName: String)
        case content(barIndex: Int)
        case pause(duration: TimeInterval)
    }

    /// What this utterance represents.
    var kind: Kind

    /// The text to speak (empty for pauses).
    var text: String

    /// Character offset within the full text sequence (for boundary tracking).
    var characterOffset: Int

    /// Voice settings for this utterance.
    var voiceSettings: VoiceSettings
}

// MARK: - BarContentItem

/// A bar's content text for the announcer to interleave with announcements.
struct BarContentItem: Sendable {

    /// The bar's index (0-based).
    var barIndex: Int

    /// The text content of the bar.
    var text: String

    /// Character offset within the source text.
    var characterOffset: Int

    /// Voice settings for this bar's content.
    var voiceSettings: VoiceSettings

    /// Optional entry index if this bar belongs to an ingot string entry.
    var entryIndex: Int?

    /// Optional entry name for transition announcements.
    var entryName: String?
}

// MARK: - BarAnnouncer

/// Generates announcement utterances to interleave with content utterances.
///
/// Supports SSML-based bar number announcements and ingot string entry
/// transition announcements. Configurable via `AnnouncementConfig`.
enum BarAnnouncer {

    // MARK: – Public API

    /// Generates a sequence of annotated utterances from bar content items,
    /// interleaving announcements based on the configuration.
    ///
    /// - Parameters:
    ///   - bars: The content bars to announce and speak.
    ///   - config: The announcement configuration.
    /// - Returns: An ordered array of `AnnotatedUtterance` ready for rendering.
    static func generateSequence(
        bars: [BarContentItem],
        config: AnnouncementConfig
    ) -> [AnnotatedUtterance] {
        var result: [AnnotatedUtterance] = []
        var lastEntryIndex: Int?
        let announcementVoice = config.voiceSettings ?? VoiceSettings()

        for bar in bars {

            // Entry transition announcement (when the ingot string entry changes).
            if config.announceEntryTransitions,
               let entryIndex = bar.entryIndex,
               entryIndex != lastEntryIndex {

                let entryText = config.entryTemplate
                    .replacingOccurrences(of: "{entry}", with: "\(entryIndex + 1)")
                    .replacingOccurrences(of: "{name}", with: bar.entryName ?? "Untitled")

                result.append(AnnotatedUtterance(
                    kind: .entryTransition(entryIndex: entryIndex, entryName: bar.entryName ?? ""),
                    text: entryText,
                    characterOffset: bar.characterOffset,
                    voiceSettings: announcementVoice
                ))

                // Pause after entry announcement.
                if config.pauseAfterAnnouncement > 0 {
                    result.append(AnnotatedUtterance(
                        kind: .pause(duration: config.pauseAfterAnnouncement),
                        text: "",
                        characterOffset: bar.characterOffset,
                        voiceSettings: announcementVoice
                    ))
                }

                lastEntryIndex = entryIndex
            }

            // Bar announcement before content.
            if config.announceBarNumbers,
               (config.barAnnouncementPosition == .beforeContent
                || config.barAnnouncementPosition == .both) {

                let barText = config.barTemplate
                    .replacingOccurrences(of: "{bar}", with: "\(bar.barIndex + 1)")

                result.append(AnnotatedUtterance(
                    kind: .barAnnouncement(barIndex: bar.barIndex),
                    text: barText,
                    characterOffset: bar.characterOffset,
                    voiceSettings: announcementVoice
                ))

                if config.pauseAfterAnnouncement > 0 {
                    result.append(AnnotatedUtterance(
                        kind: .pause(duration: config.pauseAfterAnnouncement),
                        text: "",
                        characterOffset: bar.characterOffset,
                        voiceSettings: announcementVoice
                    ))
                }
            }

            // The content utterance itself.
            result.append(AnnotatedUtterance(
                kind: .content(barIndex: bar.barIndex),
                text: bar.text,
                characterOffset: bar.characterOffset,
                voiceSettings: bar.voiceSettings
            ))

            // Bar announcement after content.
            if config.announceBarNumbers,
               (config.barAnnouncementPosition == .afterContent
                || config.barAnnouncementPosition == .both) {

                if config.pauseAfterAnnouncement > 0 {
                    result.append(AnnotatedUtterance(
                        kind: .pause(duration: config.pauseAfterAnnouncement),
                        text: "",
                        characterOffset: bar.characterOffset,
                        voiceSettings: announcementVoice
                    ))
                }

                let barText = config.barTemplate
                    .replacingOccurrences(of: "{bar}", with: "\(bar.barIndex + 1)")

                result.append(AnnotatedUtterance(
                    kind: .barAnnouncement(barIndex: bar.barIndex),
                    text: barText,
                    characterOffset: bar.characterOffset,
                    voiceSettings: announcementVoice
                ))
            }
        }

        return result
    }

    /// Generates SSML for a bar number announcement.
    ///
    /// - Parameters:
    ///   - barIndex: The 0-based bar index.
    ///   - config: Announcement configuration.
    /// - Returns: SSML string for the announcement.
    static func generateBarSSML(barIndex: Int, config: AnnouncementConfig) -> String {
        let barNumber = barIndex + 1
        let text = config.barTemplate
            .replacingOccurrences(of: "{bar}", with: "\(barNumber)")

        let pauseMs = Int(config.pauseAfterAnnouncement * 1000)

        return """
        <speak>
            <prosody rate="medium" pitch="low">
                \(escapeXML(text))
            </prosody>
            <break time="\(pauseMs)ms"/>
        </speak>
        """
    }

    /// Generates SSML for an ingot string entry transition.
    ///
    /// - Parameters:
    ///   - entryIndex: The 0-based entry index.
    ///   - entryName: The entry name.
    ///   - config: Announcement configuration.
    /// - Returns: SSML string for the transition announcement.
    static func generateEntryTransitionSSML(
        entryIndex: Int,
        entryName: String,
        config: AnnouncementConfig
    ) -> String {
        let text = config.entryTemplate
            .replacingOccurrences(of: "{entry}", with: "\(entryIndex + 1)")
            .replacingOccurrences(of: "{name}", with: entryName)

        let pauseMs = Int(config.pauseAfterAnnouncement * 1000)

        return """
        <speak>
            <prosody rate="medium" pitch="low">
                \(escapeXML(text))
            </prosody>
            <break time="\(pauseMs)ms"/>
        </speak>
        """
    }

    /// Generates a full SSML document for a bar with optional announcements.
    ///
    /// - Parameters:
    ///   - barIndex: The 0-based bar index.
    ///   - content: The bar's text content.
    ///   - config: Announcement configuration.
    /// - Returns: SSML string wrapping the announcement and content.
    static func generateBarWithAnnouncementSSML(
        barIndex: Int,
        content: String,
        config: AnnouncementConfig
    ) -> String {
        let barNumber = barIndex + 1
        let pauseMs = Int(config.pauseAfterAnnouncement * 1000)

        var ssml = "<speak>\n"

        // Pre-content announcement.
        if config.announceBarNumbers,
           config.barAnnouncementPosition == .beforeContent
            || config.barAnnouncementPosition == .both {

            let announcement = config.barTemplate
                .replacingOccurrences(of: "{bar}", with: "\(barNumber)")

            ssml += "    <prosody rate=\"medium\" pitch=\"low\">"
            ssml += escapeXML(announcement)
            ssml += "</prosody>\n"
            ssml += "    <break time=\"\(pauseMs)ms\"/>\n"
        }

        // Content.
        ssml += "    \(escapeXML(content))\n"

        // Post-content announcement.
        if config.announceBarNumbers,
           config.barAnnouncementPosition == .afterContent
            || config.barAnnouncementPosition == .both {

            ssml += "    <break time=\"\(pauseMs)ms\"/>\n"

            let announcement = config.barTemplate
                .replacingOccurrences(of: "{bar}", with: "\(barNumber)")

            ssml += "    <prosody rate=\"medium\" pitch=\"low\">"
            ssml += escapeXML(announcement)
            ssml += "</prosody>\n"
        }

        ssml += "</speak>"
        return ssml
    }

    // MARK: – SSML Helpers

    /// Escapes special XML characters in text for SSML embedding.
    private static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}
