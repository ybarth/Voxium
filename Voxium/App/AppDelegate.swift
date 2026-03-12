// AppDelegate.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import Combine

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate, @unchecked Sendable {

    /// Shared focus manager used across the app.
    private(set) var focusManager: FocusManager?

    // MARK: – Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        // TODO: Switch back to .accessory for production – using .regular temporarily
        // so the app is visible in Dock during development.
        NSApplication.shared.setActivationPolicy(.regular)

        // Initialise the focus manager so it starts tracking the frontmost app.
        focusManager = FocusManager()
        focusManager?.startObserving()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Allow subsystems to perform graceful teardown here in later phases.
        // For now, terminate immediately.
        focusManager?.stopObserving()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Final cleanup hook – reserved for Phase 2+.
    }
}
