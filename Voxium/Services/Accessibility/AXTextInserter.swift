// AXTextInserter.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation
import os

// MARK: - InsertionStrategy

/// The strategy used to insert text into a target element.
enum InsertionStrategy: String, Sendable, CaseIterable {

    /// Set kAXValueAttribute directly on the focused element (best quality, no focus change).
    case axValue

    /// Copy text to pasteboard and simulate Cmd+V (requires brief focus shift).
    case pasteboardSimulation

    /// Use osascript to type text via AppleScript (for Terminal.app, iTerm2, etc.).
    case terminalOsascript

    /// Automatically detect the best strategy for the target application.
    case auto
}

// MARK: - InsertionTarget

/// Describes where to insert text.
struct InsertionTarget: @unchecked Sendable {

    /// PID of the target application.
    let pid: pid_t

    /// Bundle identifier of the target application (used for strategy detection).
    let bundleIdentifier: String?

    /// Optional AXUIElement to target directly. If `nil`, the focused element is used.
    let element: AXUIElement?

    /// Create a target from the frontmost app.
    @MainActor
    static var frontmost: InsertionTarget? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return InsertionTarget(
            pid: app.processIdentifier,
            bundleIdentifier: app.bundleIdentifier,
            element: nil
        )
    }
}

// MARK: - InsertionError

enum InsertionError: Error, Sendable, LocalizedError {
    case accessibilityNotTrusted
    case noTarget
    case noFocusedElement
    case axSetValueFailed(String)
    case pasteboardSimulationFailed(String)
    case osascriptFailed(String)
    case allStrategiesFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityNotTrusted:
            return "Accessibility permission is required to insert text."
        case .noTarget:
            return "No insertion target was provided."
        case .noFocusedElement:
            return "No focused text element was found in the target application."
        case .axSetValueFailed(let msg):
            return "AX value insertion failed: \(msg)"
        case .pasteboardSimulationFailed(let msg):
            return "Pasteboard simulation failed: \(msg)"
        case .osascriptFailed(let msg):
            return "osascript insertion failed: \(msg)"
        case .allStrategiesFailed:
            return "All text insertion strategies failed."
        }
    }
}

// MARK: - AXTextInserter

/// Inserts text into other applications using a three-strategy fallback chain:
/// 1. AX `kAXValueAttribute` (best – no focus change)
/// 2. Pasteboard + simulated Cmd+V
/// 3. osascript for Terminal-like apps
enum AXTextInserter {

    private static let logger = Logger(subsystem: "com.voxium.app", category: "AXTextInserter")

    /// Bundle IDs of terminal applications that need the osascript strategy.
    private static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "net.kovidgoyal.kitty",
        "com.github.wez.wezterm",
        "co.zeit.hyper",
        "dev.warp.Warp-Stable",
    ]

    // MARK: – Public API

    /// Insert text into the target application.
    /// - Parameters:
    ///   - text: The text to insert.
    ///   - target: Where to insert (defaults to the frontmost app if `nil`).
    ///   - strategy: Which strategy to use (`.auto` for automatic detection).
    /// - Throws: `InsertionError` on failure.
    @MainActor
    static func insert(
        text: String,
        into target: InsertionTarget? = nil,
        strategy: InsertionStrategy = .auto
    ) throws {
        guard AXIsProcessTrusted() else {
            throw InsertionError.accessibilityNotTrusted
        }

        let resolvedTarget: InsertionTarget
        if let target {
            resolvedTarget = target
        } else if let frontmost = InsertionTarget.frontmost {
            resolvedTarget = frontmost
        } else {
            throw InsertionError.noTarget
        }

        let resolvedStrategy: InsertionStrategy
        if strategy == .auto {
            resolvedStrategy = detectBestStrategy(for: resolvedTarget)
        } else {
            resolvedStrategy = strategy
        }

        switch resolvedStrategy {
        case .axValue:
            try insertViaAXValue(text: text, target: resolvedTarget)

        case .pasteboardSimulation:
            try insertViaPasteboard(text: text, target: resolvedTarget)

        case .terminalOsascript:
            try insertViaOsascript(text: text, target: resolvedTarget)

        case .auto:
            // Should not reach here, but handle gracefully with fallback chain.
            try insertWithFallbackChain(text: text, target: resolvedTarget)
        }
    }

    // MARK: – Strategy Detection

    /// Determines the best insertion strategy for a given target.
    private static func detectBestStrategy(for target: InsertionTarget) -> InsertionStrategy {
        // Terminal apps need osascript.
        if let bundleID = target.bundleIdentifier, terminalBundleIDs.contains(bundleID) {
            return .terminalOsascript
        }

        // Try AX first; if the focused element is writable, use it.
        let appElement = AXUIElementCreateApplication(target.pid)
        if let focused = focusedElement(of: appElement), isWritable(focused) {
            return .axValue
        }

        // Default to pasteboard simulation.
        return .pasteboardSimulation
    }

    // MARK: – Strategy 1: AX Value

    /// Sets `kAXValueAttribute` on the focused text element.
    private static func insertViaAXValue(text: String, target: InsertionTarget) throws {
        let element: AXUIElement

        if let provided = target.element {
            element = provided
        } else {
            let appElement = AXUIElementCreateApplication(target.pid)
            guard let focused = focusedElement(of: appElement) else {
                throw InsertionError.noFocusedElement
            }
            element = focused
        }

        // Read existing value to append, or replace entirely.
        var existingValue: AnyObject?
        AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &existingValue)

        let currentText = (existingValue as? String) ?? ""

        // If there's a selection, we'd ideally replace it; for simplicity, append.
        let newText = currentText + text

        let result = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, newText as CFTypeRef)

        guard result == .success else {
            throw InsertionError.axSetValueFailed("AXError code: \(result.rawValue)")
        }

        logger.debug("Inserted \(text.count) chars via AX value attribute.")
    }

    // MARK: – Strategy 2: Pasteboard + Cmd+V

    /// Copies text to the pasteboard and simulates Cmd+V.
    @MainActor
    private static func insertViaPasteboard(text: String, target: InsertionTarget) throws {
        // Save current pasteboard content to restore later.
        let pasteboard = NSPasteboard.general
        let previousContents = pasteboard.string(forType: .string)
        let previousChangeCount = pasteboard.changeCount

        // Write our text.
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        // Activate the target app briefly.
        guard let targetApp = NSRunningApplication(processIdentifier: target.pid) else {
            throw InsertionError.pasteboardSimulationFailed("Target app not found.")
        }
        targetApp.activate()

        // Small delay to ensure the app is frontmost.
        Thread.sleep(forTimeInterval: 0.1)

        // Simulate Cmd+V.
        simulateKeyPress(keyCode: UInt16(kVK_ANSI_V), flags: .maskCommand)

        // Small delay for the paste to complete.
        Thread.sleep(forTimeInterval: 0.15)

        // Restore previous pasteboard content.
        if let previous = previousContents {
            pasteboard.clearContents()
            pasteboard.setString(previous, forType: .string)
        }

        logger.debug("Inserted \(text.count) chars via pasteboard simulation.")
    }

    // MARK: – Strategy 3: osascript

    /// Uses AppleScript to type text into terminal applications.
    private static func insertViaOsascript(text: String, target: InsertionTarget) throws {
        // Escape special characters for AppleScript string.
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script: String

        if target.bundleIdentifier == "com.apple.Terminal" {
            script = """
            tell application "Terminal"
                activate
                do script "\(escaped)" in front window
            end tell
            """
        } else {
            // Generic: use System Events to keystroke.
            script = """
            tell application "System Events"
                keystroke "\(escaped)"
            end tell
            """
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        let errorPipe = Pipe()
        process.standardError = errorPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            throw InsertionError.osascriptFailed(error.localizedDescription)
        }

        if process.terminationStatus != 0 {
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errorMessage = String(data: errorData, encoding: .utf8) ?? "Unknown error"
            throw InsertionError.osascriptFailed(errorMessage)
        }

        logger.debug("Inserted \(text.count) chars via osascript.")
    }

    // MARK: – Fallback Chain

    /// Tries all three strategies in order, returning on the first success.
    @MainActor
    private static func insertWithFallbackChain(text: String, target: InsertionTarget) throws {
        // 1. Try AX value.
        do {
            try insertViaAXValue(text: text, target: target)
            return
        } catch {
            logger.debug("AX value strategy failed, trying pasteboard: \(error.localizedDescription)")
        }

        // 2. Try pasteboard simulation.
        do {
            try insertViaPasteboard(text: text, target: target)
            return
        } catch {
            logger.debug("Pasteboard strategy failed, trying osascript: \(error.localizedDescription)")
        }

        // 3. Try osascript.
        do {
            try insertViaOsascript(text: text, target: target)
            return
        } catch {
            logger.debug("osascript strategy failed: \(error.localizedDescription)")
        }

        throw InsertionError.allStrategiesFailed
    }

    // MARK: – AX Helpers

    /// Returns the focused UI element of the given AX app element.
    private static func focusedElement(of appElement: AXUIElement) -> AXUIElement? {
        var value: AnyObject?
        let result = AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &value)
        guard result == .success else { return nil }
        // AXUIElement is a CFTypeRef; the bridging cast is valid.
        return (value as! AXUIElement)
    }

    /// Checks whether an element's kAXValueAttribute is writable.
    private static func isWritable(_ element: AXUIElement) -> Bool {
        var isSettable: DarwinBoolean = false
        let result = AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &isSettable)
        return result == .success && isSettable.boolValue
    }

    // MARK: – Key Simulation

    /// Posts a key-down/key-up pair via CGEvent.
    private static func simulateKeyPress(keyCode: UInt16, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }

        keyDown.flags = flags
        keyUp.flags = flags

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
