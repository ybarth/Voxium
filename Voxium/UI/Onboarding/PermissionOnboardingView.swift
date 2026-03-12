// PermissionOnboardingView.swift
// Voxium – Phase 4 System Services
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - PermissionOnboardingView

/// A 3-step guided flow that walks the user through granting each required
/// permission. Displays live status indicators via `PermissionManager` polling.
struct PermissionOnboardingView: View {

    // MARK: – State

    @StateObject private var permissionManager = PermissionManager(pollInterval: 0.8)

    /// The current step index (0 = Accessibility, 1 = Screen Recording, 2 = Microphone).
    @State private var currentStep: Int = 0

    /// Whether the onboarding flow has been completed or skipped.
    @Binding var isComplete: Bool

    // MARK: – Data

    /// Ordered list of permissions to request.
    private let steps: [PermissionType] = [.accessibility, .screenRecording, .microphone]

    // MARK: – Body

    var body: some View {
        VStack(spacing: 0) {

            // ── Header ─────────────────────────────────────────────
            header

            Divider()
                .background(ForgeTheme.cooledSteel.opacity(0.3))

            // ── Step Content ───────────────────────────────────────
            if currentStep < steps.count {
                permissionStepView(for: steps[currentStep])
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                    .id(currentStep)
            } else {
                completionView
            }

            Spacer()

            Divider()
                .background(ForgeTheme.cooledSteel.opacity(0.3))

            // ── Navigation ─────────────────────────────────────────
            navigationBar
        }
        .frame(width: 480, height: 420)
        .background(ForgeTheme.forgeBlack)
        .onAppear {
            permissionManager.startPolling()
        }
        .onDisappear {
            permissionManager.stopPolling()
        }
    }

    // MARK: – Header

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "shield.checkered")
                .font(.system(size: 32))
                .foregroundStyle(ForgeTheme.moltenOrange)

            Text("Permissions Setup")
                .font(ForgeTheme.titleFont(size: 18))
                .foregroundStyle(ForgeTheme.steamWhite)

            Text("Voxium needs a few permissions to work its magic.")
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .multilineTextAlignment(.center)

            // Step indicator dots.
            HStack(spacing: 8) {
                ForEach(0..<steps.count, id: \.self) { index in
                    Circle()
                        .fill(dotColor(for: index))
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 32)
    }

    // MARK: – Permission Step

    private func permissionStepView(for permission: PermissionType) -> some View {
        VStack(spacing: 16) {
            Spacer().frame(height: 8)

            // Icon
            Image(systemName: permission.iconName)
                .font(.system(size: 44))
                .foregroundStyle(ForgeTheme.sparkGold)

            // Title
            Text(permission.displayName)
                .font(ForgeTheme.titleFont(size: 16))
                .foregroundStyle(ForgeTheme.steamWhite)

            // Explanation
            Text(permission.explanation)
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)

            // Live status indicator
            statusBadge(for: permission)

            // Action button
            if permissionManager.status(for: permission) != .granted {
                Button {
                    permissionManager.request(permission: permission)
                } label: {
                    Label("Grant Permission", systemImage: "lock.open")
                }
                .buttonStyle(.forgeButton(isPrimary: true))

                Button {
                    permissionManager.openSystemSettings(for: permission)
                } label: {
                    Label("Open System Settings", systemImage: "gear")
                }
                .buttonStyle(.forgeButton(isPrimary: false))
            } else {
                Label("Permission Granted", systemImage: "checkmark.circle.fill")
                    .font(ForgeTheme.bodyFont(size: 14))
                    .foregroundStyle(.green)
            }

            Spacer()
        }
        .padding(.horizontal, 32)
        .animation(.easeInOut(duration: 0.3), value: permissionManager.status(for: permission))
    }

    // MARK: – Completion

    private var completionView: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 48))
                .foregroundStyle(ForgeTheme.sparkGold)

            Text("All Set!")
                .font(ForgeTheme.titleFont(size: 20))
                .foregroundStyle(ForgeTheme.steamWhite)

            Text("Voxium has all the permissions it needs.")
                .font(ForgeTheme.bodyFont(size: 14))
                .foregroundStyle(ForgeTheme.cooledSteel)

            // Summary of statuses.
            VStack(spacing: 8) {
                ForEach(steps) { permission in
                    HStack {
                        Image(systemName: permission.iconName)
                            .frame(width: 20)
                        Text(permission.displayName)
                            .font(ForgeTheme.bodyFont(size: 13))
                        Spacer()
                        statusBadge(for: permission)
                    }
                    .foregroundStyle(ForgeTheme.steamWhite)
                }
            }
            .padding()
            .forgeCard()
            .frame(maxWidth: 320)

            Spacer()
        }
        .padding(.horizontal, 32)
    }

    // MARK: – Navigation Bar

    private var navigationBar: some View {
        HStack {
            // Skip button
            Button("Skip") {
                isComplete = true
            }
            .buttonStyle(.forgeButton(isPrimary: false))

            Spacer()

            // Step counter
            if currentStep < steps.count {
                Text("Step \(currentStep + 1) of \(steps.count)")
                    .font(ForgeTheme.captionFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }

            Spacer()

            // Next / Done button
            if currentStep < steps.count {
                Button("Next") {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        currentStep += 1
                    }
                }
                .buttonStyle(.forgeButton(isPrimary: true))
            } else {
                Button("Done") {
                    isComplete = true
                }
                .buttonStyle(.forgeButton(isPrimary: true))
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    // MARK: – Helpers

    /// Returns a coloured status badge for the given permission.
    private func statusBadge(for permission: PermissionType) -> some View {
        let status = permissionManager.status(for: permission)
        let (text, color): (String, Color) = {
            switch status {
            case .granted:    return ("Granted", .green)
            case .denied:     return ("Denied", ForgeTheme.emberRed)
            case .restricted: return ("Restricted", ForgeTheme.cooledSteel)
            case .unknown:    return ("Not Set", ForgeTheme.cooledSteel)
            }
        }()

        return Text(text)
            .font(ForgeTheme.captionFont(size: 10))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(color.opacity(0.15))
            )
    }

    /// Returns the dot colour for the step indicator.
    private func dotColor(for index: Int) -> Color {
        if index < currentStep {
            // Completed step.
            let permission = steps[index]
            return permissionManager.status(for: permission) == .granted
                ? .green
                : ForgeTheme.emberRed
        } else if index == currentStep {
            return ForgeTheme.moltenOrange
        } else {
            return ForgeTheme.cooledSteel.opacity(0.4)
        }
    }
}

// MARK: - Preview

#Preview("Permission Onboarding") {
    PermissionOnboardingView(isComplete: .constant(false))
}
