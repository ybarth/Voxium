// VoxiumApp.swift
// Voxium – Phase 1 Foundation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

@main
struct VoxiumApp: App {

    // MARK: – Delegates & State

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    // MARK: – SwiftData Container

    private static let sharedContainer: ModelContainer = {
        // Register all ValueTransformers before creating the container.
        ParsedSpanArrayTransformer.register()
        TextureSourceTransformer.register()
        TagValueArrayTransformer.register()
        StringDictionaryTransformer.register()
        TranscriptionSegmentArrayTransformer.register()
        StringArrayTransformer.register()
        IngotStringEntryArrayTransformer.register()
        HotkeyBindingsTransformer.register()
        SchemeRuleArrayTransformer.register()

        let schema = Schema([
            Ingot.self,
            Bar.self,
            IngotSnapshot.self,
            AudioRecording.self,
            IngotScheme.self,
            Annotation.self,
            IngotString.self,
            VoiceProfile.self,
            CustomDictionary.self,
            UserPreferences.self,
        ])
        let config = ModelConfiguration(isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Voxium: Failed to create ModelContainer – \(error.localizedDescription)")
        }
    }()

    // MARK: – Scene

    var body: some Scene {

        // ── Menu Bar Extra ────────────────────────────────────────────
        MenuBarExtra("Voxium", systemImage: "waveform.circle.fill") {
            MenuBarController()
                .environmentObject(appState)
                .modelContainer(Self.sharedContainer)
        }
        .menuBarExtraStyle(.window)

        // ── Settings Window (hidden by default) ──────────────────────
        Settings {
            Text("Voxium Settings – Coming Soon")
                .frame(width: 480, height: 320)
                .environmentObject(appState)
                .modelContainer(Self.sharedContainer)
        }
    }

    // MARK: – Init

    init() {
        // Single instance check — log a warning instead of force-terminating
        // during init, which can crash before the app is fully set up.
        if !SingleInstanceGuard.check() {
            // The alert has already been shown; schedule termination after launch.
            DispatchQueue.main.async {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
