// PermissionStatusView.swift
// Voxium – Phase 3 Settings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AVFoundation
import SwiftUI

// MARK: - PermissionKind

/// The system permissions Voxium requires for full functionality.
enum PermissionKind: String, CaseIterable, Identifiable, Sendable {
    case accessibility
    case screenRecording
    case microphone

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .accessibility:   return "Accessibility"
        case .screenRecording: return "Screen Recording"
        case .microphone:      return "Microphone"
        }
    }

    var description: String {
        switch self {
        case .accessibility:
            return "Required for global hotkeys and clipboard monitoring."
        case .screenRecording:
            return "Required for screen OCR text capture."
        case .microphone:
            return "Required for dictation and voice input."
        }
    }

    var iconName: String {
        switch self {
        case .accessibility:   return "hand.raised"
        case .screenRecording: return "rectangle.dashed.badge.record"
        case .microphone:      return "mic"
        }
    }

    /// The System Settings URL (deep link) for this permission.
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

// MARK: - PermissionStatusView

/// Shows the current status of each required macOS permission with
/// coloured indicators, descriptions, and buttons to open System Settings.
struct PermissionStatusView: View {

    @State private var statuses: [PermissionKind: PermissionStatus] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header.
                HStack {
                    Text("Permissions")
                        .font(ForgeTheme.titleFont(size: 18))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    Spacer()
                    Button {
                        recheckAll()
                    } label: {
                        Label("Re-check All", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.forgeButton(isPrimary: false))
                }

                Text("Voxium requires certain macOS permissions to function correctly. Grant each permission in System Settings.")
                    .font(ForgeTheme.captionFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Permission rows.
                ForEach(PermissionKind.allCases) { permission in
                    permissionRow(for: permission)
                }

                // Summary.
                summarySection
            }
            .padding(24)
        }
        .onAppear {
            recheckAll()
        }
    }

    // MARK: – Permission Row

    @ViewBuilder
    private func permissionRow(for permission: PermissionKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                // Icon.
                Image(systemName: permission.iconName)
                    .font(.system(size: 20))
                    .foregroundStyle(ForgeTheme.moltenOrange)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(permission.displayName)
                        .font(ForgeTheme.bodyFont(size: 14))
                        .foregroundStyle(ForgeTheme.steamWhite)

                    Text(permission.description)
                        .font(ForgeTheme.captionFont(size: 11))
                        .foregroundStyle(ForgeTheme.cooledSteel)
                }

                Spacer()

                // Status indicator.
                statusIndicator(for: permission)

                // Open System Settings button.
                Button {
                    openSystemSettings(for: permission)
                } label: {
                    Label("Open Settings", systemImage: "arrow.up.forward.app")
                        .font(ForgeTheme.captionFont(size: 11))
                }
                .buttonStyle(.forgeButton(isPrimary: false))
            }
        }
        .padding(12)
        .forgeCard(cornerRadius: 10)
    }

    // MARK: – Status Indicator

    @ViewBuilder
    private func statusIndicator(for permission: PermissionKind) -> some View {
        let status = statuses[permission] ?? .unknown
        HStack(spacing: 4) {
            Image(systemName: status.iconName)
                .font(.system(size: 14))
            Text(status.label)
                .font(ForgeTheme.captionFont(size: 10))
        }
        .foregroundStyle(status.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule().fill(status.color.opacity(0.15))
        )
    }

    // MARK: – Summary

    @ViewBuilder
    private var summarySection: some View {
        let allGranted = PermissionKind.allCases.allSatisfy { statuses[$0] == .granted }
        let anyDenied = PermissionKind.allCases.contains { statuses[$0] == .denied }

        Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

        if allGranted {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                Text("All permissions granted. Voxium is ready.")
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.steamWhite)
            }
        } else if anyDenied {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(ForgeTheme.emberRed)
                Text("Some permissions are denied. Voxium may not function correctly.")
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.emberRed)
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "questionmark.circle")
                    .foregroundStyle(ForgeTheme.sparkGold)
                Text("Some permissions have not been determined. Grant them to enable full functionality.")
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.sparkGold)
            }
        }
    }

    // MARK: – Actions

    private func recheckAll() {
        for permission in PermissionKind.allCases {
            statuses[permission] = checkPermission(permission)
        }
    }

    /// Checks the current authorization status for a given permission.
    private func checkPermission(_ permission: PermissionKind) -> PermissionStatus {
        switch permission {
        case .accessibility:
            // Check Accessibility API trust status.
            let trusted = AXIsProcessTrusted()
            return trusted ? .granted : .denied

        case .screenRecording:
            // Screen recording permission can be checked by attempting to
            // create a CGWindowList image. If it succeeds for a non-owned
            // window, permission is granted.
            if let windowList = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] {
                let hasNonSelfWindow = windowList.contains { info in
                    let ownerPID = info[kCGWindowOwnerPID as String] as? Int32 ?? 0
                    return ownerPID != ProcessInfo.processInfo.processIdentifier
                }
                return hasNonSelfWindow ? .granted : .unknown
            }
            return .unknown

        case .microphone:
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:          return .granted
            case .denied, .restricted: return .denied
            case .notDetermined:       return .unknown
            @unknown default:          return .unknown
            }
        }
    }

    /// Opens System Settings to the relevant privacy pane.
    private func openSystemSettings(for permission: PermissionKind) {
        guard let url = permission.systemSettingsURL else { return }
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Preview

#Preview("Permission Status") {
    PermissionStatusView()
        .frame(width: 560, height: 500)
}
