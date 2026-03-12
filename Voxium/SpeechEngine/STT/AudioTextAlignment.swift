// AudioTextAlignment.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - AudioTextAlignment

/// Provides bidirectional indexing between text character positions and audio
/// timestamps, built from a sorted array of `TranscriptionSegment`.
///
/// Uses binary search on the sorted segment array for efficient lookups.
/// Build an instance after dictation completes using `build(from:fullText:)`.
struct AudioTextAlignment: Sendable {

    // MARK: – Internal Storage

    /// Sorted segments that form the alignment basis.
    private let segments: [TranscriptionSegment]

    /// Cumulative character offsets for each segment within the full text.
    /// `characterOffsets[i]` is the character position where `segments[i].text` starts.
    private let characterOffsets: [Int]

    /// The full transcription text.
    let fullText: String

    // MARK: – Init

    /// Creates an empty alignment with no segments.
    init() {
        self.segments = []
        self.characterOffsets = []
        self.fullText = ""
    }

    /// Creates an alignment from the given segments and full text.
    ///
    /// - Parameters:
    ///   - segments: Sorted `TranscriptionSegment` array (by `audioTimestamp`).
    ///   - fullText: The complete transcription text.
    private init(segments: [TranscriptionSegment], characterOffsets: [Int], fullText: String) {
        self.segments = segments
        self.characterOffsets = characterOffsets
        self.fullText = fullText
    }

    // MARK: – Factory

    /// Builds an alignment from a sorted array of transcription segments.
    ///
    /// Computes cumulative character offsets by concatenating segment texts
    /// with single-space separators.
    ///
    /// - Parameters:
    ///   - segments: Transcription segments sorted by `audioTimestamp`.
    ///   - fullText: Optional override for the full text. If `nil`, reconstructed from segments.
    /// - Returns: A fully built `AudioTextAlignment`.
    static func build(
        from segments: [TranscriptionSegment],
        fullText: String? = nil
    ) -> AudioTextAlignment {
        let sorted = segments.sorted { $0.audioTimestamp < $1.audioTimestamp }

        // Compute character offsets.
        var offsets: [Int] = []
        var runningOffset = 0
        for (index, segment) in sorted.enumerated() {
            offsets.append(runningOffset)
            runningOffset += segment.text.count
            // Add space separator between segments (except after the last).
            if index < sorted.count - 1 {
                runningOffset += 1
            }
        }

        let text = fullText ?? sorted.map(\.text).joined(separator: " ")

        return AudioTextAlignment(
            segments: sorted,
            characterOffsets: offsets,
            fullText: text
        )
    }

    // MARK: – Audio Time → Text Position

    /// Returns the character offset in the full text for the given audio time.
    ///
    /// - Parameter audioTime: The audio timestamp in seconds.
    /// - Returns: The character offset, or `nil` if no segment covers the given time.
    func textPosition(forAudioTime audioTime: TimeInterval) -> Int? {
        guard let index = segmentIndex(forAudioTime: audioTime) else { return nil }
        let segment = segments[index]

        // Interpolate within the segment based on time position.
        let segmentProgress = segment.duration > 0
            ? (audioTime - segment.audioTimestamp) / segment.duration
            : 0.0

        let charCount = segment.text.count
        let charOffset = Int(Double(charCount) * min(max(segmentProgress, 0), 1))

        return characterOffsets[index] + charOffset
    }

    /// Returns the audio timestamp for the given character position in the full text.
    ///
    /// - Parameter textPosition: The character offset within `fullText`.
    /// - Returns: The interpolated audio timestamp, or `nil` if position is out of range.
    func audioTime(forTextPosition textPosition: Int) -> TimeInterval? {
        guard let index = segmentIndex(forTextPosition: textPosition) else { return nil }
        let segment = segments[index]
        let baseOffset = characterOffsets[index]

        // Interpolate within the segment.
        let charCount = max(segment.text.count, 1)
        let charProgress = Double(textPosition - baseOffset) / Double(charCount)
        let clampedProgress = min(max(charProgress, 0), 1)

        return segment.audioTimestamp + segment.duration * clampedProgress
    }

    // MARK: – Word-Level Indexing

    /// Returns the word (segment) index for the given audio time.
    ///
    /// - Parameter audioTime: The audio timestamp in seconds.
    /// - Returns: The index into the segments array, or `nil` if out of range.
    func wordIndex(forAudioTime audioTime: TimeInterval) -> Int? {
        segmentIndex(forAudioTime: audioTime)
    }

    /// Returns the audio time range for the word at the given index.
    ///
    /// - Parameter wordIndex: The index into the segments array.
    /// - Returns: The time range, or `nil` if the index is out of bounds.
    func audioTimeRange(forWordIndex wordIndex: Int) -> Range<TimeInterval>? {
        guard wordIndex >= 0, wordIndex < segments.count else { return nil }
        let segment = segments[wordIndex]
        return segment.audioTimestamp ..< (segment.audioTimestamp + segment.duration)
    }

    /// The total number of aligned words (segments).
    var wordCount: Int {
        segments.count
    }

    /// Returns the text for the word at the given index.
    func word(at index: Int) -> String? {
        guard index >= 0, index < segments.count else { return nil }
        return segments[index].text
    }

    /// Returns the character range within `fullText` for the word at the given index.
    func characterRange(forWordIndex wordIndex: Int) -> Range<Int>? {
        guard wordIndex >= 0, wordIndex < segments.count else { return nil }
        let start = characterOffsets[wordIndex]
        let end = start + segments[wordIndex].text.count
        return start ..< end
    }

    // MARK: – Private: Binary Search

    /// Binary search for the segment index whose time range contains `audioTime`.
    private func segmentIndex(forAudioTime audioTime: TimeInterval) -> Int? {
        guard !segments.isEmpty else { return nil }

        var lo = 0
        var hi = segments.count - 1

        while lo <= hi {
            let mid = (lo + hi) / 2
            let seg = segments[mid]
            let segEnd = seg.audioTimestamp + seg.duration

            if audioTime < seg.audioTimestamp {
                hi = mid - 1
            } else if audioTime >= segEnd {
                lo = mid + 1
            } else {
                return mid
            }
        }

        // Clamp to nearest segment if between gaps.
        if lo >= segments.count {
            return segments.count - 1
        }
        return lo
    }

    /// Binary search for the segment index whose character range contains `textPosition`.
    private func segmentIndex(forTextPosition textPosition: Int) -> Int? {
        guard !segments.isEmpty, !characterOffsets.isEmpty else { return nil }
        guard textPosition >= 0 else { return nil }

        var lo = 0
        var hi = segments.count - 1

        while lo <= hi {
            let mid = (lo + hi) / 2
            let segStart = characterOffsets[mid]
            let segEnd = segStart + segments[mid].text.count

            if textPosition < segStart {
                hi = mid - 1
            } else if textPosition >= segEnd {
                lo = mid + 1
            } else {
                return mid
            }
        }

        // Clamp.
        if lo >= segments.count {
            return segments.count - 1
        }
        return lo
    }
}
