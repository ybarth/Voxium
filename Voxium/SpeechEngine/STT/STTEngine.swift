// STTEngine.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Speech
import os.log

// MARK: - STTEngineError

/// Errors thrown by `STTEngine`.
enum STTEngineError: Error, Sendable, LocalizedError {
    case speechRecognitionUnavailable
    case authorizationDenied(SFSpeechRecognizerAuthorizationStatus)
    case recognizerNotAvailable(locale: String)
    case recognitionFailed(detail: String)
    case alreadyRecognising
    case notRecognising

    var errorDescription: String? {
        switch self {
        case .speechRecognitionUnavailable:
            "Speech recognition is not available on this device."
        case .authorizationDenied(let status):
            "Speech recognition authorization denied (status: \(status.rawValue)). Grant access in System Settings > Privacy & Security > Speech Recognition."
        case .recognizerNotAvailable(let locale):
            "Speech recogniser is not available for locale: \(locale)"
        case .recognitionFailed(let detail):
            "Speech recognition failed: \(detail)"
        case .alreadyRecognising:
            "Speech recognition is already in progress"
        case .notRecognising:
            "Speech recognition is not running"
        }
    }
}

// MARK: - TranscriptionUpdate

/// A snapshot of the current transcription state emitted during recognition.
struct TranscriptionUpdate: Sendable {

    /// The current best transcription text.
    let text: String

    /// Whether this is the final result for the current recognition pass.
    let isFinal: Bool

    /// Time-aligned segments for the transcription.
    let segments: [TranscriptionSegment]

    /// Overall confidence of the transcription (0.0 to 1.0).
    let confidence: Float
}

// MARK: - STTEngine

/// Wraps `SFSpeechRecognizer` for on-device speech recognition.
///
/// Receives audio buffers from `AudioCapture` and emits partial transcription
/// updates as an `AsyncStream<TranscriptionUpdate>`. Uses on-device recognition
/// exclusively to ensure privacy and offline functionality.
final class STTEngine: @unchecked Sendable {

    // MARK: – Private State

    private let recogniser: SFSpeechRecognizer
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var streamContinuation: AsyncStream<TranscriptionUpdate>.Continuation?
    private let lock = NSLock()
    private let logger = Logger(subsystem: "com.voxium.app", category: "STTEngine")

    /// Whether a recognition session is currently active.
    private(set) var isRecognising: Bool = false

    // MARK: – Init

    /// Creates an STT engine for the given locale.
    ///
    /// - Parameter locale: The locale for speech recognition. Defaults to the current locale.
    init(locale: Locale = .current) {
        self.recogniser = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer()!
    }

    // MARK: – Authorization

    /// Checks the current speech recognition authorization status.
    static var authorizationStatus: SFSpeechRecognizerAuthorizationStatus {
        SFSpeechRecognizer.authorizationStatus()
    }

    /// Requests speech recognition authorization from the user.
    ///
    /// - Returns: The resulting authorization status.
    static func requestAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }

    // MARK: – Public API

    /// Starts a recognition session and returns an `AsyncStream` of transcription updates.
    ///
    /// Feed audio buffers to the returned request via `appendBuffer(_:)`.
    ///
    /// - Parameter contextualStrings: Custom vocabulary terms to bias recognition towards.
    /// - Throws: `STTEngineError` if recognition cannot start.
    /// - Returns: An `AsyncStream` that emits `TranscriptionUpdate` values.
    func startRecognition(
        contextualStrings: [String] = []
    ) throws -> AsyncStream<TranscriptionUpdate> {
        lock.lock()
        guard !isRecognising else {
            lock.unlock()
            throw STTEngineError.alreadyRecognising
        }
        lock.unlock()

        // Verify authorization.
        let status = Self.authorizationStatus
        guard status == .authorized else {
            throw STTEngineError.authorizationDenied(status)
        }

        // Verify recogniser availability.
        guard recogniser.isAvailable else {
            throw STTEngineError.recognizerNotAvailable(
                locale: recogniser.locale.identifier
            )
        }

        // Create the recognition request.
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true

        // Provide contextual strings (custom dictionary terms).
        if !contextualStrings.isEmpty {
            request.contextualStrings = contextualStrings
        }

        // Configure task-specific options.
        request.addsPunctuation = true

        // Build the stream.
        let stream = AsyncStream<TranscriptionUpdate> { continuation in
            self.lock.lock()
            self.streamContinuation = continuation
            self.lock.unlock()

            continuation.onTermination = { @Sendable [weak self] _ in
                self?.cancelRecognition()
            }
        }

        // Start the recognition task.
        let task = recogniser.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }

            if let result {
                let update = self.buildTranscriptionUpdate(from: result)

                self.lock.lock()
                let cont = self.streamContinuation
                self.lock.unlock()

                cont?.yield(update)

                if result.isFinal {
                    self.finishStream()
                }
            }

            if let error {
                self.logger.error("Recognition error: \(error.localizedDescription)")
                // Only finish on fatal errors; partial errors may still yield results.
                if result == nil || result?.isFinal == true {
                    self.finishStream()
                }
            }
        }

        lock.lock()
        recognitionRequest = request
        recognitionTask = task
        isRecognising = true
        lock.unlock()

        logger.info("STT recognition started (on-device, locale: \(self.recogniser.locale.identifier))")

        return stream
    }

    /// Appends an audio buffer to the active recognition request.
    ///
    /// Call this from the `AudioCapture` buffer handler.
    ///
    /// - Parameter buffer: The PCM audio buffer from the audio engine tap.
    func appendBuffer(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let request = recognitionRequest
        lock.unlock()

        request?.append(buffer)
    }

    /// Signals that no more audio will be provided, allowing the recogniser
    /// to produce a final result.
    func endAudio() {
        lock.lock()
        let request = recognitionRequest
        lock.unlock()

        request?.endAudio()
        logger.info("STT audio input ended; awaiting final result.")
    }

    /// Cancels an in-progress recognition session immediately.
    func cancelRecognition() {
        lock.lock()
        guard isRecognising else {
            lock.unlock()
            return
        }

        let task = recognitionTask
        let request = recognitionRequest

        recognitionTask = nil
        recognitionRequest = nil
        isRecognising = false
        lock.unlock()

        task?.cancel()
        request?.endAudio()
        finishStream()

        logger.info("STT recognition cancelled.")
    }

    // MARK: – Private Helpers

    /// Converts an `SFSpeechRecognitionResult` into a `TranscriptionUpdate`.
    private func buildTranscriptionUpdate(
        from result: SFSpeechRecognitionResult
    ) -> TranscriptionUpdate {
        let transcription = result.bestTranscription
        let text = transcription.formattedString

        // Build segments from SFTranscriptionSegment data.
        let segments: [TranscriptionSegment] = transcription.segments.map { sfSegment in
            TranscriptionSegment(
                text: sfSegment.substring,
                audioTimestamp: sfSegment.timestamp,
                duration: sfSegment.duration,
                confidence: sfSegment.confidence,
                alternatives: sfSegment.alternativeSubstrings
            )
        }

        // Compute overall confidence as the average of segment confidences.
        let confidence: Float
        if segments.isEmpty {
            confidence = 0.0
        } else {
            confidence = segments.reduce(Float(0)) { $0 + $1.confidence } / Float(segments.count)
        }

        return TranscriptionUpdate(
            text: text,
            isFinal: result.isFinal,
            segments: segments,
            confidence: confidence
        )
    }

    /// Finishes the async stream and cleans up recognition state.
    private func finishStream() {
        lock.lock()
        let continuation = streamContinuation
        streamContinuation = nil
        isRecognising = false
        recognitionTask = nil
        recognitionRequest = nil
        lock.unlock()

        continuation?.finish()
    }

    deinit {
        cancelRecognition()
    }
}
