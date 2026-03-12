// TTSRenderer.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Combine

// MARK: - WordBoundary

/// A single word's position within rendered audio.
struct WordBoundary: Codable, Hashable, Sendable {

    /// The word text.
    var word: String

    /// Character range within the source text (startIndex ..< endIndex).
    var characterRange: Range<Int>

    /// Sample offset within the rendered PCM buffer where this word begins.
    var sampleOffset: AVAudioFramePosition
}

// MARK: - RenderedSpeech

/// The product of offline TTS rendering: audio data plus word-level timing.
struct RenderedSpeech: @unchecked Sendable {

    /// The rendered PCM audio buffer.
    let audioBuffer: AVAudioPCMBuffer

    /// Word-level timing boundaries, ordered by sampleOffset.
    let wordBoundaries: [WordBoundary]

    /// The audio format of the rendered buffer.
    let format: AVAudioFormat

    /// Total duration in seconds.
    var duration: TimeInterval {
        Double(audioBuffer.frameLength) / format.sampleRate
    }
}

// MARK: - TTSRendererError

/// Errors thrown by `TTSRenderer`.
enum TTSRendererError: Error, Sendable, LocalizedError {
    case renderingFailed(detail: String)
    case voiceNotAvailable(identifier: String)
    case emptyText
    case bufferAllocationFailed
    case renderingTimedOut
    case concatenationFailed(detail: String)

    var errorDescription: String? {
        switch self {
        case .renderingFailed(let detail):
            "TTS rendering failed: \(detail)"
        case .voiceNotAvailable(let identifier):
            "Voice not available: \(identifier)"
        case .emptyText:
            "Cannot render empty text"
        case .bufferAllocationFailed:
            "Failed to allocate audio buffer"
        case .renderingTimedOut:
            "TTS rendering timed out"
        case .concatenationFailed(let detail):
            "Buffer concatenation failed: \(detail)"
        }
    }
}

// MARK: - VoiceSettings

/// Settings to apply to an individual utterance for rendering.
struct VoiceSettings: Codable, Hashable, Sendable {
    var voiceIdentifier: String?
    var rate: Float
    var pitchMultiplier: Float
    var volume: Float

    init(
        voiceIdentifier: String? = nil,
        rate: Float = AVSpeechUtteranceDefaultSpeechRate,
        pitchMultiplier: Float = 1.0,
        volume: Float = 1.0
    ) {
        self.voiceIdentifier = voiceIdentifier
        self.rate = rate
        self.pitchMultiplier = pitchMultiplier
        self.volume = volume
    }
}

// MARK: - SegmentedText

/// A text segment paired with voice settings, for multi-voice rendering.
struct SegmentedText: Sendable {
    var text: String
    var characterOffset: Int
    var voiceSettings: VoiceSettings

    init(text: String, characterOffset: Int = 0, voiceSettings: VoiceSettings = VoiceSettings()) {
        self.text = text
        self.characterOffset = characterOffset
        self.voiceSettings = voiceSettings
    }
}

// MARK: - TTSRenderer

/// Offline TTS renderer using `AVSpeechSynthesizer.write(_:toBufferCallback:)`.
///
/// Renders text to PCM buffers and collects word boundary markers from
/// `AVSpeechSynthesizerDelegate` callbacks.
final class TTSRenderer: NSObject, @unchecked Sendable {

    // MARK: – Private State

    /// The synthesizer instance used for offline rendering.
    private let synthesizer = AVSpeechSynthesizer()

    /// Collected PCM buffers during a single render pass.
    private var collectedBuffers: [AVAudioPCMBuffer] = []

    /// Collected word boundary markers during a single render pass.
    private var collectedBoundaries: [WordBoundary] = []

    /// Running byte count for computing sample offsets from byteSampleOffset.
    private var accumulatedSampleCount: AVAudioFramePosition = 0

    /// The source text of the current render pass, for extracting word substrings.
    private var currentSourceText: String = ""

    /// Character offset of the current segment within the full source text.
    private var currentCharacterOffset: Int = 0

    /// Continuation for bridging delegate callbacks to async/await.
    private var renderContinuation: CheckedContinuation<Void, Error>?

    /// Lock for thread-safe access to mutable state.
    private let lock = NSLock()

    /// Timeout for a single render operation.
    private let renderTimeout: TimeInterval = 60.0

    // MARK: – Init

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: – Public API

    /// Renders a single text with the given voice settings.
    ///
    /// - Parameters:
    ///   - text: The text to render.
    ///   - voice: Optional voice identifier (e.g. `com.apple.voice.compact.en-US.Samantha`).
    ///   - rate: Speech rate (0.0 to 1.0, where `AVSpeechUtteranceDefaultSpeechRate` is normal).
    /// - Returns: A `RenderedSpeech` containing the audio buffer and word boundaries.
    func render(
        text: String,
        voice: String? = nil,
        rate: Float = AVSpeechUtteranceDefaultSpeechRate
    ) async throws -> RenderedSpeech {
        let settings = VoiceSettings(voiceIdentifier: voice, rate: rate)
        let segment = SegmentedText(text: text, characterOffset: 0, voiceSettings: settings)
        return try await renderSegments([segment])
    }

    /// Renders multiple text segments with potentially different voices,
    /// concatenating them into a single `RenderedSpeech`.
    ///
    /// - Parameter segments: Ordered array of text segments with voice settings.
    /// - Returns: A single `RenderedSpeech` with concatenated audio and merged boundaries.
    func renderSegments(_ segments: [SegmentedText]) async throws -> RenderedSpeech {
        guard !segments.isEmpty else {
            throw TTSRendererError.emptyText
        }

        guard segments.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw TTSRendererError.emptyText
        }

        var allBuffers: [AVAudioPCMBuffer] = []
        var allBoundaries: [WordBoundary] = []
        var runningFrameCount: AVAudioFramePosition = 0
        var commonFormat: AVAudioFormat?

        for segment in segments {
            let trimmed = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            let (buffers, boundaries) = try await renderSingleUtterance(
                text: segment.text,
                characterOffset: segment.characterOffset,
                settings: segment.voiceSettings
            )

            // Adjust boundaries for concatenation offset.
            let offsetBoundaries = boundaries.map { boundary in
                WordBoundary(
                    word: boundary.word,
                    characterRange: boundary.characterRange,
                    sampleOffset: boundary.sampleOffset + runningFrameCount
                )
            }

            for buffer in buffers {
                runningFrameCount += AVAudioFramePosition(buffer.frameLength)
                if commonFormat == nil {
                    commonFormat = buffer.format
                }
            }

            allBuffers.append(contentsOf: buffers)
            allBoundaries.append(contentsOf: offsetBoundaries)
        }

        guard let format = commonFormat else {
            throw TTSRendererError.renderingFailed(detail: "No audio format produced")
        }

        let concatenated = try concatenateBuffers(allBuffers, format: format)

        return RenderedSpeech(
            audioBuffer: concatenated,
            wordBoundaries: allBoundaries,
            format: format
        )
    }

    // MARK: – Private Rendering

    /// Renders a single utterance and returns the collected buffers and boundaries.
    private func renderSingleUtterance(
        text: String,
        characterOffset: Int,
        settings: VoiceSettings
    ) async throws -> ([AVAudioPCMBuffer], [WordBoundary]) {

        // Reset state.
        lock.withLock {
            collectedBuffers = []
            collectedBoundaries = []
            accumulatedSampleCount = 0
            currentSourceText = text
            currentCharacterOffset = characterOffset
        }

        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = settings.rate
        utterance.pitchMultiplier = settings.pitchMultiplier
        utterance.volume = settings.volume

        if let voiceID = settings.voiceIdentifier {
            guard let voice = AVSpeechSynthesisVoice(identifier: voiceID) else {
                throw TTSRendererError.voiceNotAvailable(identifier: voiceID)
            }
            utterance.voice = voice
        } else {
            // Use the default voice for the current locale.
            utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.language.languageCode?.identifier ?? "en-US")
        }

        // Perform offline rendering.
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            lock.withLock {
                renderContinuation = continuation
            }

            synthesizer.write(utterance) { [weak self] (buffer: AVAudioBuffer) in
                guard let self else { return }
                guard let pcmBuffer = buffer as? AVAudioPCMBuffer else { return }

                // AVSpeechSynthesizer may deliver zero-length trailing buffers.
                guard pcmBuffer.frameLength > 0 else { return }

                self.lock.lock()
                self.collectedBuffers.append(pcmBuffer)
                self.accumulatedSampleCount += AVAudioFramePosition(pcmBuffer.frameLength)
                self.lock.unlock()
            }
        }

        let (buffers, boundaries) = lock.withLock {
            (collectedBuffers, collectedBoundaries)
        }

        return (buffers, boundaries)
    }

    /// Concatenates multiple PCM buffers into a single buffer.
    private func concatenateBuffers(
        _ buffers: [AVAudioPCMBuffer],
        format: AVAudioFormat
    ) throws -> AVAudioPCMBuffer {
        let totalFrames = buffers.reduce(AVAudioFrameCount(0)) { $0 + $1.frameLength }

        guard totalFrames > 0 else {
            throw TTSRendererError.renderingFailed(detail: "No audio frames produced")
        }

        guard let concatenated = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames) else {
            throw TTSRendererError.bufferAllocationFailed
        }

        var writeOffset: AVAudioFrameCount = 0

        for buffer in buffers {
            guard buffer.frameLength > 0 else { continue }

            let channelCount = Int(format.channelCount)
            for channel in 0 ..< channelCount {
                guard let src = buffer.floatChannelData?[channel],
                      let dst = concatenated.floatChannelData?[channel] else {
                    throw TTSRendererError.concatenationFailed(
                        detail: "Missing channel data for channel \(channel)"
                    )
                }
                dst.advanced(by: Int(writeOffset))
                    .update(from: src, count: Int(buffer.frameLength))
            }
            writeOffset += buffer.frameLength
        }

        concatenated.frameLength = totalFrames
        return concatenated
    }
}

// MARK: - AVSpeechSynthesizerDelegate

extension TTSRenderer: AVSpeechSynthesizerDelegate {

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        lock.lock()
        let sourceText = currentSourceText
        let charOffset = currentCharacterOffset
        let sampleCount = accumulatedSampleCount
        lock.unlock()

        let nsString = sourceText as NSString
        guard characterRange.location + characterRange.length <= nsString.length else { return }

        let word = nsString.substring(with: characterRange)
        let globalStart = charOffset + characterRange.location
        let globalEnd = globalStart + characterRange.length

        let boundary = WordBoundary(
            word: word,
            characterRange: globalStart ..< globalEnd,
            sampleOffset: sampleCount
        )

        lock.lock()
        collectedBoundaries.append(boundary)
        lock.unlock()
    }

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        lock.lock()
        let continuation = renderContinuation
        renderContinuation = nil
        lock.unlock()

        continuation?.resume(returning: ())
    }

    func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        lock.lock()
        let continuation = renderContinuation
        renderContinuation = nil
        lock.unlock()

        continuation?.resume(throwing: TTSRendererError.renderingFailed(detail: "Utterance was cancelled"))
    }
}
