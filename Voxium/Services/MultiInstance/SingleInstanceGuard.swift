// SingleInstanceGuard.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit

// MARK: - SingleInstanceGuard

/// Prevents multiple copies of Voxium from running simultaneously.
enum SingleInstanceGuard {

    /// Checks whether another instance of Voxium is already running.
    ///
    /// - Returns: `true` if this is the only instance and the caller should proceed;
    ///            `false` if another instance was detected and the caller should terminate.
    @MainActor
    static func check() -> Bool {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.voxium.app"
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)

        // The current process counts as one; more than one means a duplicate.
        guard running.count > 1 else {
            return true  // We are the only instance – proceed.
        }

        showDuplicateAlert()
        return false
    }

    // MARK: – Private

    @MainActor
    private static func showDuplicateAlert() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Voxium Is Already Running"
        alert.informativeText = """
            Another instance of Voxium is already active. \
            Running multiple copies is not supported. \
            This instance will now quit.
            """
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
