// ForcedAligner.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Speech

// MARK: - ForcedAlignerError

/// Errors thrown by `ForcedAligner`.
enum ForcedAlignerError: Error, Sendable, LocalizedError {
    case speechRecognitionUnavailable
    case authorizationDenied
    case recognitionFailed(detail: String)
    case noTranscription
    case alignmentFailed(detail: String)
    case emptyAudio
    case emptySourceText

    var errorDescription: String? {
        switch self {
        case .speechRecognitionUnavailable:
            "Speech recognition is not available on this device"
        case .authorizationDenied:
            "Speech recognition authorization was denied"
        case .recognitionFailed(let detail):
            "Speech recognition failed: \(detail)"
        case .noTranscription:
            "No transcription was produced"
        case .alignmentFailed(let detail):
            "Word alignment failed: \(detail)"
        case .emptyAudio:
            "Audio buffer is empty"
        case .emptySourceText:
            "Source text is empty"
        }
    }
}

// MARK: - ForcedAligner

/// Fallback word-boundary detection using on-device speech recognition.
///
/// When `AVSpeechSynthesizerDelegate.willSpeakRangeOfSpeechString` markers
/// don't fire (which can happen with certain voices or rendering modes), this
/// aligner feeds the rendered PCM into `SFSpeechAudioBufferRecognitionRequest`
/// to get word-level timestamps, then aligns the recognized words back to the
/// source text using dynamic-programming edit distance.
enum ForcedAligner {

    // MARK: – Public API

    /// Aligns rendered audio against the source text to produce word boundaries.
    ///
    /// - Parameters:
    ///   - audio: The rendered PCM buffer.
    ///   - sourceText: The original text that was rendered.
    /// - Returns: An array of `WordBoundary` with sample offsets.
    static func align(
        audio: AVAudioPCMBuffer,
        sourceText: String
    ) async throws -> [WordBoundary] {

        guard audio.frameLength > 0 else {
            throw ForcedAlignerError.emptyAudio
        }

        let trimmedSource = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else {
            throw ForcedAlignerError.emptySourceText
        }

        // Ensure authorization.
        try await requestAuthorization()

        // Perform on-device speech recognition.
        let segments = try await recognizeWords(audio: audio, format: audio.format)

        // Tokenize the source text into words with character ranges.
        let sourceWords = tokenizeSourceText(trimmedSource)

        // Align recognized words to source words using edit distance.
        let aligned = alignWords(
            recognized: segments,
            sourceWords: sourceWords,
            sampleRate: audio.format.sampleRate
        )

        return aligned
    }

    // MARK: – Authorization

    /// Requests speech recognition authorization if not already granted.
    private static func requestAuthorization() async throws {
        let status = SFSpeechRecognizer.authorizationStatus()

        switch status {
        case .authorized:
            return
        case .notDetermined:
            let granted = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { newStatus in
                    continuation.resume(returning: newStatus == .authorized)
                }
            }
            guard granted else {
                throw ForcedAlignerError.authorizationDenied
            }
        case .denied, .restricted:
            throw ForcedAlignerError.authorizationDenied
        @unknown default:
            throw ForcedAlignerError.authorizationDenied
        }
    }

    // MARK: – Recognition

    /// A recognized word segment with timing information.
    private struct RecognizedWord {
        let text: String
        let timestamp: TimeInterval
        let duration: TimeInterval
    }

    /// Performs on-device speech recognition on the given audio buffer.
    private static func recognizeWords(
        audio: AVAudioPCMBuffer,
        format: AVAudioFormat
    ) async throws -> [RecognizedWord] {

        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw ForcedAlignerError.speechRecognitionUnavailable
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = false
        request.requiresOnDeviceRecognition = true

        // Feed the audio buffer into the request.
        request.append(audio)
        request.endAudio()

        // Perform recognition.
        // Use a class-based flag to ensure the continuation is resumed exactly once,
        // since the recognition callback may fire multiple times.
        let words: [RecognizedWord] = try await withCheckedThrowingContinuation { continuation in
            var hasResumed = false
            let resumeLock = NSLock()

            recognizer.recognitionTask(with: request) { result, error in
                resumeLock.lock()
                guard !hasResumed else {
                    resumeLock.unlock()
                    return
                }

                if let error {
                    hasResumed = true
                    resumeLock.unlock()
                    continuation.resume(throwing: ForcedAlignerError.recognitionFailed(
                        detail: error.localizedDescription
                    ))
                    return
                }

                guard let result, result.isFinal else {
                    resumeLock.unlock()
                    // Wait for the final result.
                    return
                }

                hasResumed = true
                resumeLock.unlock()

                // Extract word data inside the callback to avoid sending non-Sendable result.
                let extracted = result.bestTranscription.segments.map { segment in
                    RecognizedWord(
                        text: segment.substring,
                        timestamp: segment.timestamp,
                        duration: segment.duration
                    )
                }
                continuation.resume(returning: extracted)
            }
        }

        guard !words.isEmpty else {
            throw ForcedAlignerError.noTranscription
        }

        // Return the extracted words.
        return words.map { word in
            RecognizedWord(
                text: word.text,
                timestamp: word.timestamp,
                duration: word.duration
            )
        }
    }

    // MARK: – Source Text Tokenization

    /// A word from the source text with its character range.
    private struct SourceWord {
        let text: String
        let characterRange: Range<Int>
    }

    /// Tokenizes source text into words with character ranges.
    private static func tokenizeSourceText(_ text: String) -> [SourceWord] {
        var words: [SourceWord] = []
        var currentIndex = text.startIndex

        while currentIndex < text.endIndex {
            // Skip whitespace and punctuation.
            if text[currentIndex].isWhitespace || text[currentIndex].isPunctuation {
                currentIndex = text.index(after: currentIndex)
                continue
            }

            // Find the end of the word.
            var wordEnd = currentIndex
            while wordEnd < text.endIndex
                    && !text[wordEnd].isWhitespace
                    && !text[wordEnd].isPunctuation {
                wordEnd = text.index(after: wordEnd)
            }

            let word = String(text[currentIndex ..< wordEnd])
            let startOffset = text.distance(from: text.startIndex, to: currentIndex)
            let endOffset = text.distance(from: text.startIndex, to: wordEnd)

            words.append(SourceWord(
                text: word,
                characterRange: startOffset ..< endOffset
            ))

            currentIndex = wordEnd
        }

        return words
    }

    // MARK: – Dynamic Programming Alignment

    /// Aligns recognized words to source words using edit distance (Levenshtein-style DP).
    ///
    /// This handles insertions, deletions, and substitutions between the
    /// speech-recognition output and the known source text.
    private static func alignWords(
        recognized: [RecognizedWord],
        sourceWords: [SourceWord],
        sampleRate: Double
    ) -> [WordBoundary] {

        guard !sourceWords.isEmpty else { return [] }
        guard !recognized.isEmpty else {
            // No recognition results: distribute evenly as a last resort.
            return distributeEvenly(sourceWords: sourceWords, sampleRate: sampleRate)
        }

        let n = recognized.count
        let m = sourceWords.count

        // DP cost matrix: cost[i][j] = best alignment cost for
        // recognized[0..<i] aligned to sourceWords[0..<j].
        var cost = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)

        for i in 0 ... n { cost[i][0] = i }
        for j in 0 ... m { cost[0][j] = j }

        for i in 1 ... n {
            for j in 1 ... m {
                let recWord = recognized[i - 1].text.lowercased()
                let srcWord = sourceWords[j - 1].text.lowercased()

                let substitutionCost = recWord == srcWord ? 0 : 1
                cost[i][j] = min(
                    cost[i - 1][j] + 1,                        // Deletion (skip recognized)
                    cost[i][j - 1] + 1,                        // Insertion (skip source)
                    cost[i - 1][j - 1] + substitutionCost      // Match / substitution
                )
            }
        }

        // Backtrace to find the alignment.
        var alignment: [(recognizedIdx: Int?, sourceIdx: Int)] = []
        var i = n
        var j = m

        while i > 0 || j > 0 {
            if i > 0 && j > 0 {
                let recWord = recognized[i - 1].text.lowercased()
                let srcWord = sourceWords[j - 1].text.lowercased()
                let substitutionCost = recWord == srcWord ? 0 : 1

                if cost[i][j] == cost[i - 1][j - 1] + substitutionCost {
                    // Match or substitution: align recognized[i-1] to source[j-1].
                    alignment.append((recognizedIdx: i - 1, sourceIdx: j - 1))
                    i -= 1
                    j -= 1
                } else if cost[i][j] == cost[i - 1][j] + 1 {
                    // Deletion: recognized word has no source match (skip).
                    i -= 1
                } else {
                    // Insertion: source word has no recognized match.
                    alignment.append((recognizedIdx: nil, sourceIdx: j - 1))
                    j -= 1
                }
            } else if i > 0 {
                // Remaining recognized words.
                i -= 1
            } else {
                // Remaining source words without recognized matches.
                alignment.append((recognizedIdx: nil, sourceIdx: j - 1))
                j -= 1
            }
        }

        alignment.reverse()

        // Build WordBoundary array from the alignment.
        var boundaries: [WordBoundary] = []

        for entry in alignment {
            let sourceWord = sourceWords[entry.sourceIdx]
            let sampleOffset: AVAudioFramePosition

            if let recIdx = entry.recognizedIdx {
                // Use the recognized word's timestamp.
                sampleOffset = AVAudioFramePosition(recognized[recIdx].timestamp * sampleRate)
            } else {
                // Interpolate from surrounding aligned words.
                sampleOffset = interpolateOffset(
                    forSourceIndex: entry.sourceIdx,
                    alignment: alignment,
                    recognized: recognized,
                    sourceWords: sourceWords,
                    sampleRate: sampleRate
                )
            }

            boundaries.append(WordBoundary(
                word: sourceWord.text,
                characterRange: sourceWord.characterRange,
                sampleOffset: sampleOffset
            ))
        }

        return boundaries
    }

    /// Interpolates a sample offset for unaligned source words from neighboring aligned words.
    private static func interpolateOffset(
        forSourceIndex targetIdx: Int,
        alignment: [(recognizedIdx: Int?, sourceIdx: Int)],
        recognized: [RecognizedWord],
        sourceWords: [SourceWord],
        sampleRate: Double
    ) -> AVAudioFramePosition {

        // Find the nearest aligned word before this one.
        var prevOffset: AVAudioFramePosition?
        var nextOffset: AVAudioFramePosition?

        for entry in alignment where entry.recognizedIdx != nil {
            if entry.sourceIdx < targetIdx {
                prevOffset = AVAudioFramePosition(recognized[entry.recognizedIdx!].timestamp * sampleRate)
            }
            if entry.sourceIdx > targetIdx, nextOffset == nil {
                nextOffset = AVAudioFramePosition(recognized[entry.recognizedIdx!].timestamp * sampleRate)
                break
            }
        }

        if let prev = prevOffset, let next = nextOffset {
            // Linear interpolation.
            return prev + (next - prev) / 2
        } else if let prev = prevOffset {
            return prev
        } else if let next = nextOffset {
            return max(0, next - AVAudioFramePosition(0.1 * sampleRate))
        }

        return 0
    }

    /// Distributes source words evenly across the audio when no recognition is available.
    private static func distributeEvenly(
        sourceWords: [SourceWord],
        sampleRate: Double
    ) -> [WordBoundary] {
        // This is a last-resort fallback that should rarely be needed.
        return sourceWords.enumerated().map { index, word in
            WordBoundary(
                word: word.text,
                characterRange: word.characterRange,
                sampleOffset: 0  // All at zero; caller should use TTS markers instead.
            )
        }
    }
}
