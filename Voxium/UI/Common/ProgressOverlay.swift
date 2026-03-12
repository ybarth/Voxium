// ProgressOverlay.swift
// Voxium – Phase 3 Common UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - ProgressOverlay

/// A semi-transparent overlay displayed during async operations such as
/// smelter pipeline processing, AI calls, or document import/export.
///
/// Shows a centred progress indicator with a label and an optional cancel button.
struct ProgressOverlay: View {

    /// A human-readable label describing the ongoing operation.
    var label: String = "Processing…"

    /// The current progress value (0.0 – 1.0). Pass `nil` for an indeterminate spinner.
    var progress: Double? = nil

    /// When non-nil, a cancel button is shown and this closure is called on tap.
    var onCancel: (() -> Void)? = nil

    var body: some View {
        ZStack {
            // Semi-transparent backdrop.
            ForgeTheme.forgeBlack
                .opacity(0.65)
                .ignoresSafeArea()

            // Centre card.
            VStack(spacing: 16) {
                if let progress {
                    ProgressView(value: progress, total: 1.0)
                        .progressViewStyle(.linear)
                        .tint(ForgeTheme.moltenOrange)
                        .frame(width: 180)
                } else {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .controlSize(.regular)
                        .tint(ForgeTheme.moltenOrange)
                }

                Text(label)
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.steamWhite)
                    .multilineTextAlignment(.center)

                if let progress {
                    Text("\(Int(progress * 100))%")
                        .font(ForgeTheme.monoFont(size: 11))
                        .foregroundStyle(ForgeTheme.cooledSteel)
                }

                if let onCancel {
                    Button("Cancel") {
                        onCancel()
                    }
                    .buttonStyle(.forgeButton(isPrimary: false))
                }
            }
            .padding(28)
            .forgeCard(cornerRadius: 16)
            .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
        }
        .transition(.opacity)
    }
}

// MARK: - View Extension

extension View {

    /// Conditionally overlays a `ProgressOverlay` on top of this view.
    ///
    /// - Parameters:
    ///   - isPresented: Binding that controls visibility.
    ///   - label: The label text shown on the overlay.
    ///   - progress: Optional determinate progress (0.0 – 1.0).
    ///   - onCancel: Optional cancel handler. If `nil`, no cancel button is shown.
    func progressOverlay(
        isPresented: Binding<Bool>,
        label: String = "Processing…",
        progress: Double? = nil,
        onCancel: (() -> Void)? = nil
    ) -> some View {
        ZStack {
            self
            if isPresented.wrappedValue {
                ProgressOverlay(
                    label: label,
                    progress: progress,
                    onCancel: onCancel
                )
                .animation(.easeInOut(duration: 0.2), value: isPresented.wrappedValue)
            }
        }
    }
}

// MARK: - Preview

#Preview("Progress Overlay – Indeterminate") {
    Color.gray
        .frame(width: 400, height: 300)
        .overlay {
            ProgressOverlay(label: "Smelting ingot…", onCancel: { })
        }
}

#Preview("Progress Overlay – Determinate") {
    Color.gray
        .frame(width: 400, height: 300)
        .overlay {
            ProgressOverlay(label: "Importing document…", progress: 0.67, onCancel: { })
        }
}
