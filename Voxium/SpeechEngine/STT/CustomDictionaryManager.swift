// CustomDictionaryManager.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData
import os.log

// MARK: - CustomDictionaryManager

/// Manages active `CustomDictionary` instances and provides a merged set of
/// contextual strings for `SFSpeechRecognizer` to improve domain-specific
/// recognition accuracy.
///
/// This manager bridges the SwiftData `CustomDictionary` model with the
/// Speech framework's `contextualStrings` API.
@MainActor
final class CustomDictionaryManager: ObservableObject {

    // MARK: – Published State

    /// The number of currently active dictionaries.
    @Published private(set) var activeDictionaryCount: Int = 0

    /// The total number of unique terms across all active dictionaries.
    @Published private(set) var activeTermCount: Int = 0

    // MARK: – Private State

    /// Cache of merged terms from all active dictionaries.
    private var cachedTerms: [String] = []

    /// Whether the cache needs to be rebuilt.
    private var cacheInvalid: Bool = true

    /// In-memory dictionaries when no SwiftData context is available.
    private var inMemoryDictionaries: [CustomDictionary] = []

    /// Optional SwiftData model context for persisted dictionaries.
    private var modelContext: ModelContext?

    private let logger = Logger(subsystem: "com.voxium.app", category: "CustomDictionaryManager")

    // MARK: – Init

    /// Creates a manager backed by an optional `ModelContext`.
    ///
    /// - Parameter modelContext: The SwiftData model context. When `nil`, the
    ///   manager operates with in-memory dictionaries only.
    init(modelContext: ModelContext? = nil) {
        self.modelContext = modelContext
    }

    // MARK: – Public API: Term Management

    /// Adds a single term to the specified dictionary (or the default one).
    ///
    /// - Parameters:
    ///   - term: The vocabulary term to add.
    ///   - dictionaryName: The dictionary to add the term to. Defaults to "Default".
    func add(term: String, toDictionary dictionaryName: String = "Default") {
        let dict = findOrCreateDictionary(named: dictionaryName)
        guard !dict.terms.contains(term) else { return }

        dict.terms.append(term)
        cacheInvalid = true
        refreshCounts()

        logger.info("Added term '\(term)' to dictionary '\(dictionaryName)'")
    }

    /// Removes a term from the specified dictionary.
    ///
    /// - Parameters:
    ///   - term: The vocabulary term to remove.
    ///   - dictionaryName: The dictionary to remove the term from. Defaults to "Default".
    func remove(term: String, fromDictionary dictionaryName: String = "Default") {
        guard let dict = findDictionary(named: dictionaryName) else { return }
        dict.terms.removeAll { $0 == term }
        cacheInvalid = true
        refreshCounts()

        logger.info("Removed term '\(term)' from dictionary '\(dictionaryName)'")
    }

    /// Adds multiple terms at once to the specified dictionary.
    ///
    /// - Parameters:
    ///   - terms: The vocabulary terms to add.
    ///   - dictionaryName: The target dictionary name.
    func addTerms(_ terms: [String], toDictionary dictionaryName: String = "Default") {
        let dict = findOrCreateDictionary(named: dictionaryName)
        let existing = Set(dict.terms)
        let newTerms = terms.filter { !existing.contains($0) }
        dict.terms.append(contentsOf: newTerms)
        cacheInvalid = true
        refreshCounts()
    }

    // MARK: – Public API: Dictionary Management

    /// Returns all active dictionaries.
    func activeDictionaries() -> [CustomDictionary] {
        let all = allDictionaries()
        return all.filter(\.isActive)
    }

    /// Returns all dictionaries (active and inactive).
    func allDictionaries() -> [CustomDictionary] {
        if let context = modelContext {
            let descriptor = FetchDescriptor<CustomDictionary>()
            return (try? context.fetch(descriptor)) ?? []
        }
        return inMemoryDictionaries
    }

    /// Activates a dictionary by name.
    func activate(dictionaryNamed name: String) {
        guard let dict = findDictionary(named: name) else { return }
        dict.isActive = true
        cacheInvalid = true
        refreshCounts()
    }

    /// Deactivates a dictionary by name.
    func deactivate(dictionaryNamed name: String) {
        guard let dict = findDictionary(named: name) else { return }
        dict.isActive = false
        cacheInvalid = true
        refreshCounts()
    }

    /// Deletes a dictionary by name.
    func deleteDictionary(named name: String) {
        if let context = modelContext {
            let all = allDictionaries()
            if let dict = all.first(where: { $0.name == name }) {
                context.delete(dict)
            }
        } else {
            inMemoryDictionaries.removeAll { $0.name == name }
        }
        cacheInvalid = true
        refreshCounts()
    }

    // MARK: – Public API: Contextual Strings

    /// Returns all unique terms from active dictionaries, suitable for
    /// passing to `SFSpeechAudioBufferRecognitionRequest.contextualStrings`.
    ///
    /// Results are cached and only recomputed when dictionaries change.
    func allActiveTerms() -> [String] {
        if !cacheInvalid {
            return cachedTerms
        }

        let active = activeDictionaries()
        var uniqueTerms = Set<String>()
        for dict in active {
            for term in dict.terms {
                uniqueTerms.insert(term)
            }
        }

        cachedTerms = Array(uniqueTerms).sorted()
        cacheInvalid = false

        activeDictionaryCount = active.count
        activeTermCount = cachedTerms.count

        return cachedTerms
    }

    // MARK: – Private Helpers

    /// Finds a dictionary by name, searching both persisted and in-memory stores.
    private func findDictionary(named name: String) -> CustomDictionary? {
        allDictionaries().first { $0.name == name }
    }

    /// Finds or creates a dictionary with the given name.
    private func findOrCreateDictionary(named name: String) -> CustomDictionary {
        if let existing = findDictionary(named: name) {
            return existing
        }

        let dict = CustomDictionary(name: name, terms: [], isActive: true)

        if let context = modelContext {
            context.insert(dict)
        } else {
            inMemoryDictionaries.append(dict)
        }

        return dict
    }

    /// Updates published counts from current data.
    private func refreshCounts() {
        let active = activeDictionaries()
        activeDictionaryCount = active.count
        activeTermCount = active.reduce(0) { $0 + $1.terms.count }
    }
}
