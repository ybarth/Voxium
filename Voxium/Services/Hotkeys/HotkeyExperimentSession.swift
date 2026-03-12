// HotkeyExperimentSession.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import Combine
import os

// MARK: - ExperimentState

/// The current state of a hotkey experiment session.
enum ExperimentState: Sendable, Equatable {
    /// Waiting for the user to press a key combination.
    case awaitingInput

    /// A combo was captured; conflict check is in progress or complete.
    case captured(KeyCombo, ConflictReport)

    /// The user confirmed the new binding (session complete).
    case confirmed(KeyCombo)

    /// The user cancelled the session.
    case cancelled
}

// MARK: - HotkeyExperimentSession

/// Allows the user to press a key combination, checks it for conflicts,
/// optionally tests it, and then confirms or cancels the new binding.
@MainActor
final class HotkeyExperimentSession: ObservableObject {

    // MARK: – Published State

    /// Current session state.
    @Published private(set) var state: ExperimentState = .awaitingInput

    /// The action being re-bound.
    let targetAction: HotkeyAction

    // MARK: – Private State

    /// Local event monitor token.
    private var localMonitor: Any?

    /// Global event monitor token.
    private var globalMonitor: Any?

    /// Temporary event tap used for testing the captured combo.
    private var testTapPort: CFMachPort?
    private var testRunLoopSource: CFRunLoopSource?

    /// Whether the test binding has been triggered.
    @Published private(set) var testFired: Bool = false

    private let logger = Logger(subsystem: "com.voxium.app", category: "HotkeyExperimentSession")

    // MARK: – Init

    /// - Parameter action: The `HotkeyAction` that will be re-bound.
    init(targetAction: HotkeyAction) {
        self.targetAction = targetAction
    }

    // MARK: – Public API

    /// Start listening for a key-down event from the user.
    func beginCapture() {
        state = .awaitingInput
        testFired = false

        // Local monitor catches key events even when our app is focused.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleCapturedEvent(event)
            return nil  // Swallow the event during capture.
        }

        // Global monitor catches events when other apps are focused (requires Accessibility).
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleCapturedEvent(event)
        }
    }

    /// Run a temporary test to verify the captured combo works globally.
    /// The session must be in `.captured` state.
    func beginTest() {
        guard case .captured(let combo, _) = state else { return }
        testFired = false
        installTestTap(for: combo)
    }

    /// Confirm the captured combo and commit it to HotkeyManager.
    func confirm() {
        guard case .captured(let combo, _) = state else { return }
        teardownTestTap()
        removeMonitors()

        HotkeyManager.shared.updateBinding(for: targetAction, to: combo)
        state = .confirmed(combo)
    }

    /// Cancel the session, discarding any changes.
    func cancel() {
        teardownTestTap()
        removeMonitors()
        state = .cancelled
    }

    // MARK: – Private – Capture

    /// Processes a key-down event captured during the awaiting-input phase.
    private func handleCapturedEvent(_ event: NSEvent) {
        guard state == .awaitingInput else { return }

        // Require at least one modifier.
        let modifiers = event.modifierFlags.intersection([.control, .option, .shift, .command])
        guard !modifiers.isEmpty else { return }

        // Convert NSEvent modifier flags to CGEventFlags.
        var cgFlags: UInt64 = 0
        if modifiers.contains(.control)  { cgFlags |= CGEventFlags.maskControl.rawValue }
        if modifiers.contains(.option)   { cgFlags |= CGEventFlags.maskAlternate.rawValue }
        if modifiers.contains(.shift)    { cgFlags |= CGEventFlags.maskShift.rawValue }
        if modifiers.contains(.command)  { cgFlags |= CGEventFlags.maskCommand.rawValue }

        let combo = KeyCombo(keyCode: event.keyCode, modifiersRawValue: cgFlags)

        // Check for conflicts.
        let report = HotkeyConflictDetector.check(combo: combo, excluding: targetAction)

        removeMonitors()
        state = .captured(combo, report)
    }

    /// Removes the NSEvent monitors used during capture.
    private func removeMonitors() {
        if let local = localMonitor {
            NSEvent.removeMonitor(local)
            localMonitor = nil
        }
        if let global = globalMonitor {
            NSEvent.removeMonitor(global)
            globalMonitor = nil
        }
    }

    // MARK: – Private – Test Tap

    /// Installs a temporary CGEvent tap to test whether the combo fires globally.
    private func installTestTap(for combo: KeyCombo) {
        teardownTestTap()

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon, type == .keyDown else {
                return Unmanaged.passRetained(event)
            }

            let session = Unmanaged<HotkeyExperimentSession>.fromOpaque(refcon).takeUnretainedValue()

            guard case .captured(let combo, _) = session.state else {
                return Unmanaged.passRetained(event)
            }

            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let flags = event.flags
            let relevant: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
            let pressed = flags.intersection(relevant)
            let expected = CGEventFlags(rawValue: combo.modifiersRawValue).intersection(relevant)

            if keyCode == combo.keyCode && pressed == expected {
                Task { @MainActor in
                    session.testFired = true
                }
            }

            return Unmanaged.passRetained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) else {
            logger.error("Failed to create test CGEvent tap.")
            return
        }

        testTapPort = tap
        testRunLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        if let source = testRunLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }

        CGEvent.tapEnable(tap: tap, enable: true)
        logger.debug("Test event tap installed for combo: \(combo.displayString)")
    }

    /// Removes the temporary test tap.
    private func teardownTestTap() {
        if let tap = testTapPort {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = testRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        testTapPort = nil
        testRunLoopSource = nil
    }

    /// Call to clean up monitors and event taps before releasing.
    func shutdown() {
        removeMonitors()
        teardownTestTap()
    }
}
