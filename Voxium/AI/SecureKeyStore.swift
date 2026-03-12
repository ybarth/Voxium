// SecureKeyStore.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import Security

// MARK: - SecureKeyStoreError

/// Errors specific to Keychain operations.
enum SecureKeyStoreError: Error, Sendable, LocalizedError {
    case saveFailed(status: OSStatus)
    case retrievalFailed(status: OSStatus)
    case deletionFailed(status: OSStatus)
    case encodingFailed
    case envFileNotFound(path: String)
    case envParsingFailed(line: String)

    var errorDescription: String? {
        switch self {
        case .saveFailed(let status):
            "Keychain save failed (OSStatus \(status)): \(SecureKeyStore.statusMessage(status))"
        case .retrievalFailed(let status):
            "Keychain retrieval failed (OSStatus \(status)): \(SecureKeyStore.statusMessage(status))"
        case .deletionFailed(let status):
            "Keychain deletion failed (OSStatus \(status)): \(SecureKeyStore.statusMessage(status))"
        case .encodingFailed:
            "Failed to encode value to UTF-8 data."
        case .envFileNotFound(let path):
            ".env file not found at \(path)"
        case .envParsingFailed(let line):
            "Failed to parse .env line: \(line)"
        }
    }
}

// MARK: - SecureKeyStore

/// Wraps the macOS Keychain (Security.framework) to securely store and
/// retrieve API keys for AI providers.
///
/// Uses `kSecClassGenericPassword` with service `com.voxium.apikeys`.
/// All operations are synchronous Keychain calls and are safe to invoke
/// from any concurrency context.
struct SecureKeyStore: Sendable {

    // MARK: – Constants

    /// Keychain service identifier scoped to Voxium API keys.
    static let serviceName = "com.voxium.apikeys"

    // MARK: – Predefined Key Names

    /// Canonical key names for each supported provider.
    enum KeyName {
        static let openAI = "OPENAI_API_KEY"
        static let anthropic = "ANTHROPIC_API_KEY"
        static let gemini = "GEMINI_API_KEY"
        static let replicate = "REPLICATE_API_TOKEN"
        static let elevenLabs = "ELEVENLABS_API_KEY"
        static let perplexity = "PERPLEXITY_API_KEY"

        /// Returns the canonical key name for a given provider.
        static func name(for provider: AIProviderID) -> String {
            switch provider {
            case .openAI:       return openAI
            case .anthropic:    return anthropic
            case .gemini:       return gemini
            case .replicate:    return replicate
            case .elevenLabs:   return elevenLabs
            case .perplexity:   return perplexity
            }
        }
    }

    // MARK: – Save

    /// Stores `value` in the Keychain under `key`. If an entry already exists
    /// for the same key, it is updated in place.
    ///
    /// - Parameters:
    ///   - key: The account / identifier for this credential.
    ///   - value: The secret value to store.
    /// - Throws: `SecureKeyStoreError.saveFailed` on Keychain failure.
    static func save(key: String, value: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw SecureKeyStoreError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
        ]

        // Attempt to delete any existing item first to avoid errSecDuplicateItem.
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw SecureKeyStoreError.saveFailed(status: status)
        }
    }

    // MARK: – Retrieve

    /// Reads the secret value for `key` from the Keychain.
    ///
    /// - Parameter key: The account / identifier to look up.
    /// - Returns: The stored string, or `nil` if no entry exists.
    static func retrieve(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecReturnData as String:  true,
            kSecMatchLimit as String:  kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    // MARK: – Delete

    /// Removes the Keychain entry for `key`.
    ///
    /// - Parameter key: The account / identifier to delete.
    /// - Throws: `SecureKeyStoreError.deletionFailed` unless the item was
    ///   successfully removed or did not exist.
    static func delete(key: String) throws {
        let query: [String: Any] = [
            kSecClass as String:       kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecureKeyStoreError.deletionFailed(status: status)
        }
    }

    // MARK: – Environment Migration

    /// Reads API keys from a `.env`-style file and stores each one in the
    /// Keychain.
    ///
    /// Expected format (one per line):
    /// ```
    /// OPENAI_API_KEY=sk-abc123
    /// ANTHROPIC_API_KEY=sk-ant-...
    /// ```
    ///
    /// Lines starting with `#` and blank lines are ignored.
    ///
    /// - Parameters:
    ///   - envPath: Absolute path to the `.env` file.
    ///   - deleteAfterMigration: When `true`, the `.env` file is deleted
    ///     after all keys are successfully migrated.
    /// - Returns: The number of keys migrated.
    @discardableResult
    static func migrateFromEnv(
        envPath: String,
        deleteAfterMigration: Bool = false
    ) throws -> Int {
        let url = URL(fileURLWithPath: envPath)
        guard FileManager.default.fileExists(atPath: envPath) else {
            throw SecureKeyStoreError.envFileNotFound(path: envPath)
        }

        let contents = try String(contentsOf: url, encoding: .utf8)
        let lines = contents.components(separatedBy: .newlines)

        var migratedCount = 0
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }

            guard let equalsIndex = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[trimmed.startIndex ..< equalsIndex])
                .trimmingCharacters(in: .whitespaces)
            let value = String(trimmed[trimmed.index(after: equalsIndex)...])
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))

            guard !key.isEmpty, !value.isEmpty else { continue }

            try save(key: key, value: value)
            migratedCount += 1
        }

        if deleteAfterMigration && migratedCount > 0 {
            try? FileManager.default.removeItem(at: url)
        }

        return migratedCount
    }

    // MARK: – Convenience

    /// Retrieves the API key for a specific AI provider from the Keychain.
    static func apiKey(for provider: AIProviderID) -> String? {
        retrieve(key: KeyName.name(for: provider))
    }

    /// Stores the API key for a specific AI provider in the Keychain.
    static func setAPIKey(_ value: String, for provider: AIProviderID) throws {
        try save(key: KeyName.name(for: provider), value: value)
    }

    // MARK: – Status Message Helper

    /// Returns a human-readable message for common Keychain OSStatus codes.
    static func statusMessage(_ status: OSStatus) -> String {
        switch status {
        case errSecSuccess:            return "Success"
        case errSecDuplicateItem:      return "Duplicate item"
        case errSecItemNotFound:       return "Item not found"
        case errSecAuthFailed:         return "Authentication failed"
        case errSecInteractionNotAllowed: return "Interaction not allowed"
        case errSecDecode:             return "Decode error"
        default:
            if let message = SecCopyErrorMessageString(status, nil) {
                return message as String
            }
            return "Unknown error"
        }
    }
}
