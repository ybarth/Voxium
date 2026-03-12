// FloatingDockView.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - FloatingDockView

/// The SwiftUI content hosted inside `FloatingDockWindow`.
/// Displays a header, repository placeholder, and playback controls.
struct FloatingDockView: View {

    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().background(ForgeTheme.cooledSteel.opacity(0.3))
            repositoryPlaceholder
            Divider().background(ForgeTheme.cooledSteel.opacity(0.3))
            playbackControls
        }
        .frame(width: 300)
        .background(ForgeTheme.forgeBlack)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ForgeTheme.cooledSteel.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
    }

    // MARK: – Header

    private var headerBar: some View {
        HStack {
            Text("Voxium")
                .font(ForgeTheme.titleFont(size: 14))
                .foregroundStyle(ForgeTheme.steamWhite)

            Spacer()

            BuildBadge()

            Button {
                appState.toggleDock()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .buttonStyle(.plain)
            .help("Hide Dock")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: – Repository Placeholder

    private var repositoryPlaceholder: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "tray.2")
                .font(.system(size: 28))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
            Text("No Ingots Yet")
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(ForgeTheme.cooledSteel)
            Text("Capture a clip or start dictating to begin.")
                .font(ForgeTheme.captionFont(size: 11))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .padding(.horizontal, 14)
    }

    // MARK: – Playback Controls

    private var playbackControls: some View {
        HStack(spacing: 16) {
            // Dictation toggle
            Button {
                if appState.isRecording {
                    appState.stopDictation()
                } else {
                    appState.startDictation()
                }
            } label: {
                Image(systemName: appState.isRecording ? "mic.fill" : "mic")
                    .font(.system(size: 16))
                    .foregroundStyle(appState.isRecording ? ForgeTheme.emberRed : ForgeTheme.steamWhite)
            }
            .buttonStyle(.plain)
            .help(appState.isRecording ? "Stop Dictation" : "Start Dictation")

            Spacer()

            // Playback toggle
            Button {
                appState.togglePlayback()
            } label: {
                Image(systemName: appState.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(ForgeTheme.moltenOrange)
            }
            .buttonStyle(.plain)
            .help(appState.isPlaying ? "Pause" : "Play")

            Spacer()

            // Channel indicator
            Text(appState.activeChannel)
                .font(ForgeTheme.monoFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(ForgeTheme.anvilGray))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

// MARK: - Preview

#Preview("Floating Dock") {
    FloatingDockView()
        .environmentObject(AppState())
}
