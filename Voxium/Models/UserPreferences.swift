// UserPreferences.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - UserPreferences

/// A singleton-style model that stores the user's application-wide preferences.
/// Only one instance should exist in the data store at any time.
@Model
final class UserPreferences {

    // MARK: Identity

    @Attribute(.unique) var id: UUID

    // MARK: TTS Defaults

    /// Default speech speed (0.0 – 1.0).
    var defaultSpeed: Float

    /// The UUID of the default `VoiceProfile`, if one is set.
    var defaultVoiceProfileID: UUID?

    // MARK: Capture Behaviour

    /// Automatically capture clipboard changes.
    var autoCapture: Bool

    /// Automatically paste synthesised results back to the clipboard.
    var autoPaste: Bool

    // MARK: UI

    /// Where the Voxium dock overlay sits on screen.
    var dockPositionRawValue: String

    /// Serialised hotkey bindings mapping action names to `KeyCombo` values.
    @Attribute(.transformable(by: HotkeyBindingsTransformer.self))
    var hotkeyBindings: [String: KeyCombo]

    // MARK: Feedback

    /// Whether sonic (audio) feedback is enabled for actions.
    var sonicFeedbackEnabled: Bool

    /// Whether the floating overlay UI is visible.
    var overlayEnabled: Bool

    /// Whether bar transitions are announced during TTS playback.
    var barAnnouncementsEnabled: Bool

    // MARK: Init

    init(
        id: UUID = UUID(),
        defaultSpeed: Float = 0.5,
        defaultVoiceProfileID: UUID? = nil,
        autoCapture: Bool = true,
        autoPaste: Bool = false,
        dockPosition: DockPosition = .right,
        hotkeyBindings: [String: KeyCombo] = [:],
        sonicFeedbackEnabled: Bool = true,
        overlayEnabled: Bool = true,
        barAnnouncementsEnabled: Bool = false
    ) {
        self.id = id
        self.defaultSpeed = defaultSpeed
        self.defaultVoiceProfileID = defaultVoiceProfileID
        self.autoCapture = autoCapture
        self.autoPaste = autoPaste
        self.dockPositionRawValue = dockPosition.rawValue
        self.hotkeyBindings = hotkeyBindings
        self.sonicFeedbackEnabled = sonicFeedbackEnabled
        self.overlayEnabled = overlayEnabled
        self.barAnnouncementsEnabled = barAnnouncementsEnabled
    }

    // MARK: Computed Properties

    /// The dock position as a typed enum.
    var dockPosition: DockPosition {
        get { DockPosition(rawValue: dockPositionRawValue) ?? .right }
        set { dockPositionRawValue = newValue.rawValue }
    }
}

// MARK: - Value Transformer

/// Transforms `[String: KeyCombo]` to/from `Data` for SwiftData storage.
final class HotkeyBindingsTransformer: ValueTransformer, @unchecked Sendable {
    override class func transformedValueClass() -> AnyClass { NSData.self }
    override class func allowsReverseTransformation() -> Bool { true }

    override func transformedValue(_ value: Any?) -> Any? {
        guard let bindings = value as? [String: KeyCombo] else { return nil }
        return try? JSONEncoder().encode(bindings)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let data = value as? Data else { return nil }
        return try? JSONDecoder().decode([String: KeyCombo].self, from: data)
    }

    static let name = NSValueTransformerName("HotkeyBindingsTransformer")

    static func register() {
        ValueTransformer.setValueTransformer(
            HotkeyBindingsTransformer(),
            forName: name
        )
    }
}
