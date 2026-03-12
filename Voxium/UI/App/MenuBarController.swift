// MenuBarController.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - MenuBarController

/// The content view rendered inside the `MenuBarExtra` window.
/// Provides quick access to recent ingots, capture actions, channel switching,
/// dock toggling, and settings.
struct MenuBarController: View {

    @EnvironmentObject private var appState: AppState

    /// Placeholder channels for the switcher.
    private let channels = ["default", "meetings", "research", "personal"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
            Divider().padding(.vertical, 4)
            recentIngotsSection
            Divider().padding(.vertical, 4)
            quickActionsSection
            Divider().padding(.vertical, 4)
            channelSwitcherSection
            Divider().padding(.vertical, 4)
            footerSection
        }
        .padding(12)
        .frame(width: 280)
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Header

    private var headerSection: some View {
        HStack {
            Text("Voxium")
                .font(ForgeTheme.titleFont(size: 14))
                .foregroundStyle(ForgeTheme.steamWhite)
            Spacer()
            BuildBadge(showVersion: true)
        }
    }

    // MARK: – Recent Ingots

    private var recentIngotsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Recent")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .textCase(.uppercase)

            // Placeholder – will be populated by SwiftData query in Phase 2.
            ForEach(0..<3, id: \.self) { index in
                HStack {
                    Image(systemName: "waveform")
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
                    Text("Ingot \(index + 1)")
                        .font(ForgeTheme.bodyFont(size: 12))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    Spacer()
                    Text("0:00")
                        .font(ForgeTheme.monoFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
            }
        }
    }

    // MARK: – Quick Actions

    private var quickActionsSection: some View {
        VStack(spacing: 6) {
            // Capture from clipboard
            MenuBarActionRow(
                icon: "doc.on.clipboard",
                label: "Capture Clipboard",
                shortcut: "Cmd+Shift+V"
            ) {
                // Phase 2: invoke ClipboardMonitor.captureNow()
            }

            // Dictation toggle
            MenuBarActionRow(
                icon: appState.isRecording ? "mic.fill" : "mic",
                label: appState.isRecording ? "Stop Dictation" : "Start Dictation",
                shortcut: "Cmd+Shift+D",
                accentColor: appState.isRecording ? ForgeTheme.emberRed : nil
            ) {
                if appState.isRecording {
                    appState.stopDictation()
                } else {
                    appState.startDictation()
                }
            }

            // Play / Pause
            MenuBarActionRow(
                icon: appState.isPlaying ? "pause.fill" : "play.fill",
                label: appState.isPlaying ? "Pause Playback" : "Play",
                shortcut: "Space",
                accentColor: appState.isPlaying ? ForgeTheme.moltenOrange : nil
            ) {
                appState.togglePlayback()
            }
        }
    }

    // MARK: – Channel Switcher

    private var channelSwitcherSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Channel")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .textCase(.uppercase)

            ForEach(channels, id: \.self) { channel in
                Button {
                    appState.activeChannel = channel
                } label: {
                    HStack {
                        Circle()
                            .fill(channel == appState.activeChannel
                                  ? ForgeTheme.moltenOrange
                                  : ForgeTheme.cooledSteel.opacity(0.3))
                            .frame(width: 6, height: 6)
                        Text(channel)
                            .font(ForgeTheme.bodyFont(size: 12))
                            .foregroundStyle(
                                channel == appState.activeChannel
                                ? ForgeTheme.steamWhite
                                : ForgeTheme.cooledSteel
                            )
                        Spacer()
                        if channel == appState.activeChannel {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(ForgeTheme.moltenOrange)
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: – Footer (Settings + Dock Toggle)

    private var footerSection: some View {
        HStack {
            Button {
                appState.toggleDock()
            } label: {
                Label(
                    appState.isDockVisible ? "Hide Dock" : "Show Dock",
                    systemImage: appState.isDockVisible ? "sidebar.right" : "sidebar.left"
                )
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                // Phase 2: open Settings window via InterfaceModeManager.
                if let url = URL(string: "voxium://settings") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Image(systemName: "gear")
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
    }
}

// MARK: - MenuBarActionRow

/// A reusable row inside the menu bar popover for a single action.
private struct MenuBarActionRow: View {

    let icon: String
    let label: String
    var shortcut: String? = nil
    var accentColor: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .frame(width: 16)
                    .foregroundStyle(accentColor ?? ForgeTheme.steamWhite)
                Text(label)
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)
                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(ForgeTheme.monoFont(size: 9))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

#Preview("Menu Bar Controller") {
    MenuBarController()
        .environmentObject(AppState())
}
