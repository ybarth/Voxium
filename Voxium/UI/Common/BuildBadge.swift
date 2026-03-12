// BuildBadge.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - BuildBadge

/// A small pill-shaped badge displaying the current build number.
struct BuildBadge: View {

    /// The build number string, sourced from the main bundle.
    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
    }

    /// The marketing version string.
    private var versionString: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0"
    }

    /// When `true`, displays both version and build; otherwise build only.
    var showVersion: Bool = false

    var body: some View {
        Text(label)
            .font(ForgeTheme.monoFont(size: 9))
            .foregroundStyle(ForgeTheme.cooledSteel)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(ForgeTheme.anvilGray)
            )
            .overlay(
                Capsule()
                    .strokeBorder(ForgeTheme.cooledSteel.opacity(0.2), lineWidth: 0.5)
            )
    }

    private var label: String {
        showVersion ? "v\(versionString) (\(buildNumber))" : "b\(buildNumber)"
    }
}

// MARK: - Preview

#Preview("Build Badge") {
    HStack(spacing: 12) {
        BuildBadge()
        BuildBadge(showVersion: true)
    }
    .padding()
    .background(ForgeTheme.forgeBlack)
}
