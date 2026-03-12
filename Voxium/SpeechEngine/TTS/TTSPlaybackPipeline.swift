// TTSPlaybackPipeline.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Combine

// MARK: - PlaybackState

/// The current state of the TTS playback pipeline.
enum PlaybackState: String, Sendable, CaseIterable {
    case idle
    case playing
    case paused
    case stopped
}

// MARK: - PlaybackPosition

/// Current playback position information.
struct PlaybackPosition: Sendable {

    /// Current sample offset within the rendered audio.
    var sampleOffset: AVAudioFramePosition

    /// Current time in seconds.
    var timeOffset: TimeInterval

    /// Total duration in seconds.
    var totalDuration: TimeInterval

    /// Progress fraction (0.0 to 1.0).
    var progress: Double {
        guard totalDuration > 0 else { return 0 }
        return min(1.0, max(0.0, timeOffset / totalDuration))
    }

    static let zero = PlaybackPosition(sampleOffset: 0, timeOffset: 0, totalDuration: 0)
}

// MARK: - TTSPlaybackPipelineError

/// Errors thrown by `TTSPlaybackPipeline`.
enum TTSPlaybackPipelineError: Error, Sendable, LocalizedError {
    case engineStartFailed(detail: String)
    case noRenderedSpeech
    case invalidSeekPosition
    case audioSessionSetupFailed(detail: String)

    var errorDescription: String? {
        switch self {
        case .engineStartFailed(let detail):
            "Audio engine failed to start: \(detail)"
        case .noRenderedSpeech:
            "No rendered speech loaded for playback"
        case .invalidSeekPosition:
            "Invalid seek position"
        case .audioSessionSetupFailed(let detail):
            "Audio session setup failed: \(detail)"
        }
    }
}

// MARK: - TTSPlaybackPipeline

/// Manages AVAudioEngine-based playback of pre-rendered TTS audio.
///
/// Audio graph: `AVAudioPlayerNode` -> `AVAudioUnitTimePitch` -> `MainMixerNode` -> `OutputNode`
///
/// `AVAudioUnitTimePitch` is used for rate adjustment (0.25x to 32.0x) without
/// pitch artifacts (pitch stays at 0.0 to avoid chipmunk effect).
final class TTSPlaybackPipeline: @unchecked Sendable {

    // MARK: – Audio Engine Graph

    /// The core audio engine.
    private let engine = AVAudioEngine()

    /// Player node for scheduling rendered buffers.
    private let playerNode = AVAudioPlayerNode()

    /// Time-pitch unit for variable-speed playback without pitch change.
    private let timePitchNode = AVAudioUnitTimePitch()

    // MARK: – State

    /// The currently loaded rendered speech.
    private var renderedSpeech: RenderedSpeech?

    /// Offset in samples from which the current schedule started (for seek support).
    private var scheduleStartSample: AVAudioFramePosition = 0

    /// Lock for thread-safe state access.
    private let lock = NSLock()

    /// Whether the engine graph has been assembled.
    private var isGraphAttached = false

    // MARK: – Publishers

    /// Current playback state.
    private let stateSubject = CurrentValueSubject<PlaybackState, Never>(.idle)

    /// Publisher for playback state changes.
    var statePublisher: AnyPublisher<PlaybackState, Never> {
        stateSubject
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    /// Current playback position, published at ~60 Hz by `WordBoundaryTracker`.
    private let positionSubject = CurrentValueSubject<PlaybackPosition, Never>(.zero)

    /// Publisher for current playback position.
    var positionPublisher: AnyPublisher<PlaybackPosition, Never> {
        positionSubject.eraseToAnyPublisher()
    }

    /// Current state (read-only).
    var state: PlaybackState {
        stateSubject.value
    }

    // MARK: – Init

    init() {
        setupTimePitch()
    }

    deinit {
        teardownEngine()
    }

    // MARK: – Graph Setup

    /// Configures the time-pitch node to its default state.
    private func setupTimePitch() {
        // Rate = 1.0 (normal speed), pitch = 0.0 (no pitch shift).
        timePitchNode.rate = 1.0
        timePitchNode.pitch = 0.0
        timePitchNode.overlap = 8.0 // Good quality for speech
    }

    /// Assembles the audio engine graph if not already done.
    private func attachGraphIfNeeded(format: AVAudioFormat) {
        guard !isGraphAttached else { return }

        engine.attach(playerNode)
        engine.attach(timePitchNode)

        // playerNode -> timePitchNode -> mainMixerNode -> outputNode
        engine.connect(playerNode, to: timePitchNode, format: format)
        engine.connect(timePitchNode, to: engine.mainMixerNode, format: format)

        isGraphAttached = true
    }

    /// Prepares and starts the audio engine.
    private func startEngine() throws {
        guard !engine.isRunning else { return }

        engine.prepare()

        do {
            try engine.start()
        } catch {
            throw TTSPlaybackPipelineError.engineStartFailed(detail: error.localizedDescription)
        }
    }

    /// Stops the engine and resets state.
    private func teardownEngine() {
        playerNode.stop()
        if engine.isRunning {
            engine.stop()
        }
    }

    // MARK: – Playback Control

    /// Loads rendered speech and begins playback from the start.
    ///
    /// - Parameter renderedSpeech: The pre-rendered TTS audio to play.
    func play(renderedSpeech: RenderedSpeech) throws {
        lock.lock()
        self.renderedSpeech = renderedSpeech
        self.scheduleStartSample = 0
        lock.unlock()

        attachGraphIfNeeded(format: renderedSpeech.format)
        try startEngine()

        // Stop any currently playing audio.
        playerNode.stop()

        // Schedule the full buffer.
        playerNode.scheduleBuffer(renderedSpeech.audioBuffer, at: nil, options: []) { [weak self] in
            // Called when the buffer finishes playing.
            DispatchQueue.main.async {
                self?.handlePlaybackCompletion()
            }
        }

        playerNode.play()
        stateSubject.send(.playing)
    }

    /// Pauses playback. Can be resumed with `resume()`.
    func pause() {
        guard stateSubject.value == .playing else { return }
        playerNode.pause()
        stateSubject.send(.paused)
    }

    /// Resumes playback from where it was paused.
    func resume() {
        guard stateSubject.value == .paused else { return }
        playerNode.play()
        stateSubject.send(.playing)
    }

    /// Stops playback and resets to the beginning.
    func stop() {
        playerNode.stop()

        lock.lock()
        scheduleStartSample = 0
        lock.unlock()

        stateSubject.send(.stopped)
    }

    /// Seeks to a specific sample position within the rendered audio.
    ///
    /// - Parameter samplePosition: The target sample offset.
    func seek(to samplePosition: AVAudioFramePosition) throws {
        lock.lock()
        guard let speech = renderedSpeech else {
            lock.unlock()
            throw TTSPlaybackPipelineError.noRenderedSpeech
        }
        lock.unlock()

        let totalFrames = AVAudioFramePosition(speech.audioBuffer.frameLength)
        guard samplePosition >= 0, samplePosition < totalFrames else {
            throw TTSPlaybackPipelineError.invalidSeekPosition
        }

        let wasPlaying = stateSubject.value == .playing

        // Stop the player.
        playerNode.stop()

        // Create a sub-buffer from the seek position.
        let remainingFrames = AVAudioFrameCount(totalFrames - samplePosition)

        guard let subBuffer = AVAudioPCMBuffer(
            pcmFormat: speech.format,
            frameCapacity: remainingFrames
        ) else {
            throw TTSPlaybackPipelineError.engineStartFailed(detail: "Failed to allocate seek buffer")
        }

        // Copy audio data from the seek position.
        let channelCount = Int(speech.format.channelCount)
        for channel in 0 ..< channelCount {
            guard let src = speech.audioBuffer.floatChannelData?[channel],
                  let dst = subBuffer.floatChannelData?[channel] else { continue }
            dst.update(from: src.advanced(by: Int(samplePosition)), count: Int(remainingFrames))
        }
        subBuffer.frameLength = remainingFrames

        lock.lock()
        scheduleStartSample = samplePosition
        lock.unlock()

        // Schedule the sub-buffer.
        playerNode.scheduleBuffer(subBuffer, at: nil, options: []) { [weak self] in
            DispatchQueue.main.async {
                self?.handlePlaybackCompletion()
            }
        }

        if wasPlaying {
            playerNode.play()
            stateSubject.send(.playing)
        } else {
            stateSubject.send(.paused)
        }
    }

    // MARK: – Speed Control

    /// Sets the playback speed multiplier.
    ///
    /// - Parameter multiplier: Speed multiplier (0.25 to 32.0). 1.0 is normal speed.
    func setSpeed(_ multiplier: Float) {
        let clamped = min(32.0, max(0.25, multiplier))
        timePitchNode.rate = clamped
        // Keep pitch at 0.0 to avoid chipmunk effect.
        timePitchNode.pitch = 0.0
    }

    /// Returns the current speed multiplier.
    var currentSpeed: Float {
        timePitchNode.rate
    }

    // MARK: – Position Tracking

    /// Returns the current playback sample position.
    ///
    /// Uses `playerNode.playerTime(forNodeTime:)` to determine the exact
    /// position within the scheduled buffer, accounting for any seek offset.
    func currentSamplePosition() -> AVAudioFramePosition {
        guard let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return lock.withLock { scheduleStartSample }
        }

        let startSample = lock.withLock { scheduleStartSample }
        return startSample + playerTime.sampleTime
    }

    /// Returns the current playback position as a `PlaybackPosition`.
    func currentPosition() -> PlaybackPosition {
        lock.lock()
        let speech = renderedSpeech
        lock.unlock()

        guard let speech else { return .zero }

        let sample = currentSamplePosition()
        let sampleRate = speech.format.sampleRate
        let timeOffset = Double(sample) / sampleRate
        let totalDuration = speech.duration

        return PlaybackPosition(
            sampleOffset: sample,
            timeOffset: timeOffset,
            totalDuration: totalDuration
        )
    }

    /// Updates the position subject. Called externally by `WordBoundaryTracker`.
    func publishCurrentPosition() {
        positionSubject.send(currentPosition())
    }

    // MARK: – Private

    /// Handles natural playback completion (buffer finished).
    private func handlePlaybackCompletion() {
        guard stateSubject.value == .playing else { return }
        stateSubject.send(.stopped)

        lock.lock()
        scheduleStartSample = 0
        lock.unlock()
    }
}
