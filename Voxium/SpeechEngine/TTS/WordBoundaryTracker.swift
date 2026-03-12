// WordBoundaryTracker.swift
// Voxium – Phase 7 TTS Speech Engine
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import Combine

// MARK: - CurrentPosition

/// The current reading position expressed at every granularity level.
struct CurrentPosition: Sendable, Equatable {

    /// Index into the word boundaries array.
    var wordIndex: Int

    /// Index of the containing clause (from `GranularityMap`), or `nil`.
    var clauseIndex: Int?

    /// Index of the containing sentence, or `nil`.
    var sentenceIndex: Int?

    /// Index of the containing paragraph, or `nil`.
    var paragraphIndex: Int?

    /// Index of the containing bar, or `nil`.
    var barIndex: Int?

    /// Index of the containing ingot string entry, or `nil`.
    var ingotEntryIndex: Int?

    static let zero = CurrentPosition(wordIndex: 0)
}

// MARK: - WordBoundaryTracker

/// Polls the playback pipeline at ~60 Hz to determine which word is currently
/// being spoken, then emits `CurrentPosition` updates for UI highlighting.
///
/// Uses `DispatchSourceTimer` (the macOS-compatible alternative to
/// `CADisplayLink`) for high-frequency polling.
final class WordBoundaryTracker: @unchecked Sendable {

    // MARK: – Configuration

    /// Polling interval in seconds (~60 Hz).
    private static let pollInterval: TimeInterval = 1.0 / 60.0

    // MARK: – Dependencies

    /// The playback pipeline to poll for current sample position.
    private weak var pipeline: TTSPlaybackPipeline?

    // MARK: – State

    /// The word boundaries from the currently-playing rendered speech.
    private var wordBoundaries: [WordBoundary] = []

    /// The granularity map for structural lookups.
    private var granularityMap: GranularityMap?

    /// The high-frequency polling timer.
    private var timer: DispatchSourceTimer?

    /// Serial queue for timer callbacks.
    private let timerQueue = DispatchQueue(
        label: "com.voxium.wordBoundaryTracker",
        qos: .userInteractive
    )

    /// The last emitted word index, to avoid duplicate emissions.
    private var lastEmittedWordIndex: Int = -1

    /// Lock for thread-safe access.
    private let lock = NSLock()

    // MARK: – Publishers

    /// Current position subject.
    private let positionSubject = CurrentValueSubject<CurrentPosition, Never>(.zero)

    /// Publisher for the current position at word-level granularity.
    var positionPublisher: AnyPublisher<CurrentPosition, Never> {
        positionSubject
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    /// The most recently emitted position.
    var currentPosition: CurrentPosition {
        positionSubject.value
    }

    // MARK: – Init

    /// Creates a tracker bound to the given playback pipeline.
    ///
    /// - Parameter pipeline: The `TTSPlaybackPipeline` to poll for position.
    init(pipeline: TTSPlaybackPipeline) {
        self.pipeline = pipeline
    }

    deinit {
        stop()
    }

    // MARK: – Control

    /// Starts tracking with the given rendered speech and granularity map.
    ///
    /// - Parameters:
    ///   - renderedSpeech: The rendered speech whose word boundaries to track.
    ///   - granularityMap: Optional granularity map for structural position lookups.
    func start(renderedSpeech: RenderedSpeech, granularityMap: GranularityMap? = nil) {
        stop()

        lock.lock()
        self.wordBoundaries = renderedSpeech.wordBoundaries
        self.granularityMap = granularityMap
        self.lastEmittedWordIndex = -1
        lock.unlock()

        let source = DispatchSource.makeTimerSource(flags: .strict, queue: timerQueue)
        source.schedule(
            deadline: .now(),
            repeating: Self.pollInterval,
            leeway: .milliseconds(2)
        )
        source.setEventHandler { [weak self] in
            self?.poll()
        }

        lock.lock()
        self.timer = source
        lock.unlock()

        source.resume()
    }

    /// Stops tracking and releases the timer.
    func stop() {
        lock.lock()
        let existingTimer = timer
        timer = nil
        lastEmittedWordIndex = -1
        lock.unlock()

        existingTimer?.cancel()
    }

    // MARK: – Polling

    /// Called at ~60 Hz to determine the current word.
    private func poll() {
        guard let pipeline else { return }

        // Get the current sample offset from the playback pipeline.
        let samplePosition = pipeline.currentSamplePosition()

        // Ask the pipeline to update its own position publisher.
        pipeline.publishCurrentPosition()

        lock.lock()
        let boundaries = wordBoundaries
        let map = granularityMap
        let lastIndex = lastEmittedWordIndex
        lock.unlock()

        guard !boundaries.isEmpty else { return }

        // Binary search for the word boundary at or before the current sample.
        let wordIndex = binarySearchWordIndex(samplePosition: samplePosition, boundaries: boundaries)

        // Only emit if the word index has changed.
        guard wordIndex != lastIndex else { return }

        lock.lock()
        lastEmittedWordIndex = wordIndex
        lock.unlock()

        // Build the full position using the granularity map.
        let position: CurrentPosition
        if let map {
            let context = map.allContaining(wordIndex: wordIndex)
            position = CurrentPosition(
                wordIndex: context.wordIndex,
                clauseIndex: context.clauseIndex,
                sentenceIndex: context.sentenceIndex,
                paragraphIndex: context.paragraphIndex,
                barIndex: context.barIndex
            )
        } else {
            position = CurrentPosition(wordIndex: wordIndex)
        }

        positionSubject.send(position)
    }

    /// Binary searches the word boundaries array to find the index of the word
    /// that is currently being spoken at the given sample position.
    ///
    /// - Parameters:
    ///   - samplePosition: The current playback sample offset.
    ///   - boundaries: The sorted array of word boundaries.
    /// - Returns: The index of the active word boundary.
    private func binarySearchWordIndex(
        samplePosition: AVAudioFramePosition,
        boundaries: [WordBoundary]
    ) -> Int {
        // Find the last boundary whose sampleOffset <= samplePosition.
        var low = 0
        var high = boundaries.count - 1
        var result = 0

        while low <= high {
            let mid = (low + high) / 2
            if boundaries[mid].sampleOffset <= samplePosition {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        return result
    }
}
