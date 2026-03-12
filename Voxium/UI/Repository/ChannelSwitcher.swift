// ChannelSwitcher.swift
// Voxium – Phase 3 Repository UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - ChannelSwitcher

/// A compact, horizontally-scrollable segmented control showing all
/// `IngestionChannel` cases plus an "All" option.
///
/// - Click a channel to toggle its inclusion in the filter set.
/// - Option-click a channel to "solo" it (select only that channel).
/// - Click "All" to clear channel filtering entirely.
struct ChannelSwitcher: View {

    /// The set of currently selected channels. An empty set means "all".
    @Binding var selectedChannels: Set<IngestionChannel>

    var body: some View {
        HStack(spacing: 4) {
            // "All" chip.
            channelChip(label: "All", icon: "tray.full", isSelected: selectedChannels.isEmpty) {
                selectedChannels = []
            }

            ForEach(IngestionChannel.allCases, id: \.self) { channel in
                channelChip(
                    label: channel.displayName,
                    icon: channel.iconName,
                    isSelected: selectedChannels.contains(channel)
                ) {
                    if NSEvent.modifierFlags.contains(.option) {
                        // Option-click: solo this channel.
                        selectedChannels = [channel]
                    } else {
                        toggleChannel(channel)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: – Channel Chip

    @ViewBuilder
    private func channelChip(
        label: String,
        icon: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                Text(label)
                    .font(ForgeTheme.captionFont(size: 10))
            }
            .foregroundStyle(isSelected ? ForgeTheme.steamWhite : ForgeTheme.cooledSteel)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(isSelected ? ForgeTheme.moltenOrange.opacity(0.8) : ForgeTheme.anvilGray)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isSelected ? ForgeTheme.moltenOrange : ForgeTheme.cooledSteel.opacity(0.3),
                        lineWidth: 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: – Toggle Logic

    private func toggleChannel(_ channel: IngestionChannel) {
        if selectedChannels.contains(channel) {
            selectedChannels.remove(channel)
        } else {
            selectedChannels.insert(channel)
        }
    }
}

// MARK: - IngestionChannel + Icon

extension IngestionChannel {

    /// SF Symbol name for each ingestion channel.
    var iconName: String {
        switch self {
        case .clipboard:      return "doc.on.clipboard"
        case .quickCapture:   return "keyboard"
        case .screenOCR:      return "rectangle.dashed.badge.record"
        case .dictation:      return "mic"
        case .documentImport: return "doc.richtext"
        }
    }
}

// MARK: - Preview

#Preview("Channel Switcher") {
    @Previewable @State var channels: Set<IngestionChannel> = []
    ChannelSwitcher(selectedChannels: $channels)
        .padding()
        .background(ForgeTheme.forgeBlack)
}
