// VoiceFindReplace.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import ApplicationServices
import os.log

// MARK: - VoiceFindReplaceError

/// Errors thrown by `VoiceFindReplace`.
enum VoiceFindReplaceError: Error, Sendable, LocalizedError {
    case accessibilityNotEnabled
    case noFrontmostApp
    case focusedElementNotFound
    case textNotFound(text: String)
    case replaceFailed(detail: String)
    case selectionFailed(detail: String)

    var errorDescription: String? {
        switch self {
        case .accessibilityNotEnabled:
            "Accessibility access is required. Enable it in System Settings > Privacy & Security > Accessibility."
        case .noFrontmostApp:
            "Could not determine the frontmost application"
        case .focusedElementNotFound:
            "Could not find a focused text element in the frontmost application"
        case .textNotFound(let text):
            "Text not found: \"\(text)\""
        case .replaceFailed(let detail):
            "Replace operation failed: \(detail)"
        case .selectionFailed(let detail):
            "Text selection failed: \(detail)"
        }
    }
}

// MARK: - FindResult

/// The result of a successful text find operation.
struct FindResult: Sendable {

    /// The text that was found.
    let text: String

    /// The character range within the element's value.
    let range: CFRange

    /// The AX element containing the text (stored as opaque reference).
    /// Not Sendable, so we store the PID and re-resolve when needed.
    let applicationPID: pid_t
}

// MARK: - VoiceFindReplace

/// Performs OS-wide find and replace operations via the macOS Accessibility API.
///
/// Locates text in the frontmost application's focused text element, highlights
/// it via selection, and optionally replaces it with new text. Includes a
/// confirmation step before destructive replace operations.
final class VoiceFindReplace: @unchecked Sendable {

    // MARK: – Private State

    private let logger = Logger(subsystem: "com.voxium.app", category: "VoiceFindReplace")

    /// The last find result for potential follow-up replace.
    private var lastFindResult: FindResult?

    /// Lock for thread-safe state access.
    private let lock = NSLock()

    // MARK: – Public API: Accessibility Check

    /// Returns `true` if the application has Accessibility permissions.
    static var isAccessibilityEnabled: Bool {
        AXIsProcessTrusted()
    }

    /// Prompts the user to grant Accessibility access if not already enabled.
    static func requestAccessibilityAccess() {
        // Use the raw string value of kAXTrustedCheckOptionPrompt to avoid
        // Swift 6 strict concurrency issues with the C global.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    // MARK: – Public API: Find

    /// Finds text in the frontmost application's focused text element.
    ///
    /// If found, the text is selected (highlighted) in the target application.
    ///
    /// - Parameter text: The text to search for.
    /// - Returns: A `FindResult` describing the found location.
    /// - Throws: `VoiceFindReplaceError` if the text cannot be found.
    func find(text: String) throws -> FindResult {
        guard Self.isAccessibilityEnabled else {
            throw VoiceFindReplaceError.accessibilityNotEnabled
        }

        // Get the frontmost app.
        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            throw VoiceFindReplaceError.noFrontmostApp
        }

        let pid = frontApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)

        // Get the focused UI element.
        var focusedElement: CFTypeRef?
        let focusResult = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedElement
        )

        guard focusResult == .success, let element = focusedElement else {
            throw VoiceFindReplaceError.focusedElementNotFound
        }

        let axElement = element as! AXUIElement

        // Get the text value of the focused element.
        var valueRef: CFTypeRef?
        let valueResult = AXUIElementCopyAttributeValue(
            axElement,
            kAXValueAttribute as CFString,
            &valueRef
        )

        guard valueResult == .success, let value = valueRef as? String else {
            throw VoiceFindReplaceError.focusedElementNotFound
        }

        // Search for the text (case-insensitive).
        guard let range = value.range(of: text, options: .caseInsensitive) else {
            throw VoiceFindReplaceError.textNotFound(text: text)
        }

        let startOffset = value.distance(from: value.startIndex, to: range.lowerBound)
        let length = value.distance(from: range.lowerBound, to: range.upperBound)
        var cfRange = CFRange(location: startOffset, length: length)

        // Select the found text by setting the selected text range.
        withUnsafePointer(to: &cfRange) { pointer in
            if let rangeValue = AXValueCreate(.cfRange, pointer) {
                AXUIElementSetAttributeValue(
                    axElement,
                    kAXSelectedTextRangeAttribute as CFString,
                    rangeValue
                )
            }
        }

        let result = FindResult(text: text, range: cfRange, applicationPID: pid)

        lock.lock()
        lastFindResult = result
        lock.unlock()

        logger.info("Found \"\(text)\" at offset \(startOffset) in \(frontApp.localizedName ?? "unknown app")")

        return result
    }

    /// Finds text and highlights it with a brief overlay before returning.
    ///
    /// - Parameter text: The text to search for.
    /// - Returns: A `FindResult` describing the found location.
    func findAndHighlight(text: String) async throws -> FindResult {
        let result = try find(text: text)

        // Show a brief visual indicator on the main thread.
        await MainActor.run {
            showHighlightOverlay()
        }

        return result
    }

    // MARK: – Public API: Replace

    /// Replaces the previously found text with new text.
    ///
    /// Requires a prior successful `find(text:)` call. The replacement is performed
    /// by setting the selected text value via the Accessibility API.
    ///
    /// - Parameters:
    ///   - findText: The text to find (must match the last find result).
    ///   - replacement: The replacement text.
    /// - Throws: `VoiceFindReplaceError` if the operation fails.
    func replace(find findText: String, with replacement: String) throws {
        guard Self.isAccessibilityEnabled else {
            throw VoiceFindReplaceError.accessibilityNotEnabled
        }

        // First, perform a fresh find to ensure the text is still there and selected.
        let findResult = try find(text: findText)

        // Get the AX element for the frontmost app.
        let appElement = AXUIElementCreateApplication(findResult.applicationPID)

        var focusedElement: CFTypeRef?
        let focusResult = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedElement
        )

        guard focusResult == .success, let element = focusedElement else {
            throw VoiceFindReplaceError.focusedElementNotFound
        }

        let axElement = element as! AXUIElement

        // Set the selected text to the replacement.
        let setResult = AXUIElementSetAttributeValue(
            axElement,
            kAXSelectedTextAttribute as CFString,
            replacement as CFTypeRef
        )

        guard setResult == .success else {
            throw VoiceFindReplaceError.replaceFailed(
                detail: "AXUIElementSetAttributeValue failed with error: \(setResult.rawValue)"
            )
        }

        lock.lock()
        lastFindResult = nil
        lock.unlock()

        logger.info("Replaced \"\(findText)\" with \"\(replacement)\"")
    }

    /// Replaces text with a confirmation step.
    ///
    /// - Parameters:
    ///   - findText: The text to find.
    ///   - replacement: The replacement text.
    ///   - confirm: A closure that returns `true` if the replacement should proceed.
    /// - Returns: `true` if the replacement was performed, `false` if declined.
    func replaceWithConfirmation(
        find findText: String,
        with replacement: String,
        confirm: @Sendable () async -> Bool
    ) async throws -> Bool {
        // Find and highlight first.
        _ = try await findAndHighlight(text: findText)

        // Ask for confirmation.
        let confirmed = await confirm()
        guard confirmed else {
            logger.info("Replace operation declined by user")
            return false
        }

        try replace(find: findText, with: replacement)
        return true
    }

    // MARK: – Private: Overlay

    /// Shows a brief highlight overlay to indicate a found text location.
    @MainActor
    private func showHighlightOverlay() {
        // Flash the screen selection briefly using a temporary window.
        let overlay = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        overlay.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.3)
        overlay.isOpaque = false
        overlay.level = .floating
        overlay.ignoresMouseEvents = true

        // Position over the focused window area.
        if let frontWindow = NSWorkspace.shared.frontmostApplication {
            let appElement = AXUIElementCreateApplication(frontWindow.processIdentifier)
            var focusedRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success {
                let focused = focusedRef as! AXUIElement
                var positionRef: CFTypeRef?
                var sizeRef: CFTypeRef?

                AXUIElementCopyAttributeValue(focused, kAXPositionAttribute as CFString, &positionRef)
                AXUIElementCopyAttributeValue(focused, kAXSizeAttribute as CFString, &sizeRef)

                var position = CGPoint.zero
                var size = CGSize.zero

                if let positionRef {
                    AXValueGetValue(positionRef as! AXValue, .cgPoint, &position)
                }
                if let sizeRef {
                    AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
                }

                if size.width > 0, size.height > 0 {
                    overlay.setFrame(
                        NSRect(origin: position, size: size),
                        display: true
                    )
                }
            }
        }

        overlay.orderFront(nil)

        // Remove after a brief flash.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            overlay.orderOut(nil)
        }
    }
}
