// StringPlaybackControls.swift
// Voxium – Phase 10 Annotations & Ingot Strings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - StringPlaybackState

/// Observable state for sequential playback of an IngotString.
@Observable
final class StringPlaybackState {

    // MARK: – Playback State

    /// Whether playback is currently active.
    var isPlaying: Bool = false

    /// The zero-based index of the currently playing entry.
    var currentEntryIndex: Int = 0

    /// Progress within the current entry (0.0 – 1.0).
    var currentEntryProgress: Double = 0.0

    /// The playback speed multiplier (0.5 – 3.0).
    var speed: Double = 1.0

    /// The total number of entries in the string.
    var totalEntries: Int = 0

    // MARK: – Computed

    /// The one-based display number of the current entry.
    var currentEntryNumber: Int {
        currentEntryIndex + 1
    }

    /// Overall progress through the entire string (0.0 – 1.0).
    var overallProgress: Double {
        guard totalEntries > 0 else { return 0 }
        let entryFraction = 1.0 / Double(totalEntries)
        let base = Double(currentEntryIndex) * entryFraction
        let entryContribution = currentEntryProgress * entryFraction
        return min(base + entryContribution, 1.0)
    }

    /// Whether we can skip backward (not at first entry).
    var canSkipBack: Bool {
        currentEntryIndex > 0
    }

    /// Whether we can skip forward (not at last entry).
    var canSkipForward: Bool {
        currentEntryIndex < totalEntries - 1
    }

    // MARK: – Controls

    func togglePlayback() {
        isPlaying.toggle()
    }

    func skipForward() {
        guard canSkipForward else { return }
        currentEntryIndex += 1
        currentEntryProgress = 0
    }

    func skipBack() {
        guard canSkipBack else { return }
        currentEntryIndex -= 1
        currentEntryProgress = 0
    }

    func reset() {
        isPlaying = false
        currentEntryIndex = 0
        currentEntryProgress = 0
    }
}

// MARK: - StringPlaybackControls

/// A playback bar for sequential IngotString playback with transport controls,
/// progress display, speed control, and export options.
struct StringPlaybackControls: View {

    // MARK: – Properties

    /// The IngotString being played.
    let ingotString: IngotString

    /// The playback state.
    @Bindable var playbackState: StringPlaybackState

    /// Names of the current entries, keyed by index, for display.
    var entryNames: [Int: String] = [:]

    /// Called when the user requests export in a given format.
    var onExport: ((DocumentFormat) -> Void)?

    // MARK: – Computed

    /// Display name for the current entry.
    private var currentEntryName: String {
        if let name = entryNames[playbackState.currentEntryIndex] {
            return name
        }
        return "Entry \(playbackState.currentEntryNumber)"
    }

    /// Formatted speed display.
    private var speedLabel: String {
        String(format: "%.1fx", playbackState.speed)
    }

    // MARK: – Body

    var body: some View {
        VStack(spacing: 0) {
            progressBar
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))
            controlsRow
        }
        .background(ForgeTheme.anvilGray)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.2)),
            alignment: .top
        )
        .onAppear {
            playbackState.totalEntries = ingotString.entryCount
        }
    }

    // MARK: – Subviews

    private var progressBar: some View {
        VStack(spacing: 4) {
            // Overall progress
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    // Track
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ForgeTheme.forgeBlack)
                        .frame(height: 4)

                    // Fill
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ForgeTheme.moltenGradient)
                        .frame(width: geo.size.width * playbackState.overallProgress, height: 4)

                    // Entry markers
                    if playbackState.totalEntries > 1 {
                        ForEach(1..<playbackState.totalEntries, id: \.self) { i in
                            let position = Double(i) / Double(playbackState.totalEntries)
                            Circle()
                                .fill(ForgeTheme.cooledSteel.opacity(0.6))
                                .frame(width: 4, height: 4)
                                .position(x: geo.size.width * position, y: 2)
                        }
                    }
                }
            }
            .frame(height: 4)

            // Current entry indicator
            HStack {
                Text(currentEntryName)
                    .font(ForgeTheme.captionFont(size: 10))
                    .foregroundStyle(ForgeTheme.steamWhite)

                Spacer()

                Text("\(playbackState.currentEntryNumber) / \(playbackState.totalEntries)")
                    .font(ForgeTheme.monoFont(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var controlsRow: some View {
        HStack(spacing: 16) {
            // Speed control
            speedControl

            Spacer()

            // Transport controls
            transportControls

            Spacer()

            // Export button
            exportMenu
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var speedControl: some View {
        HStack(spacing: 6) {
            Image(systemName: "gauge.with.dots.needle.33percent")
                .font(.system(size: 11))
                .foregroundStyle(ForgeTheme.cooledSteel)

            Slider(value: $playbackState.speed, in: 0.5...3.0, step: 0.25)
                .frame(width: 80)
                .tint(ForgeTheme.moltenOrange)

            Text(speedLabel)
                .font(ForgeTheme.monoFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .frame(width: 30, alignment: .trailing)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 20) {
            // Skip back
            Button {
                playbackState.skipBack()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(playbackState.canSkipBack ? ForgeTheme.steamWhite : ForgeTheme.cooledSteel.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!playbackState.canSkipBack)
            .help("Previous entry")

            // Play / Pause
            Button {
                playbackState.togglePlayback()
            } label: {
                Image(systemName: playbackState.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(ForgeTheme.moltenOrange)
            }
            .buttonStyle(.plain)
            .help(playbackState.isPlaying ? "Pause" : "Play")

            // Skip forward
            Button {
                playbackState.skipForward()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(playbackState.canSkipForward ? ForgeTheme.steamWhite : ForgeTheme.cooledSteel.opacity(0.3))
            }
            .buttonStyle(.plain)
            .disabled(!playbackState.canSkipForward)
            .help("Next entry")
        }
    }

    private var exportMenu: some View {
        Menu {
            ForEach(DocumentFormat.allCases, id: \.self) { format in
                Button {
                    onExport?(format)
                } label: {
                    Label(format.displayName, systemImage: exportIcon(for: format))
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 12))
                Text("Export")
                    .font(ForgeTheme.bodyFont(size: 11))
            }
            .foregroundStyle(ForgeTheme.steamWhite)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(ForgeTheme.anvilGray)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(ForgeTheme.cooledSteel.opacity(0.3), lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: – Helpers

    private func exportIcon(for format: DocumentFormat) -> String {
        switch format {
        case .pdf:       return "doc.richtext"
        case .docx:      return "doc.fill"
        case .markdown:  return "text.badge.checkmark"
        case .rtf:       return "doc.text"
        case .plainText: return "doc.plaintext"
        }
    }
}

// MARK: - Preview

#Preview("String Playback Controls") {
    let state = StringPlaybackState()
    state.totalEntries = 5
    state.currentEntryIndex = 2
    state.currentEntryProgress = 0.4

    return StringPlaybackControls(
        ingotString: IngotString(name: "Preview String", entries: []),
        playbackState: state,
        entryNames: [0: "Introduction", 1: "Chapter 1", 2: "Chapter 2", 3: "Chapter 3", 4: "Conclusion"]
    )
    .frame(width: 600)
}
