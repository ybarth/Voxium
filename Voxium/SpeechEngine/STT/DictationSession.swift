// DictationSession.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import AVFoundation
import Combine
import CoreGraphics
import os.log

// MARK: - DictationSessionState

/// The lifecycle state of a dictation session.
enum DictationSessionState: String, Sendable, CaseIterable {

    /// No session is active.
    case idle

    /// Actively listening and transcribing.
    case listening

    /// Finalising the transcription after audio input has ended.
    case processing

    /// Session completed successfully.
    case complete

    /// Session ended with an error.
    case error
}

// MARK: - DictationSessionError

/// Errors specific to `DictationSession` orchestration.
enum DictationSessionError: Error, Sendable, LocalizedError {
    case sessionAlreadyActive
    case sessionNotActive
    case microphonePermissionDenied
    case speechRecognitionDenied
    case captureStartFailed(detail: String)
    case recognitionStartFailed(detail: String)

    var errorDescription: String? {
        switch self {
        case .sessionAlreadyActive:
            "A dictation session is already active"
        case .sessionNotActive:
            "No dictation session is active"
        case .microphonePermissionDenied:
            "Microphone access is required for dictation"
        case .speechRecognitionDenied:
            "Speech recognition access is required for dictation"
        case .captureStartFailed(let detail):
            "Failed to start audio capture: \(detail)"
        case .recognitionStartFailed(let detail):
            "Failed to start speech recognition: \(detail)"
        }
    }
}

// MARK: - DictationResult

/// The product of a completed dictation session.
struct DictationResult: Sendable {

    /// The final transcribed text.
    let text: String

    /// URL of the recorded audio file.
    let audioURL: URL

    /// Duration of the recording in seconds.
    let duration: TimeInterval

    /// Time-aligned transcription segments.
    let segments: [TranscriptionSegment]

    /// Audio-text alignment index for playback synchronisation.
    let alignment: AudioTextAlignment

    /// Overall transcription confidence.
    let confidence: Float
}

// MARK: - DictationSession

/// Orchestrates a complete dictation flow by coordinating `AudioCapture`,
/// `STTEngine`, and `TranscriptionTracker`.
///
/// Lifecycle: `start()` begins listening and recognising, live transcription
/// updates are published for the UI, and `stop()` finalises everything into
/// a `DictationResult` with audio file, segments, and alignment.
@MainActor
final class DictationSession: ObservableObject {

    // MARK: – Published State

    /// The current session lifecycle state.
    @Published private(set) var state: DictationSessionState = .idle

    /// The latest partial transcription text (updated in real time).
    @Published private(set) var liveTranscriptionText: String = ""

    /// The latest overall confidence of the transcription.
    @Published private(set) var liveConfidence: Float = 0.0

    /// Error message if the session ended in error.
    @Published private(set) var errorMessage: String?

    // MARK: – Dependencies

    private let audioCapture: AudioCapture
    private let sttEngine: STTEngine
    private let tracker: TranscriptionTracker
    private let focusManager: FocusManager?
    private let customDictionaryManager: CustomDictionaryManager?

    // MARK: – Configuration

    /// When `true`, the transcribed text is pasted into the frontmost app on stop.
    var autoInsertOnStop: Bool = false

    // MARK: – Private State

    private var transcriptionTask: Task<Void, Never>?
    private var captureResult: AudioCaptureResult?
    private let logger = Logger(subsystem: "com.voxium.app", category: "DictationSession")

    // MARK: – Init

    /// Creates a new dictation session with the given dependencies.
    ///
    /// - Parameters:
    ///   - audioCapture: The audio capture instance. Defaults to a new one.
    ///   - sttEngine: The STT engine. Defaults to a new one for the current locale.
    ///   - tracker: The transcription tracker. Defaults to a new one.
    ///   - focusManager: Optional focus manager for capturing/restoring app focus.
    ///   - customDictionaryManager: Optional dictionary manager for contextual strings.
    init(
        audioCapture: AudioCapture = AudioCapture(),
        sttEngine: STTEngine = STTEngine(),
        tracker: TranscriptionTracker = TranscriptionTracker(),
        focusManager: FocusManager? = nil,
        customDictionaryManager: CustomDictionaryManager? = nil
    ) {
        self.audioCapture = audioCapture
        self.sttEngine = sttEngine
        self.tracker = tracker
        self.focusManager = focusManager
        self.customDictionaryManager = customDictionaryManager
    }

    // MARK: – Public API

    /// Starts a new dictation session.
    ///
    /// Captures the currently focused application (via `FocusManager`), begins
    /// audio capture and speech recognition, and starts emitting live
    /// transcription updates.
    ///
    /// - Throws: `DictationSessionError` if prerequisites are not met.
    func start() async throws {
        guard state == .idle else {
            throw DictationSessionError.sessionAlreadyActive
        }

        // Reset state.
        liveTranscriptionText = ""
        liveConfidence = 0.0
        errorMessage = nil
        captureResult = nil
        tracker.reset()

        // Check microphone permission.
        let micAllowed = await AudioCapture.requestMicrophoneAccess()
        guard micAllowed else {
            state = .error
            errorMessage = DictationSessionError.microphonePermissionDenied.localizedDescription
            throw DictationSessionError.microphonePermissionDenied
        }

        // Check speech recognition permission.
        let speechStatus = await STTEngine.requestAuthorization()
        guard speechStatus == .authorized else {
            state = .error
            errorMessage = DictationSessionError.speechRecognitionDenied.localizedDescription
            throw DictationSessionError.speechRecognitionDenied
        }

        // Capture current focus so we can restore it later.
        focusManager?.captureActiveFrontApp()

        // Gather contextual strings from custom dictionaries.
        let contextualStrings = customDictionaryManager?.allActiveTerms() ?? []

        // Start recognition first so the stream is ready for buffers.
        let transcriptionStream: AsyncStream<TranscriptionUpdate>
        do {
            transcriptionStream = try sttEngine.startRecognition(
                contextualStrings: contextualStrings
            )
        } catch {
            state = .error
            errorMessage = error.localizedDescription
            throw DictationSessionError.recognitionStartFailed(detail: error.localizedDescription)
        }

        // Start audio capture, routing buffers to the STT engine.
        do {
            try audioCapture.start { [weak self] buffer, _ in
                self?.sttEngine.appendBuffer(buffer)
            }
        } catch {
            sttEngine.cancelRecognition()
            state = .error
            errorMessage = error.localizedDescription
            throw DictationSessionError.captureStartFailed(detail: error.localizedDescription)
        }

        state = .listening

        // Start consuming the transcription stream.
        transcriptionTask = Task { [weak self] in
            for await update in transcriptionStream {
                guard let self, !Task.isCancelled else { break }
                await self.handleTranscriptionUpdate(update)
            }
        }

        logger.info("Dictation session started.")
    }

    /// Stops the current dictation session and produces a `DictationResult`.
    ///
    /// Signals end-of-audio to the STT engine, waits for the final result,
    /// and builds the alignment index.
    ///
    /// - Returns: A `DictationResult` containing the transcription, audio, and alignment.
    /// - Throws: `DictationSessionError` if no session is active.
    @discardableResult
    func stop() async throws -> DictationResult {
        guard state == .listening else {
            throw DictationSessionError.sessionNotActive
        }

        state = .processing

        // Stop audio capture.
        let result: AudioCaptureResult
        do {
            result = try audioCapture.stop()
        } catch {
            state = .error
            errorMessage = error.localizedDescription
            throw error
        }
        captureResult = result

        // Signal end of audio to the recogniser.
        sttEngine.endAudio()

        // Give the transcription task a moment to receive the final result.
        // The task will finish when the stream ends.
        if let task = transcriptionTask {
            // Wait with a timeout.
            let timeoutTask = Task {
                try? await Task.sleep(for: .seconds(5))
            }
            _ = await Task {
                await withTaskGroup(of: Void.self) { group in
                    group.addTask { await task.value }
                    group.addTask { await timeoutTask.value }
                    // Return when either completes.
                    await group.next()
                    group.cancelAll()
                }
            }.value
        }

        transcriptionTask?.cancel()
        transcriptionTask = nil

        // Build the final result.
        let segments = tracker.currentSegments
        let text = tracker.currentText
        let confidence = tracker.averageConfidence
        let alignment = AudioTextAlignment.build(from: segments, fullText: text)

        state = .complete

        let dictationResult = DictationResult(
            text: text,
            audioURL: result.audioURL,
            duration: result.duration,
            segments: segments,
            alignment: alignment,
            confidence: confidence
        )

        logger.info("Dictation session complete. Duration: \(String(format: "%.1f", result.duration))s, Words: \(segments.count)")

        // Auto-insert if configured.
        if autoInsertOnStop, !text.isEmpty {
            await performAutoInsert(text: text)
        }

        return dictationResult
    }

    /// Cancels the current session without producing a result.
    func cancel() {
        guard state == .listening || state == .processing else { return }

        transcriptionTask?.cancel()
        transcriptionTask = nil

        sttEngine.cancelRecognition()
        _ = try? audioCapture.stop()

        state = .idle
        liveTranscriptionText = ""
        liveConfidence = 0.0
        tracker.reset()

        logger.info("Dictation session cancelled.")
    }

    // MARK: – Private Helpers

    /// Handles a transcription update by forwarding to the tracker and updating published state.
    private func handleTranscriptionUpdate(_ update: TranscriptionUpdate) {
        tracker.process(update)
        liveTranscriptionText = update.text
        liveConfidence = update.confidence
    }

    /// Pastes the transcribed text into the frontmost application using the clipboard.
    private func performAutoInsert(text: String) async {
        // Restore focus to the previously active app.
        focusManager?.restorePreviousFocus()

        // Small delay to allow focus switch to complete.
        try? await Task.sleep(for: .milliseconds(200))

        // Place text on the pasteboard and simulate Cmd+V.
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let source = CGEventSource(stateID: .combinedSessionState)

        // Key down: Cmd + V
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true)
        keyDown?.flags = .maskCommand
        keyDown?.post(tap: .cghidEventTap)

        // Key up: Cmd + V
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false)
        keyUp?.flags = .maskCommand
        keyUp?.post(tap: .cghidEventTap)

        logger.info("Auto-inserted transcribed text (\(text.count) characters).")
    }
}
