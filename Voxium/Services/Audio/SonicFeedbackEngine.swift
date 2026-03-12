// SonicFeedbackEngine.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Foundation
import os

// MARK: - SonicEvent

/// Semantic audio events that trigger feedback sounds.
enum SonicEvent: String, CaseIterable, Sendable {
    case ingotSelect
    case clipboardCapture
    case dictationStart
    case dictationStop
    case playbackStart
    case playbackPause
    case playbackComplete
    case dockSnap
    case permissionGranted
    case permissionDenied
    case error
    case apiConnected
    case apiDisconnected
}

// MARK: - SonicFeedbackEngine

/// Plays short audio feedback cues using AVAudioEngine with a pool of
/// pre-loaded buffers and multiple player nodes for overlapping sounds.
@MainActor
final class SonicFeedbackEngine: ObservableObject {

    // MARK: – Configuration

    /// Whether sound feedback is enabled.
    @Published var isEnabled: Bool = true {
        didSet {
            if !isEnabled { stopAll() }
        }
    }

    /// Master volume (0.0 to 1.0).
    @Published var volume: Float = 0.8 {
        didSet {
            for player in playerNodes {
                player.volume = volume
            }
        }
    }

    // MARK: – Audio Engine

    /// The core AVAudioEngine instance.
    private let engine = AVAudioEngine()

    /// Pool of player nodes for overlapping sounds.
    private var playerNodes: [AVAudioPlayerNode] = []

    /// Number of player nodes in the pool.
    private let playerPoolSize = 4

    /// Index of the next player to use (round-robin).
    private var nextPlayerIndex = 0

    /// Sound bank that maps events to buffers.
    private let soundBank = SoundBank()

    /// Whether the engine has been warmed up.
    private var isWarmedUp = false

    private let logger = Logger(subsystem: "com.voxium.app", category: "SonicFeedbackEngine")

    // MARK: – Init

    init() {
        setupEngine()
    }

    // MARK: – Public API

    /// Pre-warm the audio engine so the first sound plays without latency.
    /// Call this during app launch.
    func prewarm() {
        guard !isWarmedUp else { return }

        do {
            try engine.start()
            isWarmedUp = true
            logger.info("Audio engine pre-warmed successfully.")
        } catch {
            logger.error("Failed to pre-warm audio engine: \(error.localizedDescription)")
        }
    }

    /// Play the feedback sound for the given event.
    /// - Parameter event: The semantic event to sonify.
    func play(event: SonicEvent) {
        guard isEnabled else { return }

        // Ensure engine is running.
        if !engine.isRunning {
            prewarm()
        }

        guard engine.isRunning else {
            logger.warning("Audio engine not running; cannot play \(event.rawValue).")
            return
        }

        guard let buffer = soundBank.buffer(for: event) else {
            logger.debug("No audio buffer for event \(event.rawValue); playing system fallback.")
            playSystemFallback(for: event)
            return
        }

        let player = nextPlayer()

        // Stop any currently playing sound on this node.
        if player.isPlaying {
            player.stop()
        }

        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.volume = volume
        player.play()

        logger.debug("Playing feedback: \(event.rawValue)")
    }

    /// Stop all currently playing sounds.
    func stopAll() {
        for player in playerNodes {
            if player.isPlaying {
                player.stop()
            }
        }
    }

    /// Tear down the audio engine.
    func teardown() {
        stopAll()
        engine.stop()
        isWarmedUp = false
        logger.info("Audio engine torn down.")
    }

    // MARK: – Private Setup

    /// Configures the AVAudioEngine with a pool of player nodes.
    private func setupEngine() {
        let mainMixer = engine.mainMixerNode

        for _ in 0..<playerPoolSize {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: mainMixer, format: nil)
            playerNodes.append(player)
        }

        // Prepare the engine (does not start it).
        engine.prepare()
    }

    /// Returns the next available player node (round-robin).
    private func nextPlayer() -> AVAudioPlayerNode {
        let player = playerNodes[nextPlayerIndex]
        nextPlayerIndex = (nextPlayerIndex + 1) % playerPoolSize
        return player
    }

    // MARK: – System Sound Fallback

    /// Plays a system sound as a fallback when custom sounds are not available.
    private func playSystemFallback(for event: SonicEvent) {
        let soundID: SystemSoundID

        switch event {
        case .ingotSelect, .clipboardCapture:
            soundID = 1104  // Tink
        case .dictationStart:
            soundID = 1113  // Begin recording
        case .dictationStop:
            soundID = 1114  // End recording
        case .playbackStart, .playbackPause:
            soundID = 1105  // Pop
        case .playbackComplete:
            soundID = 1025  // Done notification
        case .dockSnap:
            soundID = 1104  // Tink
        case .permissionGranted, .apiConnected:
            soundID = 1025  // Positive notification
        case .permissionDenied, .error, .apiDisconnected:
            soundID = 1006  // Alert / error
        }

        AudioServicesPlaySystemSound(soundID)
    }

    /// Call this to explicitly stop the audio engine before deallocation.
    func shutdown() {
        engine.stop()
    }
}
