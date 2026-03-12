// ScreenCaptureService.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import CoreGraphics
import ScreenCaptureKit
import os

// MARK: - ScreenCaptureError

/// Errors that can occur during screen capture.
enum ScreenCaptureError: Error, Sendable, LocalizedError {

    /// The Screen Recording permission has not been granted.
    case permissionDenied

    /// The capture returned nil.
    case captureFailedNil

    /// The specified window was not found.
    case windowNotFound(CGWindowID)

    /// A generic capture error with an underlying message.
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Screen Recording permission is required to capture the screen."
        case .captureFailedNil:
            return "Screen capture returned an empty result."
        case .windowNotFound(let id):
            return "Window with ID \(id) was not found."
        case .captureFailed(let message):
            return "Screen capture failed: \(message)"
        }
    }
}

// MARK: - CaptureRegion

/// Describes what region of the screen to capture.
enum CaptureRegion: Sendable {

    /// The entire main display (or specified display).
    case fullScreen(displayID: CGDirectDisplayID = CGMainDisplayID())

    /// A specific rectangular region in global screen coordinates.
    case rect(CGRect)

    /// A specific window, identified by its CGWindowID.
    case window(CGWindowID)
}

// MARK: - ScreenCaptureService

/// Captures screen content using ScreenCaptureKit.
/// Requires the Screen Recording permission.
enum ScreenCaptureService {

    private static let logger = Logger(subsystem: "com.voxium.app", category: "ScreenCaptureService")

    // MARK: – Permission Check

    /// Returns `true` if the Screen Recording permission appears to be granted.
    /// Attempts to retrieve shareable content; if it fails, permission is likely denied.
    static func hasPermission() async -> Bool {
        do {
            _ = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            return true
        } catch {
            return false
        }
    }

    // MARK: – Capture

    /// Capture the specified region and return a `CGImage`.
    /// - Parameter region: What part of the screen to capture.
    /// - Returns: The captured `CGImage`.
    /// - Throws: `ScreenCaptureError` on failure.
    static func capture(region: CaptureRegion) async throws -> CGImage {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw ScreenCaptureError.permissionDenied
        }

        let filter: SCContentFilter
        let config = SCStreamConfiguration()
        config.showsCursor = false

        switch region {
        case .fullScreen(let displayID):
            guard let display = content.displays.first(where: { $0.displayID == displayID })
                    ?? content.displays.first else {
                throw ScreenCaptureError.captureFailed("Display not found.")
            }
            config.width = display.width
            config.height = display.height
            filter = SCContentFilter(display: display, excludingWindows: [])

        case .rect(let rect):
            guard let display = content.displays.first else {
                throw ScreenCaptureError.captureFailed("No display available.")
            }
            config.width = Int(rect.width)
            config.height = Int(rect.height)
            config.sourceRect = rect
            filter = SCContentFilter(display: display, excludingWindows: [])

        case .window(let windowID):
            guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
                throw ScreenCaptureError.windowNotFound(windowID)
            }
            config.width = Int(window.frame.width)
            config.height = Int(window.frame.height)
            filter = SCContentFilter(desktopIndependentWindow: window)
        }

        do {
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            logger.debug("Screen capture succeeded: \(image.width)x\(image.height) px")
            return image
        } catch {
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }
    }

    /// Convenience: capture and return as NSImage.
    static func captureAsNSImage(region: CaptureRegion) async throws -> NSImage {
        let cgImage = try await capture(region: region)
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    // MARK: – Window Lookup

    /// Returns the bounds of a window by its ID, or `nil` if not found.
    static func windowBounds(for windowID: CGWindowID) async -> CGRect? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let window = content.windows.first(where: { $0.windowID == windowID }) else {
            return nil
        }
        return window.frame
    }
}
