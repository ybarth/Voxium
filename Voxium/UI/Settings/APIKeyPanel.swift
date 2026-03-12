// APIKeyPanel.swift
// Voxium – Phase 3 Settings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - APIProvider

/// Enumerates the third-party API providers whose keys Voxium can store.
enum APIProvider: String, CaseIterable, Identifiable, Sendable {
    case openAI       = "OpenAI"
    case anthropic    = "Anthropic"
    case gemini       = "Gemini"
    case replicate    = "Replicate"
    case elevenLabs   = "ElevenLabs"
    case perplexity   = "Perplexity"
    case huggingFace  = "HuggingFace"
    case speechify    = "Speechify"

    var id: String { rawValue }

    /// The Keychain service key for storing this provider's API key.
    var keychainKey: String {
        "com.voxium.apikey.\(rawValue.lowercased())"
    }

    /// SF Symbol icon for each provider.
    var iconName: String {
        switch self {
        case .openAI:      return "brain"
        case .anthropic:   return "sparkle"
        case .gemini:      return "diamond"
        case .replicate:   return "arrow.2.squarepath"
        case .elevenLabs:  return "waveform"
        case .perplexity:  return "magnifyingglass.circle"
        case .huggingFace: return "face.smiling"
        case .speechify:   return "speaker.wave.3"
        }
    }
}

// MARK: - APIKeyStatus

/// The current state of a stored API key.
enum APIKeyStatus: Sendable {
    case notSet
    case stored
    case invalid
    case testing

    var label: String {
        switch self {
        case .notSet:  return "Not Set"
        case .stored:  return "Stored"
        case .invalid: return "Invalid"
        case .testing: return "Testing…"
        }
    }

    var iconName: String {
        switch self {
        case .notSet:  return "minus.circle"
        case .stored:  return "checkmark.circle.fill"
        case .invalid: return "xmark.circle.fill"
        case .testing: return "arrow.triangle.2.circlepath"
        }
    }

    var color: Color {
        switch self {
        case .notSet:  return ForgeTheme.cooledSteel
        case .stored:  return .green
        case .invalid: return ForgeTheme.emberRed
        case .testing: return ForgeTheme.sparkGold
        }
    }
}

// MARK: - APIKeyPanel

/// Settings panel for entering, saving, and testing API keys for each
/// third-party provider. Keys are persisted to the macOS Keychain via
/// `SecureKeyStore` (when available) or `@AppStorage` as a fallback.
struct APIKeyPanel: View {

    @State private var keyValues: [APIProvider: String] = [:]
    @State private var statuses: [APIProvider: APIKeyStatus] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header.
                HStack {
                    Text("API Keys")
                        .font(ForgeTheme.titleFont(size: 18))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    Spacer()
                    Button {
                        importFromEnv()
                    } label: {
                        Label("Import from .env", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.forgeButton(isPrimary: false))
                }

                Text("Keys are stored securely in the macOS Keychain.")
                    .font(ForgeTheme.captionFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Provider rows.
                ForEach(APIProvider.allCases) { provider in
                    providerRow(for: provider)
                    if provider != APIProvider.allCases.last {
                        Divider().overlay(ForgeTheme.cooledSteel.opacity(0.15))
                    }
                }
            }
            .padding(24)
        }
        .onAppear {
            loadKeyStatuses()
        }
    }

    // MARK: – Provider Row

    @ViewBuilder
    private func providerRow(for provider: APIProvider) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: provider.iconName)
                    .font(.system(size: 14))
                    .foregroundStyle(ForgeTheme.moltenOrange)
                    .frame(width: 20)

                Text(provider.rawValue)
                    .font(ForgeTheme.bodyFont(size: 14))
                    .foregroundStyle(ForgeTheme.steamWhite)

                Spacer()

                // Status indicator.
                statusBadge(for: provider)
            }

            HStack(spacing: 8) {
                SecureField(
                    "\(provider.rawValue) API Key",
                    text: Binding(
                        get: { keyValues[provider] ?? "" },
                        set: { keyValues[provider] = $0 }
                    )
                )
                .textFieldStyle(.plain)
                .font(ForgeTheme.monoFont(size: 12))
                .foregroundStyle(ForgeTheme.steamWhite)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ForgeTheme.anvilGray)
                )
                .frame(maxWidth: 360)

                Button("Save") {
                    saveKey(for: provider)
                }
                .buttonStyle(.forgeButton())
                .disabled((keyValues[provider] ?? "").isEmpty)

                Button("Test") {
                    testKey(for: provider)
                }
                .buttonStyle(.forgeButton(isPrimary: false))
                .disabled(statuses[provider] == .notSet)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: – Status Badge

    @ViewBuilder
    private func statusBadge(for provider: APIProvider) -> some View {
        let status = statuses[provider] ?? .notSet
        HStack(spacing: 4) {
            Image(systemName: status.iconName)
                .font(.system(size: 11))
            Text(status.label)
                .font(ForgeTheme.captionFont(size: 10))
        }
        .foregroundStyle(status.color)
    }

    // MARK: – Actions

    private func loadKeyStatuses() {
        for provider in APIProvider.allCases {
            let stored = loadKeyFromKeychain(provider: provider)
            if let stored, !stored.isEmpty {
                statuses[provider] = .stored
                // Do not populate keyValues with stored key for security.
            } else {
                statuses[provider] = .notSet
            }
        }
    }

    private func saveKey(for provider: APIProvider) {
        guard let value = keyValues[provider], !value.isEmpty else { return }
        saveKeyToKeychain(provider: provider, key: value)
        statuses[provider] = .stored
        // Clear the input after saving.
        keyValues[provider] = ""
    }

    private func testKey(for provider: APIProvider) {
        statuses[provider] = .testing

        // Simulate a test with a brief delay.
        // In production, this would call the provider's validation endpoint.
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            await MainActor.run {
                let stored = loadKeyFromKeychain(provider: provider)
                if let stored, !stored.isEmpty {
                    statuses[provider] = .stored
                } else {
                    statuses[provider] = .invalid
                }
            }
        }
    }

    private func importFromEnv() {
        // Attempt to read API keys from a .env file in the app's support directory.
        // This calls SecureKeyStore.migrateFromEnv() when that subsystem exists.
        let envURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".voxium.env")

        guard FileManager.default.fileExists(atPath: envURL.path),
              let contents = try? String(contentsOf: envURL, encoding: .utf8) else {
            return
        }

        let providerKeyMap: [String: APIProvider] = [
            "OPENAI_API_KEY":      .openAI,
            "ANTHROPIC_API_KEY":   .anthropic,
            "GEMINI_API_KEY":      .gemini,
            "REPLICATE_API_KEY":   .replicate,
            "ELEVENLABS_API_KEY":  .elevenLabs,
            "PERPLEXITY_API_KEY":  .perplexity,
            "HUGGINGFACE_API_KEY": .huggingFace,
            "SPEECHIFY_API_KEY":   .speechify
        ]

        for line in contents.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#"), trimmed.contains("=") else { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let key = String(parts[0]).trimmingCharacters(in: .whitespaces)
            let value = String(parts[1]).trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if let provider = providerKeyMap[key], !value.isEmpty {
                saveKeyToKeychain(provider: provider, key: value)
                statuses[provider] = .stored
            }
        }
    }

    // MARK: – Keychain Helpers

    /// Saves an API key to the macOS Keychain.
    private func saveKeyToKeychain(provider: APIProvider, key: String) {
        let service = provider.keychainKey
        let account = "apikey"

        // Delete any existing item.
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        // Add the new key.
        guard let data = key.data(using: .utf8) else { return }
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    /// Loads an API key from the macOS Keychain.
    private func loadKeyFromKeychain(provider: APIProvider) -> String? {
        let service = provider.keychainKey
        let account = "apikey"

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8) else {
            return nil
        }
        return key
    }
}

// MARK: - Preview

#Preview("API Key Panel") {
    APIKeyPanel()
        .frame(width: 560, height: 600)
}
