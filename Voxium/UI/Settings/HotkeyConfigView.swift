// HotkeyConfigView.swift
// Voxium – Phase 3 Settings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Carbon.HIToolbox
import CoreGraphics
import SwiftUI

// MARK: - HotkeyRecordingSession

/// Captures the next key combination pressed by the user for binding assignment.
/// Uses a local `NSEvent` monitor to intercept key-down events.
@MainActor
@Observable
final class HotkeyRecordingSession {

    /// Whether a recording session is currently active.
    private(set) var isRecording: Bool = false

    /// The action being recorded for.
    private(set) var recordingAction: HotkeyAction? = nil

    /// The captured key combo, if any.
    private(set) var capturedCombo: KeyCombo? = nil

    /// The event monitor handle.
    private var monitor: Any? = nil

    /// Starts recording mode for the given action.
    func startRecording(for action: HotkeyAction) {
        stopRecording()
        recordingAction = action
        capturedCombo = nil
        isRecording = true

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording else { return event }

            let combo = KeyCombo(
                keyCode: event.keyCode,
                modifiersRawValue: UInt64(event.modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue)
            )

            self.capturedCombo = combo
            self.stopRecording()

            // Consume the event so it doesn't propagate.
            return nil
        }
    }

    /// Stops the current recording session.
    func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    /// Call to clean up the event monitor before releasing.
    func shutdown() {
        stopRecording()
    }
}

// MARK: - HotkeyConfigView

/// A settings panel listing all hotkey bindings with the ability to record
/// new key combos, detect conflicts, and reset to defaults.
struct HotkeyConfigView: View {

    /// Current bindings, keyed by action.
    @State private var bindings: [HotkeyAction: KeyCombo] = {
        var initial: [HotkeyAction: KeyCombo] = [:]
        for action in HotkeyAction.allCases {
            initial[action] = action.defaultKeyCombo
        }
        return initial
    }()

    /// The recording session for capturing new combos.
    @State private var session = HotkeyRecordingSession()

    /// Conflict warnings, if any.
    @State private var conflictWarning: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header.
                HStack {
                    Text("Hotkeys")
                        .font(ForgeTheme.titleFont(size: 18))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    Spacer()
                    Button("Reset to Defaults") {
                        resetToDefaults()
                    }
                    .buttonStyle(.forgeButton(isPrimary: false))
                }

                Text("Click \"Record\" then press the desired key combination.")
                    .font(ForgeTheme.captionFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                // Conflict warning.
                if let warning = conflictWarning {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(ForgeTheme.sparkGold)
                        Text(warning)
                            .font(ForgeTheme.bodyFont(size: 12))
                            .foregroundStyle(ForgeTheme.sparkGold)
                    }
                    .padding(8)
                    .forgeCard(cornerRadius: 8)
                }

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Binding rows.
                ForEach(HotkeyAction.allCases) { action in
                    hotkeyRow(for: action)
                }
            }
            .padding(24)
        }
        .onChange(of: session.capturedCombo) {
            if let combo = session.capturedCombo, let action = session.recordingAction {
                applyBinding(combo, for: action)
            }
        }
    }

    // MARK: – Hotkey Row

    @ViewBuilder
    private func hotkeyRow(for action: HotkeyAction) -> some View {
        HStack(spacing: 12) {
            // Action name.
            Text(action.rawValue)
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(ForgeTheme.steamWhite)
                .frame(width: 160, alignment: .leading)

            // Current binding display.
            Text(bindings[action]?.displayString ?? "–")
                .font(ForgeTheme.monoFont(size: 13))
                .foregroundStyle(ForgeTheme.moltenOrange)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ForgeTheme.anvilGray)
                )
                .frame(minWidth: 80)

            // Record button.
            Button {
                if session.isRecording && session.recordingAction == action {
                    session.stopRecording()
                } else {
                    session.startRecording(for: action)
                }
            } label: {
                Text(isRecording(action) ? "Cancel" : "Record")
                    .font(ForgeTheme.bodyFont(size: 12))
            }
            .buttonStyle(.forgeButton(isPrimary: isRecording(action)))

            // Recording indicator.
            if isRecording(action) {
                Circle()
                    .fill(ForgeTheme.emberRed)
                    .frame(width: 8, height: 8)
                    .opacity(recordingPulseOpacity)
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }

    // MARK: – Helpers

    private func isRecording(_ action: HotkeyAction) -> Bool {
        session.isRecording && session.recordingAction == action
    }

    /// Pulsing opacity for the recording indicator.
    private var recordingPulseOpacity: Double {
        // A simple static value; animation can be added per-view if needed.
        1.0
    }

    private func applyBinding(_ combo: KeyCombo, for action: HotkeyAction) {
        // Check for conflicts.
        let conflicts = bindings.filter { $0.key != action && $0.value == combo }
        if let conflict = conflicts.first {
            conflictWarning = "\"\(combo.displayString)\" is already used by \"\(conflict.key.rawValue)\". The binding was applied anyway — you may want to change one of them."
        } else {
            conflictWarning = nil
        }

        bindings[action] = combo
        persistBindings()
    }

    private func resetToDefaults() {
        for action in HotkeyAction.allCases {
            bindings[action] = action.defaultKeyCombo
        }
        conflictWarning = nil
        persistBindings()
    }

    /// Persists bindings to UserDefaults. A production implementation would
    /// register them with the global HotkeyManager.
    private func persistBindings() {
        var dict: [String: [String: UInt64]] = [:]
        for (action, combo) in bindings {
            dict[action.rawValue] = [
                "keyCode": UInt64(combo.keyCode),
                "modifiers": combo.modifiersRawValue
            ]
        }
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: "hotkeyBindings")
        }
    }
}

// MARK: - Preview

#Preview("Hotkey Config") {
    HotkeyConfigView()
        .frame(width: 560, height: 600)
}
