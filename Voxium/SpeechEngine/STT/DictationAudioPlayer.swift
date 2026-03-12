// DictationAudioPlayer.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Combine
import os.log

// MARK: - DictationAudioPlayerError

/// Errors thrown by `DictationAudioPlayer`.
enum DictationAudioPlayerError: Error, Sendable, LocalizedError {
    case fileNotFound(url: String)
    case fileReadFailed(detail: String)
    case engineStartFailed(detail: String)
    case notPlaying
    case seekOutOfRange(requested: TimeInterval, duration: TimeInterval)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            "Audio file not found: \(url)"
        case .fileReadFailed(let detail):
            "Failed to read audio file: \(detail)"
        case .engineStartFailed(let detail):
            "Audio engine failed to start: \(detail)"
        case .notPlaying:
            "No audio is currently playing"
        case .seekOutOfRange(let requested, let duration):
            "Seek position \(String(format: "%.1f", requested))s is out of range (duration: \(String(format: "%.1f", duration))s)"
        }
    }
}

// MARK: - DictationAudioPlayerState

/// The playback state of the audio player.
enum DictationAudioPlayerState: String, Sendable {
    case idle
    case playing
    case paused
}

// MARK: - DictationAudioPlayer

/// Plays back recorded dictation audio with speed control (without pitch change)
/// using the same `AVAudioEngine` graph pattern as the TTS pipeline:
/// `PlayerNode → TimePitch → Output`.
///
/// Publishes current playback time for synchronising text highlighting, and
/// supports click-to-seek via `AudioTextAlignment` integration.
@MainActor
final class DictationAudioPlayer: ObservableObject {

    // MARK: – Published State

    /// Current playback state.
    @Published private(set) var state: DictationAudioPlayerState = .idle

    /// Current playback position in seconds.
    @Published private(set) var currentTime: TimeInterval = 0

    /// Total duration of the loaded audio file in seconds.
    @Published private(set) var duration: TimeInterval = 0

    /// Playback speed multiplier (e.g. 1.0 = normal, 1.5 = 1.5x, 0.5 = half speed).
    @Published var speed: Float = 1.0 {
        didSet {
            timePitchNode.rate = speed
        }
    }

    // MARK: – Private Audio Graph

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let timePitchNode = AVAudioUnitTimePitch()

    // MARK: – Private State

    private var audioFile: AVAudioFile?
    private var audioFormat: AVAudioFormat?
    private var totalFrames: AVAudioFramePosition = 0
    private var seekFrameOffset: AVAudioFramePosition = 0
    private var displayLink: CVDisplayLink?
    private var displayLinkCallback: (() -> Void)?
    private let logger = Logger(subsystem: "com.voxium.app", category: "DictationAudioPlayer")

    /// Timer for updating playback position.
    private var positionTimer: Timer?

    // MARK: – Init

    init() {
        setupAudioGraph()
    }

    // MARK: – Public API

    /// Plays an audio file from the given URL, optionally starting at a specific time.
    ///
    /// - Parameters:
    ///   - audioURL: The URL of the audio file to play.
    ///   - startTime: Optional starting position in seconds.
    func play(audioURL: URL, from startTime: TimeInterval = 0) throws {
        // Load the audio file.
        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            throw DictationAudioPlayerError.fileNotFound(url: audioURL.path)
        }

        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: audioURL)
        } catch {
            throw DictationAudioPlayerError.fileReadFailed(detail: error.localizedDescription)
        }

        audioFile = file
        audioFormat = file.processingFormat
        totalFrames = AVAudioFramePosition(file.length)
        duration = Double(totalFrames) / file.processingFormat.sampleRate

        // Validate start time.
        guard startTime >= 0, startTime <= duration else {
            throw DictationAudioPlayerError.seekOutOfRange(
                requested: startTime,
                duration: duration
            )
        }

        // Stop any existing playback.
        stopInternal()

        // Calculate starting frame.
        let startFrame = AVAudioFramePosition(startTime * file.processingFormat.sampleRate)
        let frameCount = AVAudioFrameCount(totalFrames - startFrame)
        seekFrameOffset = startFrame

        guard frameCount > 0 else { return }

        // Seek the file to the start position.
        file.framePosition = startFrame

        // Start the engine.
        do {
            try audioEngine.start()
        } catch {
            throw DictationAudioPlayerError.engineStartFailed(detail: error.localizedDescription)
        }

        // Schedule and play.
        playerNode.scheduleFile(file, at: nil) { [weak self] in
            Task { @MainActor [weak self] in
                self?.handlePlaybackComplete()
            }
        }
        // Override with segment from start position.
        if startFrame > 0 {
            playerNode.stop()
            file.framePosition = startFrame
            playerNode.scheduleSegment(
                file,
                startingFrame: startFrame,
                frameCount: frameCount,
                at: nil
            ) { [weak self] in
                Task { @MainActor [weak self] in
                    self?.handlePlaybackComplete()
                }
            }
        }

        playerNode.play()
        state = .playing
        startPositionUpdates()

        logger.info("Playing dictation audio from \(String(format: "%.1f", startTime))s")
    }

    /// Pauses playback, retaining position.
    func pause() {
        guard state == .playing else { return }
        playerNode.pause()
        state = .paused
        stopPositionUpdates()
    }

    /// Resumes paused playback.
    func resume() {
        guard state == .paused else { return }
        playerNode.play()
        state = .playing
        startPositionUpdates()
    }

    /// Stops playback and resets position.
    func stop() {
        stopInternal()
        state = .idle
        currentTime = 0
        seekFrameOffset = 0
    }

    /// Seeks to a specific time within the loaded audio.
    ///
    /// - Parameter time: The target time in seconds.
    func seek(to time: TimeInterval) throws {
        guard let file = audioFile else {
            throw DictationAudioPlayerError.notPlaying
        }

        guard time >= 0, time <= duration else {
            throw DictationAudioPlayerError.seekOutOfRange(
                requested: time,
                duration: duration
            )
        }

        let wasPlaying = state == .playing

        // Stop current playback.
        playerNode.stop()

        let targetFrame = AVAudioFramePosition(time * file.processingFormat.sampleRate)
        let remainingFrames = AVAudioFrameCount(totalFrames - targetFrame)
        seekFrameOffset = targetFrame

        guard remainingFrames > 0 else {
            handlePlaybackComplete()
            return
        }

        file.framePosition = targetFrame

        playerNode.scheduleSegment(
            file,
            startingFrame: targetFrame,
            frameCount: remainingFrames,
            at: nil
        ) { [weak self] in
            Task { @MainActor [weak self] in
                self?.handlePlaybackComplete()
            }
        }

        currentTime = time

        if wasPlaying {
            playerNode.play()
            state = .playing
            startPositionUpdates()
        } else {
            state = .paused
        }
    }

    /// Seeks to the audio time corresponding to a text position using alignment data.
    ///
    /// - Parameters:
    ///   - textPosition: The character offset in the transcription text.
    ///   - alignment: The audio-text alignment index.
    func seek(toTextPosition textPosition: Int, using alignment: AudioTextAlignment) throws {
        guard let time = alignment.audioTime(forTextPosition: textPosition) else { return }
        try seek(to: time)
    }

    // MARK: – Private: Audio Graph Setup

    /// Configures the `PlayerNode → TimePitch → Output` graph.
    private func setupAudioGraph() {
        audioEngine.attach(playerNode)
        audioEngine.attach(timePitchNode)

        // TimePitch preserves pitch when rate changes.
        timePitchNode.rate = speed

        let mainMixerFormat = audioEngine.mainMixerNode.outputFormat(forBus: 0)

        audioEngine.connect(playerNode, to: timePitchNode, format: mainMixerFormat)
        audioEngine.connect(timePitchNode, to: audioEngine.mainMixerNode, format: mainMixerFormat)
    }

    // MARK: – Private: Position Tracking

    /// Starts a timer that updates `currentTime` based on the player node's position.
    private func startPositionUpdates() {
        stopPositionUpdates()
        positionTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateCurrentTime()
            }
        }
        if let timer = positionTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    /// Stops the position update timer.
    private func stopPositionUpdates() {
        positionTimer?.invalidate()
        positionTimer = nil
    }

    /// Reads the current playback position from the player node.
    private func updateCurrentTime() {
        guard state == .playing,
              let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
              let format = audioFormat else {
            return
        }

        let framePlayed = playerTime.sampleTime
        let totalFrame = seekFrameOffset + framePlayed
        currentTime = Double(totalFrame) / format.sampleRate
    }

    // MARK: – Private: Lifecycle

    /// Stops playback without changing published state (used internally).
    private func stopInternal() {
        stopPositionUpdates()
        playerNode.stop()
        audioEngine.stop()
    }

    /// Called when playback reaches the end of the scheduled audio.
    private func handlePlaybackComplete() {
        stopPositionUpdates()
        state = .idle
        currentTime = duration
        logger.info("Dictation audio playback complete.")
    }

    /// Call to explicitly stop the player and clean up resources.
    func shutdown() {
        positionTimer?.invalidate()
        playerNode.stop()
        audioEngine.stop()
    }
}
