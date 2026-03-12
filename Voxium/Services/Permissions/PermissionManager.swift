// PermissionManager.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import AVFoundation
import Combine
import os
import SwiftUI

// MARK: - PermissionType

/// The OS-level permissions Voxium requires.
enum PermissionType: String, CaseIterable, Sendable, Identifiable {
    case accessibility
    case screenRecording
    case microphone

    var id: String { rawValue }

    /// Human-readable display name.
    var displayName: String {
        switch self {
        case .accessibility:   return "Accessibility"
        case .screenRecording: return "Screen Recording"
        case .microphone:      return "Microphone"
        }
    }

    /// A brief description of why the permission is needed.
    var explanation: String {
        switch self {
        case .accessibility:
            return "Required for global hotkeys, reading text from other apps, and inserting text."
        case .screenRecording:
            return "Required for screen capture and OCR-based text detection."
        case .microphone:
            return "Required for voice dictation and audio recording."
        }
    }

    /// SF Symbol name for this permission type.
    var iconName: String {
        switch self {
        case .accessibility:   return "hand.raised.fill"
        case .screenRecording: return "rectangle.dashed.badge.record"
        case .microphone:      return "mic.fill"
        }
    }

    /// The deep link into System Settings for this permission.
    var systemSettingsURL: URL? {
        switch self {
        case .accessibility:
            return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        case .screenRecording:
            return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        case .microphone:
            return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
        }
    }
}

// MARK: - PermissionStatus

/// Current status of an OS-level permission.
enum PermissionStatus: String, Sendable, Equatable {
    /// Not yet determined (first launch, never checked).
    case unknown
    /// Permission has been granted.
    case granted
    /// Permission has been explicitly denied by the user.
    case denied
    /// Permission is restricted by device management or parental controls.
    case restricted

    var label: String {
        switch self {
        case .granted:    return "Granted"
        case .denied:     return "Denied"
        case .restricted: return "Restricted"
        case .unknown:    return "Not Determined"
        }
    }

    var color: Color {
        switch self {
        case .granted:    return .green
        case .denied:     return ForgeTheme.emberRed
        case .restricted: return ForgeTheme.emberRed
        case .unknown:    return ForgeTheme.sparkGold
        }
    }

    var iconName: String {
        switch self {
        case .granted:    return "checkmark.circle.fill"
        case .denied:     return "xmark.circle.fill"
        case .restricted: return "lock.circle.fill"
        case .unknown:    return "questionmark.circle"
        }
    }
}

// MARK: - PermissionManager

/// Manages checking and requesting macOS permissions required by Voxium.
/// Publishes live status updates for use during onboarding and settings.
@MainActor
final class PermissionManager: ObservableObject {

    // MARK: – Published State

    @Published private(set) var accessibilityStatus: PermissionStatus = .unknown
    @Published private(set) var screenRecordingStatus: PermissionStatus = .unknown
    @Published private(set) var microphoneStatus: PermissionStatus = .unknown

    /// Whether all required permissions are granted.
    @Published private(set) var allGranted: Bool = false

    // MARK: – Private State

    /// Timer that polls permission statuses.
    private var pollTimer: Timer?

    /// Polling interval in seconds.
    private let pollInterval: TimeInterval

    private let logger = Logger(subsystem: "com.voxium.app", category: "PermissionManager")

    // MARK: – Init

    /// - Parameter pollInterval: How often to check permission statuses (default 1.0 s).
    init(pollInterval: TimeInterval = 1.0) {
        self.pollInterval = pollInterval
        checkAll()
    }

    // MARK: – Public API

    /// Returns the current status for the given permission type.
    func status(for permission: PermissionType) -> PermissionStatus {
        switch permission {
        case .accessibility:   return accessibilityStatus
        case .screenRecording: return screenRecordingStatus
        case .microphone:      return microphoneStatus
        }
    }

    /// Check all permission statuses immediately.
    func checkAll() {
        accessibilityStatus = checkAccessibility()
        Task { @MainActor [weak self] in
            self?.screenRecordingStatus = await self?.checkScreenRecording() ?? .denied
            self?.updateAllGranted()
        }
        checkMicrophone { [weak self] status in
            Task { @MainActor [weak self] in
                self?.microphoneStatus = status
                self?.updateAllGranted()
            }
        }
        updateAllGranted()
    }

    /// Triggers the system permission dialog for the specified permission.
    /// - Note: macOS does not provide a direct API to request Accessibility or
    ///   Screen Recording; we open System Settings instead. Microphone has
    ///   a proper request API.
    func request(permission: PermissionType) {
        switch permission {
        case .accessibility:
            requestAccessibility()

        case .screenRecording:
            requestScreenRecording()

        case .microphone:
            requestMicrophone()
        }
    }

    /// Opens System Settings to the page for the given permission.
    func openSystemSettings(for permission: PermissionType) {
        guard let url = permission.systemSettingsURL else { return }
        NSWorkspace.shared.open(url)
    }

    /// Start polling permission statuses at the configured interval.
    /// Useful during onboarding to give live feedback.
    func startPolling() {
        guard pollTimer == nil else { return }

        pollTimer = Timer.scheduledTimer(
            withTimeInterval: pollInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkAll()
            }
        }

        if let timer = pollTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    /// Stop polling.
    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: – Accessibility

    /// Checks the Accessibility permission using AXIsProcessTrusted.
    private func checkAccessibility() -> PermissionStatus {
        AXIsProcessTrusted() ? .granted : .denied
    }

    /// Prompts for Accessibility permission via AXIsProcessTrustedWithOptions.
    private func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        logger.info("Accessibility permission prompt triggered.")
    }

    // MARK: – Screen Recording

    /// Checks Screen Recording permission by attempting a minimal capture.
    private func checkScreenRecording() async -> PermissionStatus {
        await ScreenCaptureService.hasPermission() ? .granted : .denied
    }

    /// Opens System Settings for Screen Recording since there's no direct request API.
    private func requestScreenRecording() {
        openSystemSettings(for: .screenRecording)
        logger.info("Opened System Settings for Screen Recording permission.")
    }

    // MARK: – Microphone

    /// Checks Microphone permission via AVCaptureDevice.
    private func checkMicrophone(completion: @escaping (PermissionStatus) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            completion(.granted)
        case .denied:
            completion(.denied)
        case .restricted:
            completion(.restricted)
        case .notDetermined:
            completion(.unknown)
        @unknown default:
            completion(.unknown)
        }
    }

    /// Requests Microphone permission via AVCaptureDevice.
    private func requestMicrophone() {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            Task { @MainActor [weak self] in
                self?.microphoneStatus = granted ? .granted : .denied
                self?.updateAllGranted()
                self?.logger.info("Microphone permission \(granted ? "granted" : "denied").")
            }
        }
    }

    // MARK: – Private

    /// Recomputes `allGranted` from individual statuses.
    private func updateAllGranted() {
        allGranted = (accessibilityStatus == .granted
                      && screenRecordingStatus == .granted
                      && microphoneStatus == .granted)
    }

    /// Call to stop polling and clean up resources.
    func shutdown() {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
