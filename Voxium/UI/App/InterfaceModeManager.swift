// InterfaceModeManager.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import AppKit
import SwiftUI
import Combine

// MARK: - InterfaceModeManager

/// Coordinates the visibility of the floating dock panel and manages the
/// application's activation policy based on which UI surfaces are active.
///
/// When the Settings window is open the app temporarily switches to `.regular`
/// (showing a Dock icon) so the window participates in normal window management.
/// Otherwise the app stays as `.accessory` (no Dock icon).
@MainActor
final class InterfaceModeManager: ObservableObject {

    // MARK: – Dependencies

    private let appState: AppState
    private var cancellables = Set<AnyCancellable>()

    // MARK: – Dock Window

    /// The floating NSPanel that hosts `FloatingDockView`.
    private lazy var dockWindow: FloatingDockWindow = {
        let window = FloatingDockWindow()
        let hostView = NSHostingView(
            rootView: FloatingDockView().environmentObject(appState)
        )
        window.contentView = hostView
        return window
    }()

    // MARK: – Settings Tracking

    /// `true` while the Settings window is visible.
    private var isSettingsOpen: Bool = false

    // MARK: – Init

    init(appState: AppState) {
        self.appState = appState
        observeStateChanges()
    }

    // MARK: – Public API

    /// Shows or hides the dock panel based on `appState.isDockVisible`.
    func syncDockVisibility() {
        if appState.isDockVisible {
            showDock()
        } else {
            hideDock()
        }
    }

    /// Call when the Settings window becomes visible.
    func settingsDidOpen() {
        isSettingsOpen = true
        applyActivationPolicy()
    }

    /// Call when the Settings window is dismissed.
    func settingsDidClose() {
        isSettingsOpen = false
        applyActivationPolicy()
    }

    // MARK: – Dock Window Management

    private func showDock() {
        dockWindow.showWithoutActivation()
    }

    private func hideDock() {
        dockWindow.dismiss()
    }

    // MARK: – Activation Policy

    /// Switches between `.regular` and `.accessory` depending on whether
    /// Settings is open.
    private func applyActivationPolicy() {
        let policy: NSApplication.ActivationPolicy = isSettingsOpen ? .regular : .accessory
        NSApplication.shared.setActivationPolicy(policy)

        if isSettingsOpen {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    // MARK: – Observation

    private func observeStateChanges() {
        // React to isDockVisible changes.
        appState.$isDockVisible
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncDockVisibility()
            }
            .store(in: &cancellables)

        // React to interfaceMode changes.
        appState.$interfaceMode
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                self?.handleModeChange(mode)
            }
            .store(in: &cancellables)
    }

    /// Updates dock visibility to match the selected interface mode.
    private func handleModeChange(_ mode: InterfaceMode) {
        switch mode {
        case .menuBarOnly:
            appState.isDockVisible = false
        case .dockOnly:
            appState.isDockVisible = true
        case .both:
            // Keep current dock state; user can toggle independently.
            break
        }
    }
}
