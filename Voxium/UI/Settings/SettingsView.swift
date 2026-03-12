// SettingsView.swift
// Voxium – Phase 3 / Phase 8 Settings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - SettingsSection

/// The navigation items for the Settings sidebar.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case apiKeys
    case hotkeys
    case voice
    case highlighting
    case permissions
    case about

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .general:      return "General"
        case .apiKeys:      return "API Keys"
        case .hotkeys:      return "Hotkeys"
        case .voice:        return "Voice"
        case .highlighting: return "Highlighting"
        case .permissions:  return "Permissions"
        case .about:        return "About"
        }
    }

    var iconName: String {
        switch self {
        case .general:      return "gear"
        case .apiKeys:      return "key"
        case .hotkeys:      return "keyboard"
        case .voice:        return "waveform"
        case .highlighting: return "paintbrush.pointed"
        case .permissions:  return "lock.shield"
        case .about:        return "info.circle"
        }
    }
}

// MARK: - SettingsView

/// Main settings window with a sidebar of sections and corresponding detail
/// panels. Covers General, API Keys, Hotkeys, Voice, Highlighting,
/// Permissions, and About.
struct SettingsView: View {

    @State private var selectedSection: SettingsSection = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $selectedSection) { section in
                Label(section.displayName, systemImage: section.iconName)
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(
                        selectedSection == section
                            ? ForgeTheme.moltenOrange
                            : ForgeTheme.steamWhite
                    )
                    .tag(section)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(ForgeTheme.forgeBlack)
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            detailView(for: selectedSection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ForgeTheme.forgeBlack)
        }
        .frame(minWidth: 640, minHeight: 480)
    }

    // MARK: – Detail Routing

    @ViewBuilder
    private func detailView(for section: SettingsSection) -> some View {
        switch section {
        case .general:
            GeneralSettingsPanel()
        case .apiKeys:
            APIKeyPanel()
        case .hotkeys:
            HotkeyConfigView()
        case .voice:
            VoiceSettingsPanel()
        case .highlighting:
            HighlightColorPicker(manager: HighlightLayerManager())
        case .permissions:
            PermissionStatusView()
        case .about:
            AboutPanel()
        }
    }
}

// MARK: - GeneralSettingsPanel

/// General settings: default speed, auto-capture, auto-paste, dock position,
/// sonic feedback toggle.
private struct GeneralSettingsPanel: View {

    @AppStorage("defaultSpeed") private var defaultSpeed: Double = 1.0
    @AppStorage("autoCaptureEnabled") private var autoCaptureEnabled: Bool = true
    @AppStorage("autoPasteEnabled") private var autoPasteEnabled: Bool = false
    @AppStorage("dockPositionRaw") private var dockPositionRaw: String = DockPosition.right.rawValue
    @AppStorage("sonicFeedbackEnabled") private var sonicFeedbackEnabled: Bool = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("General")
                    .font(ForgeTheme.titleFont(size: 18))
                    .foregroundStyle(ForgeTheme.steamWhite)

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Default playback speed.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Default Playback Speed")
                        .font(ForgeTheme.bodyFont(size: 13))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    HStack(spacing: 12) {
                        Slider(value: $defaultSpeed, in: 0.5...3.0, step: 0.1)
                            .frame(maxWidth: 240)
                        Text(String(format: "%.1fx", defaultSpeed))
                            .font(ForgeTheme.monoFont(size: 12))
                            .foregroundStyle(ForgeTheme.cooledSteel)
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                // Auto-capture toggle.
                Toggle("Auto-capture clipboard text", isOn: $autoCaptureEnabled)
                    .toggleStyle(.switch)
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.steamWhite)

                // Auto-paste toggle.
                Toggle("Auto-paste spoken text to frontmost app", isOn: $autoPasteEnabled)
                    .toggleStyle(.switch)
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.steamWhite)

                // Dock position.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Dock Position")
                        .font(ForgeTheme.bodyFont(size: 13))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    Picker("", selection: $dockPositionRaw) {
                        ForEach(DockPosition.allCases, id: \.rawValue) { position in
                            Text(position.displayName).tag(position.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 320)
                }

                // Sonic feedback.
                Toggle("Sonic feedback (click / chime sounds)", isOn: $sonicFeedbackEnabled)
                    .toggleStyle(.switch)
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.steamWhite)

                Spacer()
            }
            .padding(24)
        }
    }
}

// MARK: - VoiceSettingsPanel

/// Placeholder voice settings panel. Full implementation depends on
/// the Voice Profile manager from Phase 7.
private struct VoiceSettingsPanel: View {

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Voice")
                .font(ForgeTheme.titleFont(size: 18))
                .foregroundStyle(ForgeTheme.steamWhite)

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            Text("Voice profile management will appear here once the Voice Profile subsystem is integrated.")
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(ForgeTheme.cooledSteel)

            Spacer()
        }
        .padding(24)
    }
}

// MARK: - AboutPanel

/// About section showing app name, version, build number, and credits.
private struct AboutPanel: View {

    private var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Voxium"
    }

    private var versionString: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            // App icon placeholder.
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(ForgeTheme.moltenGradient)

            Text(appName)
                .font(ForgeTheme.titleFont(size: 24))
                .foregroundStyle(ForgeTheme.steamWhite)

            Text("Version \(versionString)")
                .font(ForgeTheme.bodyFont(size: 14))
                .foregroundStyle(ForgeTheme.cooledSteel)

            BuildBadge(showVersion: true)

            Divider()
                .overlay(ForgeTheme.cooledSteel.opacity(0.3))
                .frame(maxWidth: 200)

            VStack(spacing: 4) {
                Text("The Forge of Voice")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                Text("macOS 15+ (Tahoe) · ARM M-series · Swift 6.0")
                    .font(ForgeTheme.captionFont(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Preview

#Preview("Settings View") {
    SettingsView()
        .frame(width: 700, height: 520)
}
