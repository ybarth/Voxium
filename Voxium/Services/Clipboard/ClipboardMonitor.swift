// ClipboardMonitor.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import Combine

// MARK: - ClipboardContent

/// A snapshot of captured clipboard text along with its change count.
struct ClipboardContent: Sendable, Equatable {

    /// The text extracted from the pasteboard.
    let text: String

    /// The pasteboard change count when this content was captured.
    let changeCount: Int

    /// Timestamp of capture.
    let capturedAt: Date
}

// MARK: - ClipboardMonitor

/// Polls `NSPasteboard.general` at regular intervals and publishes new text
/// content through a Combine subject whenever the clipboard changes.
@MainActor
final class ClipboardMonitor: ObservableObject, @unchecked Sendable {

    // MARK: – Configuration

    /// Polling interval in seconds.
    private let pollInterval: TimeInterval

    // MARK: – Published State

    /// The most recently captured clipboard text.
    @Published private(set) var lastCapturedText: String?

    /// Whether the monitor is actively polling.
    @Published private(set) var isMonitoring: Bool = false

    // MARK: – Combine Output

    /// Publishes every newly detected clipboard text change.
    let clipboardTextSubject = PassthroughSubject<ClipboardContent, Never>()

    // MARK: – Private State

    /// The last observed change count from `NSPasteboard.general`.
    private var lastChangeCount: Int

    /// Timer that drives the polling loop.
    private var pollTimer: Timer?

    /// Hash of the last captured text, used to filter duplicates.
    private var lastTextHash: Int?

    // MARK: – Init

    /// Creates a new clipboard monitor.
    /// - Parameter pollInterval: How often to check the pasteboard (default 0.5 s).
    init(pollInterval: TimeInterval = 0.5) {
        self.pollInterval = pollInterval
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    // MARK: – Public API

    /// Begin polling the system pasteboard for changes.
    func start() {
        guard !isMonitoring else { return }
        isMonitoring = true

        // Seed with the current change count so we don't fire on stale content.
        lastChangeCount = NSPasteboard.general.changeCount

        pollTimer = Timer.scheduledTimer(
            withTimeInterval: pollInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPasteboard()
            }
        }

        // Ensure the timer fires even when menus are tracking.
        if let timer = pollTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    /// Stop polling.
    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        isMonitoring = false
    }

    // MARK: – Private

    /// Reads the pasteboard and publishes if the content is new.
    private func checkPasteboard() {
        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount

        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        guard let text = pasteboard.string(forType: .string),
              !text.isEmpty else {
            return
        }

        // Filter exact duplicates by content hash.
        let hash = text.hashValue
        guard hash != lastTextHash else { return }
        lastTextHash = hash

        lastCapturedText = text

        let content = ClipboardContent(
            text: text,
            changeCount: currentCount,
            capturedAt: Date()
        )

        clipboardTextSubject.send(content)
    }

    /// Call to stop monitoring and clean up resources.
    func shutdown() {
        stop()
    }
}
