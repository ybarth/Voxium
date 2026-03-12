// FocusManager.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import Combine

// MARK: - FocusManager

/// Tracks the frontmost application so Voxium can restore focus after
/// performing overlay actions (dictation, playback controls, etc.).
@MainActor
final class FocusManager: @unchecked Sendable {

    // MARK: – Configuration

    /// Maximum number of retry attempts when restoring focus.
    private let maxRetries: Int = 3

    /// Delay between activation retries (seconds).
    private let retryDelay: TimeInterval = 0.05  // 50 ms

    /// Minimum interval between successive focus-restore calls (seconds).
    private let debounceThreshold: TimeInterval = 0.2  // 200 ms

    // MARK: – State

    /// PID of the application that was frontmost before Voxium appeared.
    private(set) var previouslyActivePID: pid_t = 0

    /// Timestamp of the last successful focus restoration.
    private var lastRestoreTime: Date = .distantPast

    /// Workspace notification observer token.
    private var activationObserver: (any NSObjectProtocol)?

    /// Own bundle identifier, cached once.
    private let ownBundleID: String = Bundle.main.bundleIdentifier ?? "com.voxium.app"

    // MARK: – Public API

    /// Start observing application activation events.
    func startObserving() {
        captureActiveFrontApp()

        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            // Extract the app info on the callback queue before crossing isolation.
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let bundleID = app.bundleIdentifier
            let pid = app.processIdentifier
            self.handleActivation(bundleID: bundleID, pid: pid)
        }
    }

    /// Stop observing and release resources.
    func stopObserving() {
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            activationObserver = nil
        }
    }

    /// Snapshot the currently frontmost application's PID.
    /// Call this right before showing any Voxium overlay.
    func captureActiveFrontApp() {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != ownBundleID else {
            return
        }
        previouslyActivePID = front.processIdentifier
    }

    /// Restore focus to the previously active application.
    /// - Parameter delay: Optional initial delay before attempting restoration (seconds).
    func restorePreviousFocus(delay: TimeInterval = 0) {
        // Debounce rapid calls.
        guard Date().timeIntervalSince(lastRestoreTime) >= debounceThreshold else { return }
        guard previouslyActivePID != 0 else { return }

        let targetPID = previouslyActivePID

        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.attemptActivation(pid: targetPID, remainingRetries: self?.maxRetries ?? 3)
            }
        } else {
            attemptActivation(pid: targetPID, remainingRetries: maxRetries)
        }
    }

    // MARK: – Private

    /// Recursive activation with retry logic.
    private func attemptActivation(pid: pid_t, remainingRetries: Int) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }

        let activated = app.activate()
        if activated {
            lastRestoreTime = Date()
            return
        }

        if remainingRetries > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + retryDelay) { [weak self] in
                self?.attemptActivation(pid: pid, remainingRetries: remainingRetries - 1)
            }
        }
    }

    /// Handles workspace activation to keep `previouslyActivePID` current.
    private func handleActivation(bundleID: String?, pid: pid_t) {
        // Ignore our own activation – we only care about *other* apps.
        guard bundleID != ownBundleID else { return }

        // Update the stored PID so we always know the last "real" frontmost app.
        previouslyActivePID = pid
    }

    /// Call to clean up the notification observer before releasing.
    func shutdown() {
        stopObserving()
    }
}
