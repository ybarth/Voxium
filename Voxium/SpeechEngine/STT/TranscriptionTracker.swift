// TranscriptionTracker.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - TranscriptionTracker

/// Processes partial and final transcription updates from the STT engine,
/// maintaining a sorted array of `TranscriptionSegment` values with per-word
/// timing data for audio-text alignment.
///
/// As partial results arrive, the tracker replaces segments whose timestamps
/// overlap with newly recognised portions, keeping the segment array consistent
/// with the latest recognition output.
final class TranscriptionTracker: @unchecked Sendable {

    // MARK: – Private State

    /// The current sorted array of transcription segments.
    private var segments: [TranscriptionSegment] = []

    /// Lock for thread-safe segment access.
    private let lock = NSLock()

    private let logger = Logger(subsystem: "com.voxium.app", category: "TranscriptionTracker")

    // MARK: – Public API

    /// Returns a snapshot of the current segments, sorted by `audioTimestamp`.
    var currentSegments: [TranscriptionSegment] {
        lock.lock()
        let snapshot = segments
        lock.unlock()
        return snapshot
    }

    /// The current full transcription text assembled from segments.
    var currentText: String {
        lock.lock()
        let text = segments.map(\.text).joined(separator: " ")
        lock.unlock()
        return text
    }

    /// The total number of tracked segments.
    var segmentCount: Int {
        lock.lock()
        let count = segments.count
        lock.unlock()
        return count
    }

    /// Processes a `TranscriptionUpdate`, replacing overlapping segments with
    /// the latest recognition data.
    ///
    /// For partial results, segments whose timestamps fall within the range
    /// of the new update are replaced. For final results, the entire segment
    /// array is replaced with the definitive set.
    ///
    /// - Parameter update: The transcription update from the STT engine.
    func process(_ update: TranscriptionUpdate) {
        lock.lock()
        defer { lock.unlock() }

        if update.isFinal {
            // Final result: replace the entire segment array.
            segments = update.segments.sorted { $0.audioTimestamp < $1.audioTimestamp }
            logger.info("Final transcription: \(update.segments.count) segments")
            return
        }

        // Partial result: determine the time range covered by the new segments.
        guard let firstNew = update.segments.first,
              let lastNew = update.segments.last else {
            return
        }

        let newStartTime = firstNew.audioTimestamp
        let newEndTime = lastNew.audioTimestamp + lastNew.duration

        // Remove existing segments that overlap with the new range.
        segments.removeAll { existing in
            let existingEnd = existing.audioTimestamp + existing.duration
            // Overlap check: segments overlap if they don't NOT overlap.
            return existing.audioTimestamp < newEndTime && existingEnd > newStartTime
        }

        // Insert new segments.
        segments.append(contentsOf: update.segments)

        // Re-sort by timestamp.
        segments.sort { $0.audioTimestamp < $1.audioTimestamp }
    }

    /// Resets all tracked segments.
    func reset() {
        lock.lock()
        segments = []
        lock.unlock()
    }

    // MARK: – Query Helpers

    /// Returns the segment at the given index, or `nil` if out of bounds.
    func segment(at index: Int) -> TranscriptionSegment? {
        lock.lock()
        defer { lock.unlock() }
        guard index >= 0, index < segments.count else { return nil }
        return segments[index]
    }

    /// Returns the segment whose time range contains the given audio timestamp.
    ///
    /// - Parameter audioTime: The audio time in seconds.
    /// - Returns: The matching segment, or `nil` if no segment covers that time.
    func segment(atAudioTime audioTime: TimeInterval) -> TranscriptionSegment? {
        lock.lock()
        let snapshot = segments
        lock.unlock()

        // Binary search for efficiency on sorted array.
        var lo = 0
        var hi = snapshot.count - 1

        while lo <= hi {
            let mid = (lo + hi) / 2
            let seg = snapshot[mid]
            let segEnd = seg.audioTimestamp + seg.duration

            if audioTime < seg.audioTimestamp {
                hi = mid - 1
            } else if audioTime >= segEnd {
                lo = mid + 1
            } else {
                return seg
            }
        }

        return nil
    }

    /// Returns all segments with confidence below the given threshold.
    ///
    /// - Parameter threshold: The minimum acceptable confidence (0.0 to 1.0).
    /// - Returns: Segments with confidence below the threshold.
    func lowConfidenceSegments(below threshold: Float = 0.5) -> [TranscriptionSegment] {
        lock.lock()
        let snapshot = segments
        lock.unlock()

        return snapshot.filter { $0.confidence < threshold }
    }

    /// Returns the total duration covered by all segments.
    var totalDuration: TimeInterval {
        lock.lock()
        defer { lock.unlock() }
        guard let first = segments.first, let last = segments.last else { return 0 }
        return (last.audioTimestamp + last.duration) - first.audioTimestamp
    }

    /// Returns the average confidence across all segments.
    var averageConfidence: Float {
        lock.lock()
        let snapshot = segments
        lock.unlock()

        guard !snapshot.isEmpty else { return 0 }
        return snapshot.reduce(Float(0)) { $0 + $1.confidence } / Float(snapshot.count)
    }
}
