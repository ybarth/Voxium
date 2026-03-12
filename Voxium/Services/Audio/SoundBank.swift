// SoundBank.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Foundation
import os

// MARK: - SoundBank

/// Maps `SonicEvent` values to audio file names, loads them from the
/// `Resources/Sounds/` bundle directory, and caches the resulting
/// `AVAudioPCMBuffer` instances for instant playback.
final class SoundBank: @unchecked Sendable {

    // MARK: – Types

    /// Supported audio file formats, in order of preference.
    private static let supportedExtensions = ["caf", "wav", "aiff", "m4a", "mp3"]

    // MARK: – State

    /// Cached buffers keyed by SonicEvent raw value.
    private var bufferCache: [String: AVAudioPCMBuffer] = [:]

    /// Tracks which events failed to load (to avoid repeated attempts).
    private var failedEvents: Set<String> = []

    /// Serial queue for thread-safe cache access.
    private let cacheQueue = DispatchQueue(label: "com.voxium.SoundBank.cache")

    private let logger = Logger(subsystem: "com.voxium.app", category: "SoundBank")

    // MARK: – File Name Mapping

    /// Maps each SonicEvent to its expected audio file name (without extension).
    private static let fileNames: [SonicEvent: String] = [
        .ingotSelect:       "ingot_select",
        .clipboardCapture:  "clipboard_capture",
        .dictationStart:    "dictation_start",
        .dictationStop:     "dictation_stop",
        .playbackStart:     "playback_start",
        .playbackPause:     "playback_pause",
        .playbackComplete:  "playback_complete",
        .dockSnap:          "dock_snap",
        .permissionGranted: "permission_granted",
        .permissionDenied:  "permission_denied",
        .error:             "error",
        .apiConnected:      "api_connected",
        .apiDisconnected:   "api_disconnected",
    ]

    // MARK: – Init

    init() {
        preloadAll()
    }

    // MARK: – Public API

    /// Returns the cached buffer for the given event, or `nil` if no sound
    /// file was found (caller should fall back to system sounds).
    func buffer(for event: SonicEvent) -> AVAudioPCMBuffer? {
        cacheQueue.sync {
            bufferCache[event.rawValue]
        }
    }

    /// Preload all sound buffers. Called during init; can also be called
    /// to refresh after the app bundle is updated.
    func preloadAll() {
        for event in SonicEvent.allCases {
            _ = loadBuffer(for: event)
        }
    }

    /// Returns whether a custom sound file exists for the given event.
    func hasCustomSound(for event: SonicEvent) -> Bool {
        cacheQueue.sync {
            bufferCache[event.rawValue] != nil
        }
    }

    // MARK: – Private

    /// Attempts to load the audio file for an event into an AVAudioPCMBuffer.
    @discardableResult
    private func loadBuffer(for event: SonicEvent) -> AVAudioPCMBuffer? {
        let key = event.rawValue

        // Skip if already cached or known to be missing.
        if let cached = cacheQueue.sync(execute: { bufferCache[key] }) {
            return cached
        }

        if cacheQueue.sync(execute: { failedEvents.contains(key) }) {
            return nil
        }

        guard let fileName = Self.fileNames[event] else {
            cacheQueue.sync { failedEvents.insert(key) }
            return nil
        }

        // Search for the file with any supported extension.
        var fileURL: URL?
        for ext in Self.supportedExtensions {
            if let url = Bundle.main.url(forResource: fileName, withExtension: ext, subdirectory: "Sounds") {
                fileURL = url
                break
            }
            // Also try without subdirectory (flat Resources/).
            if let url = Bundle.main.url(forResource: fileName, withExtension: ext) {
                fileURL = url
                break
            }
        }

        guard let url = fileURL else {
            logger.debug("No sound file found for event \"\(key)\" (file: \(fileName)).")
            cacheQueue.sync { failedEvents.insert(key) }
            return nil
        }

        // Load the audio file into a buffer.
        do {
            let audioFile = try AVAudioFile(forReading: url)
            guard let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: audioFile.processingFormat.sampleRate,
                channels: audioFile.processingFormat.channelCount,
                interleaved: false
            ) else {
                logger.warning("Could not create audio format for \(fileName).")
                cacheQueue.sync { failedEvents.insert(key) }
                return nil
            }

            let frameCount = AVAudioFrameCount(audioFile.length)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
                logger.warning("Could not create PCM buffer for \(fileName).")
                cacheQueue.sync { failedEvents.insert(key) }
                return nil
            }

            try audioFile.read(into: buffer)

            cacheQueue.sync {
                bufferCache[key] = buffer
            }

            logger.debug("Loaded sound: \(fileName) (\(frameCount) frames)")
            return buffer

        } catch {
            logger.warning("Failed to load sound file \(fileName): \(error.localizedDescription)")
            cacheQueue.sync { failedEvents.insert(key) }
            return nil
        }
    }
}
