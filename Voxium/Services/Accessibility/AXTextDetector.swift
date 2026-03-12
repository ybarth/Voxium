// AXTextDetector.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import ApplicationServices
import Foundation
import os

// MARK: - TextMatch

/// A text match found via the Accessibility hierarchy, including its screen
/// position and the range within the element's value.
struct TextMatch: Sendable, Identifiable {

    let id = UUID()

    /// The matched text fragment.
    let text: String

    /// The screen rectangle where this text is rendered.
    let screenRect: CGRect

    /// The character range within the AX element's value string.
    let range: NSRange

    /// The PID of the application that owns this element.
    let ownerPID: pid_t
}

// MARK: - AXTextDetectorError

enum AXTextDetectorError: Error, Sendable, LocalizedError {
    case accessibilityNotTrusted
    case noFrontmostApp
    case axError(String)

    var errorDescription: String? {
        switch self {
        case .accessibilityNotTrusted:
            return "Accessibility permission is required to inspect other applications."
        case .noFrontmostApp:
            return "No frontmost application could be determined."
        case .axError(let msg):
            return "Accessibility error: \(msg)"
        }
    }
}

// MARK: - AXTextDetector

/// Walks the Accessibility hierarchy of the frontmost application to find
/// text elements matching a search string, and returns their screen coordinates.
enum AXTextDetector {

    private static let logger = Logger(subsystem: "com.voxium.app", category: "AXTextDetector")

    /// Maximum depth to recurse into the accessibility tree.
    private static let maxDepth = 20

    /// Maximum number of children to inspect per element (prevents runaway on huge UIs).
    private static let maxChildrenPerElement = 200

    // MARK: – Public API

    /// Find all occurrences of `searchText` in the frontmost app's accessibility tree.
    /// - Parameter searchText: The text to search for (case-insensitive substring match).
    /// - Returns: An array of `TextMatch` with screen coordinates.
    /// - Throws: `AXTextDetectorError` on failure.
    @MainActor
    static func find(searchText: String) throws -> [TextMatch] {
        guard AXIsProcessTrusted() else {
            throw AXTextDetectorError.accessibilityNotTrusted
        }

        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            throw AXTextDetectorError.noFrontmostApp
        }

        let pid = frontApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)

        var matches: [TextMatch] = []
        walkElement(appElement, searchText: searchText, pid: pid, depth: 0, results: &matches)

        logger.debug("AXTextDetector found \(matches.count) match(es) for \"\(searchText)\".")
        return matches
    }

    /// Find text in a specific application by PID.
    static func find(searchText: String, inAppWithPID pid: pid_t) throws -> [TextMatch] {
        guard AXIsProcessTrusted() else {
            throw AXTextDetectorError.accessibilityNotTrusted
        }

        let appElement = AXUIElementCreateApplication(pid)
        var matches: [TextMatch] = []
        walkElement(appElement, searchText: searchText, pid: pid, depth: 0, results: &matches)
        return matches
    }

    // MARK: – Tree Walking

    /// Recursively walks the AX element tree looking for text elements containing `searchText`.
    private static func walkElement(
        _ element: AXUIElement,
        searchText: String,
        pid: pid_t,
        depth: Int,
        results: inout [TextMatch]
    ) {
        guard depth < maxDepth else { return }

        // Try to read the value of this element.
        if let value = axStringValue(of: element) {
            let lowercaseValue = value.lowercased()
            let lowercaseSearch = searchText.lowercased()

            // Find all occurrences of the search string.
            var searchStart = lowercaseValue.startIndex
            while let range = lowercaseValue.range(of: lowercaseSearch, range: searchStart..<lowercaseValue.endIndex) {
                let nsRange = NSRange(range, in: value)

                // Try to get screen coordinates for this range.
                if let rect = screenRect(for: element, range: nsRange) {
                    let matchText = String(value[range])
                    results.append(TextMatch(
                        text: matchText,
                        screenRect: rect,
                        range: nsRange,
                        ownerPID: pid
                    ))
                }

                searchStart = range.upperBound
            }
        }

        // Recurse into children.
        guard let children = axChildren(of: element) else { return }

        let limit = min(children.count, maxChildrenPerElement)
        for i in 0..<limit {
            walkElement(children[i], searchText: searchText, pid: pid, depth: depth + 1, results: &results)
        }
    }

    // MARK: – AX Helpers

    /// Reads the string value (kAXValueAttribute) of an AX element.
    private static func axStringValue(of element: AXUIElement) -> String? {
        var value: AnyObject?

        let result = AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value)
        guard result == .success, let string = value as? String else {
            // Also check kAXTitleAttribute as a fallback.
            let titleResult = AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &value)
            guard titleResult == .success, let title = value as? String else {
                return nil
            }
            return title
        }
        return string
    }

    /// Reads the children (kAXChildrenAttribute) of an AX element.
    private static func axChildren(of element: AXUIElement) -> [AXUIElement]? {
        var value: AnyObject?
        let result = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard result == .success, let children = value as? [AXUIElement] else {
            return nil
        }
        return children
    }

    /// Gets the screen rectangle for a text range within an AX element using
    /// `kAXBoundsForRangeParameterizedAttribute`.
    private static func screenRect(for element: AXUIElement, range: NSRange) -> CGRect? {
        let cfRange = AXValueCreate(.cfRange, [CFRange(location: range.location, length: range.length)])
        guard let cfRange else { return nil }

        var result: AnyObject?
        let err = AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            cfRange,
            &result
        )

        guard err == .success, let axValue = result else {
            // Fallback: try the element's position + size.
            return elementFrame(of: element)
        }

        // The result is an AXValue wrapping a CGRect.
        var rect = CGRect.zero
        if AXValueGetValue(axValue as! AXValue, .cgRect, &rect) {
            return rect
        }

        return nil
    }

    /// Gets the overall frame (position + size) of an AX element.
    private static func elementFrame(of element: AXUIElement) -> CGRect? {
        var posValue: AnyObject?
        var sizeValue: AnyObject?

        let posResult = AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posValue)
        let sizeResult = AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue)

        guard posResult == .success, sizeResult == .success else { return nil }

        var position = CGPoint.zero
        var size = CGSize.zero

        guard AXValueGetValue(posValue as! AXValue, .cgPoint, &position),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else {
            return nil
        }

        return CGRect(origin: position, size: size)
    }
}
