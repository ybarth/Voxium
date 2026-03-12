// HotkeyManager.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Carbon.HIToolbox
import CoreGraphics
import Foundation
import os

// MARK: - HotkeyAction

/// All user-configurable hotkey actions in Voxium.
enum HotkeyAction: String, CaseIterable, Codable, Identifiable, Sendable {
    case playPause         = "Play / Pause"
    case stop              = "Stop"
    case nextSentence      = "Next Sentence"
    case previousSentence  = "Previous Sentence"
    case nextBar           = "Next Bar"
    case previousBar       = "Previous Bar"
    case speedUp           = "Speed Up"
    case speedDown         = "Speed Down"
    case startDictation    = "Start Dictation"
    case stopDictation     = "Stop Dictation"
    case quickCapture      = "Quick Capture"
    case toggleDock        = "Toggle Dock"
    case openRepository    = "Open Repository"
    case newIngot          = "New Ingot"
    case capture           = "Capture"
    case dictation         = "Dictation"
    case screenCapture     = "Screen Capture"

    var id: String { rawValue }

    /// Default key combo for each action.
    var defaultKeyCombo: KeyCombo {
        switch self {
        case .playPause:        return KeyCombo(keyCode: UInt16(kVK_Space), modifiersRawValue: CGEventFlags.maskCommand.rawValue)
        case .stop:             return KeyCombo(keyCode: UInt16(kVK_Escape), modifiersRawValue: 0)
        case .nextSentence:     return KeyCombo(keyCode: UInt16(kVK_RightArrow), modifiersRawValue: CGEventFlags.maskCommand.rawValue)
        case .previousSentence: return KeyCombo(keyCode: UInt16(kVK_LeftArrow), modifiersRawValue: CGEventFlags.maskCommand.rawValue)
        case .nextBar:          return KeyCombo(keyCode: UInt16(kVK_RightArrow), modifiersRawValue: CGEventFlags.maskAlternate.rawValue)
        case .previousBar:      return KeyCombo(keyCode: UInt16(kVK_LeftArrow), modifiersRawValue: CGEventFlags.maskAlternate.rawValue)
        case .speedUp:          return KeyCombo(keyCode: UInt16(kVK_ANSI_Equal), modifiersRawValue: CGEventFlags.maskCommand.rawValue)
        case .speedDown:        return KeyCombo(keyCode: UInt16(kVK_ANSI_Minus), modifiersRawValue: CGEventFlags.maskCommand.rawValue)
        case .startDictation:   return KeyCombo(keyCode: UInt16(kVK_ANSI_D), modifiersRawValue: CGEventFlags([.maskCommand, .maskShift]).rawValue)
        case .stopDictation:    return KeyCombo(keyCode: UInt16(kVK_ANSI_D), modifiersRawValue: CGEventFlags([.maskCommand, .maskShift]).rawValue)
        case .quickCapture:     return KeyCombo(keyCode: UInt16(kVK_ANSI_C), modifiersRawValue: CGEventFlags([.maskCommand, .maskShift]).rawValue)
        case .toggleDock:       return KeyCombo(keyCode: UInt16(kVK_ANSI_V), modifiersRawValue: CGEventFlags([.maskCommand, .maskControl]).rawValue)
        case .openRepository:   return KeyCombo(keyCode: UInt16(kVK_ANSI_R), modifiersRawValue: CGEventFlags([.maskCommand, .maskShift]).rawValue)
        case .newIngot:         return KeyCombo(keyCode: UInt16(kVK_ANSI_N), modifiersRawValue: CGEventFlags.maskCommand.rawValue)
        case .capture:          return KeyCombo(keyCode: UInt16(kVK_ANSI_C), modifiersRawValue: CGEventFlags([.maskControl, .maskShift]).rawValue)
        case .dictation:        return KeyCombo(keyCode: UInt16(kVK_ANSI_D), modifiersRawValue: CGEventFlags([.maskControl, .maskShift]).rawValue)
        case .screenCapture:    return KeyCombo(keyCode: UInt16(kVK_ANSI_S), modifiersRawValue: CGEventFlags([.maskControl, .maskShift]).rawValue)
        }
    }
}

// MARK: - HotkeyManager

/// Registers and dispatches global keyboard shortcuts via a CGEvent tap.
/// Works regardless of which application currently has focus.
@MainActor
final class HotkeyManager: @unchecked Sendable {

    // MARK: – Types

    /// A registered binding pairing a key combination with a closure.
    private struct Binding {
        let combo: KeyCombo
        let action: @Sendable () -> Void
    }

    // MARK: – Singleton

    /// Shared instance. Global hotkeys are inherently a singleton concern.
    static let shared = HotkeyManager()

    // MARK: – Private State

    /// All registered bindings keyed by `HotkeyAction`.
    private var bindings: [HotkeyAction: Binding] = [:]

    /// Extra ad-hoc bindings keyed by `KeyCombo`.
    private var customBindings: [KeyCombo: @Sendable () -> Void] = [:]

    /// The CGEvent tap mach port.
    private var eventTap: CFMachPort?

    /// The run-loop source associated with the event tap.
    private var runLoopSource: CFRunLoopSource?

    /// Logger
    private let logger = Logger(subsystem: "com.voxium.app", category: "HotkeyManager")

    // MARK: – Default Combos

    /// Canonical default key combos for each action, derived from `HotkeyAction.defaultKeyCombo`.
    static let defaultCombos: [HotkeyAction: KeyCombo] = {
        var combos: [HotkeyAction: KeyCombo] = [:]
        for action in HotkeyAction.allCases {
            combos[action] = action.defaultKeyCombo
        }
        return combos
    }()

    // MARK: – Init

    private init() {}

    // MARK: – Public API

    /// Installs the global event tap and registers default bindings.
    /// - Parameter customDefaults: Optional overrides for default combos.
    func install(customDefaults: [HotkeyAction: KeyCombo]? = nil) {
        let defaults = customDefaults ?? Self.defaultCombos

        for action in HotkeyAction.allCases {
            guard let combo = defaults[action] else { continue }
            bindings[action] = Binding(combo: combo, action: { [weak self] in
                self?.logger.debug("Hotkey action fired: \(action.rawValue)")
            })
        }

        startEventTap()
    }

    /// Register (or replace) a callback for a named action.
    func register(action: HotkeyAction, combo: KeyCombo? = nil, handler: @escaping @Sendable () -> Void) {
        let resolvedCombo = combo ?? bindings[action]?.combo ?? Self.defaultCombos[action]!
        bindings[action] = Binding(combo: resolvedCombo, action: handler)
    }

    /// Register an ad-hoc key combo not tied to a named action.
    func register(combo: KeyCombo, action: @escaping @Sendable () -> Void) {
        customBindings[combo] = action
    }

    /// Remove the binding for a named action (keeps the event tap alive).
    func unregister(action: HotkeyAction) {
        bindings.removeValue(forKey: action)
    }

    /// Remove an ad-hoc combo binding.
    func unregister(combo: KeyCombo) {
        customBindings.removeValue(forKey: combo)
    }

    /// Update the key combo for an existing action, preserving its callback.
    func updateBinding(for action: HotkeyAction, to newCombo: KeyCombo) {
        guard let existing = bindings[action] else { return }
        bindings[action] = Binding(combo: newCombo, action: existing.action)
    }

    /// Returns the current combo for an action, if any.
    func currentCombo(for action: HotkeyAction) -> KeyCombo? {
        bindings[action]?.combo
    }

    /// Tears down the event tap.
    func teardown() {
        stopEventTap()
        bindings.removeAll()
        customBindings.removeAll()
    }

    // MARK: – Event Tap Lifecycle

    /// Creates a CGEvent tap in listen-only mode.
    private func startEventTap() {
        guard eventTap == nil else { return }

        // We need a pointer to self that the C callback can capture.
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)

        // The callback must be a C function pointer; we use a static closure.
        let callback: CGEventTapCallBack = { proxy, type, event, refcon in
            guard let refcon else { return Unmanaged.passRetained(event) }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
            return manager.handleEvent(proxy: proxy, type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) else {
            logger.error("Failed to create CGEvent tap – is Accessibility permission granted?")
            return
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        if let source = runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }

        CGEvent.tapEnable(tap: tap, enable: true)
        logger.info("Global event tap installed successfully.")
    }

    /// Removes the event tap from the run loop and releases resources.
    private func stopEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }

        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }

        runLoopSource = nil
        eventTap = nil
        logger.info("Global event tap removed.")
    }

    // MARK: – Event Handling

    /// Called from the C callback on the main run loop.
    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {

        // If the tap is disabled (system throttling), re-enable it.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passRetained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passRetained(event)
        }

        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        // Strip device-dependent bits to normalise modifier comparison.
        let relevantMask: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
        let pressedModifiers = flags.intersection(relevantMask)

        // Check named bindings.
        for (_, binding) in bindings {
            let bindingModifiers = CGEventFlags(rawValue: binding.combo.modifiersRawValue)
                .intersection(relevantMask)

            if keyCode == binding.combo.keyCode && pressedModifiers == bindingModifiers {
                Task { @MainActor in
                    binding.action()
                }
                return Unmanaged.passRetained(event)
            }
        }

        // Check custom bindings.
        let incomingCombo = KeyCombo(keyCode: keyCode, modifiersRawValue: pressedModifiers.rawValue)
        if let handler = customBindings[incomingCombo] {
            Task { @MainActor in
                handler()
            }
            return Unmanaged.passRetained(event)
        }

        return Unmanaged.passRetained(event)
    }
}
