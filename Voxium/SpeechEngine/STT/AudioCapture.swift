// AudioCapture.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import os.log

// MARK: - AudioCaptureError

/// Errors thrown by `AudioCapture`.
enum AudioCaptureError: Error, Sendable, LocalizedError {
    case microphonePermissionDenied
    case engineStartFailed(detail: String)
    case fileWriterCreationFailed(detail: String)
    case noInputAvailable
    case alreadyCapturing
    case notCapturing

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            "Microphone permission denied. Grant access in System Settings > Privacy & Security > Microphone."
        case .engineStartFailed(let detail):
            "Audio engine failed to start: \(detail)"
        case .fileWriterCreationFailed(let detail):
            "Failed to create audio file writer: \(detail)"
        case .noInputAvailable:
            "No audio input device available"
        case .alreadyCapturing:
            "Audio capture is already running"
        case .notCapturing:
            "Audio capture is not running"
        }
    }
}

// MARK: - AudioCaptureConfiguration

/// Configurable parameters for audio capture.
struct AudioCaptureConfiguration: Sendable {

    /// Sample rate in Hz. Default 16 kHz is optimal for speech recognition.
    var sampleRate: Double

    /// Number of audio channels. Mono is standard for speech.
    var channelCount: AVAudioChannelCount

    /// Audio file format for the recorded file.
    var fileFormat: AudioFileTypeID

    init(
        sampleRate: Double = 16_000.0,
        channelCount: AVAudioChannelCount = 1,
        fileFormat: AudioFileTypeID = kAudioFileCAFType
    ) {
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.fileFormat = fileFormat
    }
}

// MARK: - AudioCaptureResult

/// The result of a completed audio capture session.
struct AudioCaptureResult: Sendable {

    /// URL of the recorded audio file on disk.
    let audioURL: URL

    /// Total duration of the recording in seconds.
    let duration: TimeInterval
}

// MARK: - AudioCapture

/// Captures microphone audio via `AVAudioEngine`, routing buffers to both
/// a speech recogniser callback and an audio file writer for dual-purpose capture.
///
/// Operates at the Core Audio level so it continues recording even when Voxium
/// is not the frontmost application.
final class AudioCapture: @unchecked Sendable {

    // MARK: – Private State

    private let audioEngine = AVAudioEngine()
    private var audioFile: AVAudioFile?
    private var outputURL: URL?
    private var captureStartTime: Date?
    private let configuration: AudioCaptureConfiguration
    private let lock = NSLock()
    private let logger = Logger(subsystem: "com.voxium.app", category: "AudioCapture")

    /// External handler that receives PCM buffers for speech recognition.
    private var bufferHandler: (@Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void)?

    /// Whether the engine is currently capturing.
    private(set) var isCapturing: Bool = false

    // MARK: – Init

    /// Creates a new `AudioCapture` with the given configuration.
    init(configuration: AudioCaptureConfiguration = AudioCaptureConfiguration()) {
        self.configuration = configuration
    }

    // MARK: – Permission

    /// Checks and requests microphone access. Returns `true` if authorised.
    static func requestMicrophoneAccess() async -> Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    // MARK: – Public API

    /// Begins capturing audio from the default input device.
    ///
    /// - Parameter bufferHandler: A closure invoked on each captured PCM buffer.
    ///   Use this to feed buffers to `SFSpeechAudioBufferRecognitionRequest`.
    /// - Throws: `AudioCaptureError` if capture cannot start.
    func start(
        bufferHandler: @escaping @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void
    ) throws {
        lock.lock()
        guard !isCapturing else {
            lock.unlock()
            throw AudioCaptureError.alreadyCapturing
        }
        lock.unlock()

        // Verify permission.
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        guard status == .authorized else {
            throw AudioCaptureError.microphonePermissionDenied
        }

        // Verify input is available.
        let inputNode = audioEngine.inputNode
        let hardwareFormat = inputNode.inputFormat(forBus: 0)
        guard hardwareFormat.sampleRate > 0, hardwareFormat.channelCount > 0 else {
            throw AudioCaptureError.noInputAvailable
        }

        // Create the recording format.
        guard let recordingFormat = AVAudioFormat(
            standardFormatWithSampleRate: configuration.sampleRate,
            channels: configuration.channelCount
        ) else {
            throw AudioCaptureError.engineStartFailed(detail: "Could not create recording format")
        }

        // Create audio file for recording.
        let fileURL = Self.generateOutputURL()
        do {
            let file = try AVAudioFile(
                forWriting: fileURL,
                settings: recordingFormat.settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            lock.lock()
            audioFile = file
            outputURL = fileURL
            self.bufferHandler = bufferHandler
            lock.unlock()
        } catch {
            throw AudioCaptureError.fileWriterCreationFailed(detail: error.localizedDescription)
        }

        // Install tap on input node bus 0.
        // The tap format must match what we want to capture; AVAudioEngine handles
        // any necessary sample rate conversion from the hardware format.
        inputNode.installTap(
            onBus: 0,
            bufferSize: 1024,
            format: recordingFormat
        ) { [weak self] buffer, time in
            guard let self else { return }

            // Route to speech recogniser.
            self.bufferHandler?(buffer, time)

            // Write to file.
            self.lock.lock()
            let file = self.audioFile
            self.lock.unlock()

            if let file {
                do {
                    try file.write(from: buffer)
                } catch {
                    self.logger.error("Failed to write audio buffer: \(error.localizedDescription)")
                }
            }
        }

        // Start the engine.
        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            lock.lock()
            audioFile = nil
            outputURL = nil
            self.bufferHandler = nil
            lock.unlock()
            throw AudioCaptureError.engineStartFailed(detail: error.localizedDescription)
        }

        lock.lock()
        isCapturing = true
        captureStartTime = Date()
        lock.unlock()

        logger.info("Audio capture started → \(fileURL.lastPathComponent)")
    }

    /// Stops audio capture and returns the recorded file URL and duration.
    ///
    /// - Returns: An `AudioCaptureResult` with the file URL and duration.
    /// - Throws: `AudioCaptureError.notCapturing` if not currently capturing.
    func stop() throws -> AudioCaptureResult {
        lock.lock()
        guard isCapturing else {
            lock.unlock()
            throw AudioCaptureError.notCapturing
        }
        lock.unlock()

        // Remove the tap and stop the engine.
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()

        lock.lock()
        isCapturing = false
        let startTime = captureStartTime ?? Date()
        let url = outputURL
        bufferHandler = nil
        audioFile = nil
        lock.unlock()

        let duration = Date().timeIntervalSince(startTime)

        guard let fileURL = url else {
            throw AudioCaptureError.notCapturing
        }

        logger.info("Audio capture stopped. Duration: \(String(format: "%.1f", duration))s")

        return AudioCaptureResult(audioURL: fileURL, duration: duration)
    }

    // MARK: – Private Helpers

    /// Generates a unique file URL in the app's temporary directory.
    private static func generateOutputURL() -> URL {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Voxium", isDirectory: true)
            .appendingPathComponent("Dictation", isDirectory: true)

        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let filename = "dictation_\(UUID().uuidString).caf"
        return tempDir.appendingPathComponent(filename)
    }

    deinit {
        if isCapturing {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
    }
}
