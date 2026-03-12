// IngotRowView.swift
// Voxium – Phase 3 Repository UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - IngotRowView

/// A compact row displaying an Ingot in the repository sidebar list.
/// Shows a colour indicator dot, text preview, channel icon, tag pills,
/// bar count badge, relative date, favourite star, and annotation count.
struct IngotRowView: View {

    /// The Ingot to display.
    let ingot: Ingot

    /// Callback when the favourite toggle is tapped.
    var onToggleFavourite: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // Colour indicator dot.
            Circle()
                .fill(ingotSwiftUIColor)
                .frame(width: 8, height: 8)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                // Top line: text preview + channel icon.
                HStack(spacing: 6) {
                    Text(previewText)
                        .font(ForgeTheme.bodyFont(size: 12))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .lineLimit(2)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    // Channel icon.
                    Image(systemName: ingot.channel.iconName)
                        .font(.system(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel)
                        .help(ingot.channel.displayName)
                }

                // Second line: tag pills + bar count.
                HStack(spacing: 4) {
                    // Tag pills (show first three).
                    ForEach(Array(ingot.tags.prefix(3)), id: \.self) { tag in
                        Text(tag.value)
                            .font(ForgeTheme.captionFont(size: 9))
                            .foregroundStyle(ForgeTheme.steamWhite.opacity(0.85))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(ForgeTheme.anvilGray)
                            )
                    }

                    if ingot.tags.count > 3 {
                        Text("+\(ingot.tags.count - 3)")
                            .font(ForgeTheme.captionFont(size: 9))
                            .foregroundStyle(ForgeTheme.cooledSteel)
                    }

                    Spacer(minLength: 0)

                    // Bar count badge.
                    if ingot.barCount > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "rectangle.split.3x1")
                                .font(.system(size: 8))
                            Text("\(ingot.barCount)")
                                .font(ForgeTheme.monoFont(size: 9))
                        }
                        .foregroundStyle(ForgeTheme.cooledSteel)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(ForgeTheme.anvilGray.opacity(0.6))
                        )
                    }
                }

                // Third line: date + favourite + annotation count.
                HStack(spacing: 6) {
                    Text(relativeDate)
                        .font(ForgeTheme.captionFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel)

                    Spacer(minLength: 0)

                    // Annotation count badge.
                    if !ingot.annotations.isEmpty {
                        HStack(spacing: 2) {
                            Image(systemName: "text.bubble")
                                .font(.system(size: 9))
                            Text("\(ingot.annotations.count)")
                                .font(ForgeTheme.monoFont(size: 9))
                        }
                        .foregroundStyle(ForgeTheme.sparkGold)
                    }

                    // Favourite star.
                    Button {
                        onToggleFavourite?()
                    } label: {
                        Image(systemName: isFavourite ? "star.fill" : "star")
                            .font(.system(size: 11))
                            .foregroundStyle(
                                isFavourite ? ForgeTheme.sparkGold : ForgeTheme.cooledSteel.opacity(0.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(isFavourite ? "Remove from favourites" : "Add to favourites")
                }
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
    }

    // MARK: – Helpers

    /// First ~80 characters of the raw text, or a placeholder.
    private var previewText: String {
        if ingot.rawText.isEmpty {
            return "(empty ingot)"
        }
        if ingot.rawText.count <= 80 {
            return ingot.rawText.replacingOccurrences(of: "\n", with: " ")
        }
        let prefix = String(ingot.rawText.prefix(77)).replacingOccurrences(of: "\n", with: " ")
        return prefix + "..."
    }

    /// Whether the ingot has a "favourite" tag.
    private var isFavourite: Bool {
        ingot.tags.contains { $0.key == "favourite" }
    }

    /// The SwiftUI Color derived from the ingot's CodableColor, or a default.
    private var ingotSwiftUIColor: Color {
        ingot.color?.color ?? ForgeTheme.moltenOrange
    }

    /// A human-readable relative date string.
    private var relativeDate: String {
        let now = Date()
        let interval = now.timeIntervalSince(ingot.modifiedAt)

        switch interval {
        case ..<60:
            return "just now"
        case ..<3600:
            let minutes = Int(interval / 60)
            return "\(minutes)m ago"
        case ..<86400:
            let hours = Int(interval / 3600)
            return "\(hours)h ago"
        case ..<172800:
            return "yesterday"
        case ..<604800:
            let days = Int(interval / 86400)
            return "\(days)d ago"
        default:
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .none
            return formatter.string(from: ingot.modifiedAt)
        }
    }
}
