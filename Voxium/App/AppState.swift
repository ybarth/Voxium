// AppState.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import Combine

// MARK: - InterfaceMode

/// Determines which UI surfaces are visible.
enum InterfaceMode: String, CaseIterable, Sendable {
    case menuBarOnly
    case dockOnly
    case both
}

// MARK: - AppState

/// Central, observable state shared across every Voxium UI surface.
@MainActor
final class AppState: ObservableObject {

    // MARK: – Recording & Playback

    @Published var isRecording: Bool = false
    @Published var isPlaying: Bool = false
    @Published var playbackPosition: TimeInterval = 0

    // MARK: – Current Context

    /// UUID of the Ingot the user is currently viewing / editing.
    @Published var currentIngotID: UUID? = nil

    /// The active organisational channel name.
    @Published var activeChannel: String = "default"

    // MARK: – Interface

    @Published var isDockVisible: Bool = false
    @Published var interfaceMode: InterfaceMode = .both

    // MARK: – Subsystem References (Phase 2+)
    // These will be replaced with concrete protocol types as subsystems land.

    /// Clipboard monitoring service.
    var clipboardMonitor: (any Sendable)? = nil

    /// Global hotkey manager.
    var hotkeyManager: (any Sendable)? = nil

    /// Speech-to-text / text-to-speech engine.
    var speechEngine: (any Sendable)? = nil

    /// Audio recording & playback service.
    var audioService: (any Sendable)? = nil

    /// Screen capture service.
    var screenCaptureService: (any Sendable)? = nil

    // MARK: – Actions

    /// Toggles the floating dock panel visibility.
    func toggleDock() {
        isDockVisible.toggle()
    }

    /// Toggles between playing and pausing the current ingot.
    func togglePlayback() {
        if isPlaying {
            isPlaying = false
            // Pause logic will live in AudioService (Phase 2).
        } else {
            guard currentIngotID != nil else { return }
            isPlaying = true
            // Play logic will live in AudioService (Phase 2).
        }
    }

    /// Begins a dictation / voice-capture session.
    func startDictation() {
        guard !isRecording else { return }
        isRecording = true
        // Wire to SpeechEngine in Phase 2.
    }

    /// Ends the current dictation session and finalises the ingot.
    func stopDictation() {
        guard isRecording else { return }
        isRecording = false
        // Wire to SpeechEngine in Phase 2.
    }
}
