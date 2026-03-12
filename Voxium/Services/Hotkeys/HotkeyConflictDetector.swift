// HotkeyConflictDetector.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Carbon.HIToolbox
import CoreGraphics
import Foundation
import os

// MARK: - ConflictSource

/// Who owns the conflicting shortcut.
enum ConflictSource: Sendable, Equatable {
    /// A macOS system shortcut (e.g., Mission Control, Spotlight).
    case system(name: String)

    /// Another Voxium binding.
    case voxium(action: HotkeyAction)

    /// A human-readable description.
    var displayName: String {
        switch self {
        case .system(let name): return "System: \(name)"
        case .voxium(let action): return "Voxium: \(action.rawValue)"
        }
    }
}

// MARK: - ShortcutConflict

/// A single conflict between the proposed combo and an existing shortcut.
struct ShortcutConflict: Sendable, Equatable {

    /// The key combination that conflicts.
    let combo: KeyCombo

    /// Who owns the conflicting shortcut.
    let source: ConflictSource
}

// MARK: - ConflictReport

/// Result of checking a proposed key combo for conflicts.
struct ConflictReport: Sendable, Equatable {

    /// The combo that was tested.
    let proposedCombo: KeyCombo

    /// All detected conflicts (empty means no conflicts).
    let conflicts: [ShortcutConflict]

    /// Whether the proposed combo is free of conflicts.
    var isClean: Bool { conflicts.isEmpty }
}

// MARK: - HotkeyConflictDetector

/// Detects whether a proposed `KeyCombo` conflicts with system or Voxium shortcuts.
enum HotkeyConflictDetector {

    private static let logger = Logger(subsystem: "com.voxium.app", category: "HotkeyConflictDetector")

    // MARK: – Public API

    /// Check the given combo against system-reserved and internal Voxium shortcuts.
    /// - Parameters:
    ///   - combo: The proposed key combination.
    ///   - excluding: An optional action whose current binding should be ignored
    ///     (useful when re-binding an existing action).
    /// - Returns: A `ConflictReport` listing all conflicts.
    @MainActor
    static func check(
        combo: KeyCombo,
        excluding: HotkeyAction? = nil
    ) -> ConflictReport {
        var conflicts: [ShortcutConflict] = []

        // 1. Check against system symbolic hotkeys.
        conflicts.append(contentsOf: checkSystemHotkeys(combo: combo))

        // 2. Check against internal Voxium bindings.
        conflicts.append(contentsOf: checkInternalBindings(combo: combo, excluding: excluding))

        return ConflictReport(proposedCombo: combo, conflicts: conflicts)
    }

    // MARK: – System Hotkeys

    /// Reads `com.apple.symbolichotkeys` from UserDefaults and compares combos.
    private static func checkSystemHotkeys(combo: KeyCombo) -> [ShortcutConflict] {
        var results: [ShortcutConflict] = []

        // com.apple.symbolichotkeys stores a dictionary keyed by numeric IDs.
        guard let domain = UserDefaults.standard.persistentDomain(forName: "com.apple.symbolichotkeys"),
              let hotkeys = domain["AppleSymbolicHotKeys"] as? [String: Any] else {
            logger.debug("Unable to read com.apple.symbolichotkeys domain.")
            return results
        }

        for (idString, entry) in hotkeys {
            guard let dict = entry as? [String: Any],
                  let enabled = dict["enabled"] as? Bool, enabled,
                  let value = dict["value"] as? [String: Any],
                  let parameters = value["parameters"] as? [Any],
                  parameters.count >= 3 else {
                continue
            }

            // parameters: [charCode (or -1), keyCode, modifierFlags]
            guard let keyCode = parameters[1] as? Int,
                  let modifiers = parameters[2] as? Int else {
                continue
            }

            // macOS symbolic hotkey modifier bits differ from CGEventFlags.
            // Convert symbolic hotkey modifiers to CGEventFlags-compatible mask.
            let convertedModifiers = convertSymbolicModifiers(modifiers)

            if UInt16(keyCode) == combo.keyCode && convertedModifiers == combo.modifiersRawValue {
                let name = systemHotkeyName(for: idString)
                results.append(ShortcutConflict(
                    combo: combo,
                    source: .system(name: name)
                ))
            }
        }

        return results
    }

    /// Maps known symbolic hotkey IDs to human-readable names.
    private static func systemHotkeyName(for id: String) -> String {
        let names: [String: String] = [
            "7": "Move focus to menu bar",
            "8": "Move focus to Dock",
            "9": "Move focus to active window",
            "10": "Move focus to window toolbar",
            "11": "Move focus to floating window",
            "12": "Change the way Tab moves focus",
            "13": "Turn zoom on or off",
            "15": "Zoom in",
            "17": "Zoom out",
            "19": "Turn image smoothing on or off",
            "21": "Increase contrast",
            "23": "Decrease contrast",
            "25": "Move focus to next window",
            "26": "Save picture of screen as file",
            "27": "Copy picture of screen to clipboard",
            "28": "Save picture of selected area as file",
            "29": "Copy picture of selected area to clipboard",
            "32": "Mission Control",
            "33": "Application windows",
            "34": "Move left a space",
            "35": "Move right a space",
            "36": "Show Notification Center",
            "37": "Turn Do Not Disturb on or off",
            "51": "Move focus to status menus",
            "52": "Turn VoiceOver on or off",
            "57": "Show Spotlight search",
            "59": "Show Accessibility controls",
            "60": "Show Help menu",
            "61": "Show/hide Launchpad",
            "64": "Spotlight",
            "65": "Siri",
            "79": "Move focus to next window (within app)",
            "80": "Select the previous input source",
            "81": "Select next source in Input menu",
            "118": "Switch to Desktop 1",
            "119": "Switch to Desktop 2",
            "120": "Switch to Desktop 3",
            "160": "Show Desktop",
            "162": "Quick Note",
            "175": "Focus Dock",
        ]
        return names[id] ?? "System shortcut #\(id)"
    }

    /// Converts macOS symbolic hotkey modifier bits to CGEventFlags raw values.
    private static func convertSymbolicModifiers(_ symbolicMods: Int) -> UInt64 {
        var flags: UInt64 = 0

        // macOS symbolic hotkey modifier bit positions:
        // bit 17 (0x20000) = Shift
        // bit 18 (0x40000) = Control
        // bit 19 (0x80000) = Option
        // bit 20 (0x100000) = Command

        if symbolicMods & (1 << 17) != 0 { flags |= CGEventFlags.maskShift.rawValue }
        if symbolicMods & (1 << 18) != 0 { flags |= CGEventFlags.maskControl.rawValue }
        if symbolicMods & (1 << 19) != 0 { flags |= CGEventFlags.maskAlternate.rawValue }
        if symbolicMods & (1 << 20) != 0 { flags |= CGEventFlags.maskCommand.rawValue }

        return flags
    }

    // MARK: – Internal Voxium Bindings

    /// Checks against the currently registered Voxium hotkey bindings.
    @MainActor
    private static func checkInternalBindings(
        combo: KeyCombo,
        excluding: HotkeyAction?
    ) -> [ShortcutConflict] {
        var results: [ShortcutConflict] = []

        for action in HotkeyAction.allCases {
            // Skip the action being re-bound.
            if let excluding, excluding == action { continue }

            guard let existing = HotkeyManager.shared.currentCombo(for: action) else { continue }

            if existing == combo {
                results.append(ShortcutConflict(
                    combo: combo,
                    source: .voxium(action: action)
                ))
            }
        }

        return results
    }
}
