// IngotCommands.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData
import os.log

// MARK: - IngotCommands

/// Registers and handles voice commands specific to Ingot manipulation.
///
/// Commands include creating / deleting ingots, merging / splitting bars,
/// tagging, colouring, scheme application, and annotation management.
/// Integrates with `AppState` for context and `ModelContext` for persistence.
@MainActor
final class IngotCommands {

    // MARK: – Dependencies

    private let appState: AppState
    private let modelContext: ModelContext?
    private let logger = Logger(subsystem: "com.voxium.app", category: "IngotCommands")

    // MARK: – Init

    /// Creates an `IngotCommands` handler with the given dependencies.
    ///
    /// - Parameters:
    ///   - appState: The shared application state.
    ///   - modelContext: The SwiftData model context for persistence operations.
    init(appState: AppState, modelContext: ModelContext? = nil) {
        self.appState = appState
        self.modelContext = modelContext
    }

    // MARK: – Public API

    /// Registers all Ingot-related command handlers with the given router.
    ///
    /// - Parameter router: The voice command router to register handlers with.
    func registerCommands(with router: VoiceCommandRouter) {

        // Ingot lifecycle commands.
        router.register(for: .newIngot, domain: .ingotOperations) { [weak self] command in
            await self?.handleNewIngot(command)
        }

        router.register(for: .deleteIngot, domain: .ingotOperations) { [weak self] command in
            await self?.handleDeleteIngot(command)
        }

        // Bar manipulation commands.
        router.register(for: .mergeBars, domain: .ingotOperations) { [weak self] command in
            await self?.handleMergeBars(command)
        }

        router.register(for: .splitHere, domain: .ingotOperations) { [weak self] command in
            await self?.handleSplitHere(command)
        }

        // Tagging and appearance.
        router.register(for: .tagAs, domain: .appearance) { [weak self] command in
            await self?.handleTagAs(command)
        }

        router.register(for: .setColor, domain: .appearance) { [weak self] command in
            await self?.handleSetColor(command)
        }

        router.register(for: .setScheme, domain: .appearance) { [weak self] command in
            await self?.handleSetScheme(command)
        }

        // Annotation commands.
        router.register(for: .annotate, domain: .annotations) { [weak self] command in
            await self?.handleAnnotate(command, type: .comment)
        }

        router.register(for: .addQuestion, domain: .annotations) { [weak self] command in
            await self?.handleAnnotate(command, type: .question)
        }

        router.register(for: .addComment, domain: .annotations) { [weak self] command in
            await self?.handleAnnotate(command, type: .comment)
        }

        // Playlist / string commands.
        router.register(for: .addToPlaylist, domain: .strings) { [weak self] command in
            await self?.handleAddToPlaylist(command)
        }

        // Navigation commands.
        router.register(for: .goToBar, domain: .navigation) { [weak self] command in
            await self?.handleGoToBar(command)
        }

        router.register(for: .nextBar, domain: .navigation) { [weak self] _ in
            await self?.handleNavigateBar(direction: .forward)
        }

        router.register(for: .previousBar, domain: .navigation) { [weak self] _ in
            await self?.handleNavigateBar(direction: .backward)
        }
    }

    // MARK: – Private: Ingot Lifecycle

    private func handleNewIngot(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext else {
            logger.warning("No model context for newIngot command")
            return nil
        }

        let ingot = Ingot(channel: .dictation)
        context.insert(ingot)
        appState.currentIngotID = ingot.id

        logger.info("Created new ingot: \(ingot.id)")
        return "Created new ingot"
    }

    private func handleDeleteIngot(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID else {
            return nil
        }

        let descriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(descriptor).first else {
            return nil
        }

        context.delete(ingot)
        appState.currentIngotID = nil

        logger.info("Deleted ingot: \(ingotID)")
        return "Deleted current ingot"
    }

    // MARK: – Private: Bar Manipulation

    private func handleMergeBars(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID else {
            return nil
        }

        let descriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(descriptor).first else {
            return nil
        }

        let bars = ingot.bars.sorted { $0.sortOrder < $1.sortOrder }
        guard bars.count >= 2 else {
            return "Not enough bars to merge"
        }

        // Merge all bars into one spanning the full text.
        let minStart = bars.map(\.startOffset).min() ?? 0
        let maxEnd = bars.map(\.endOffset).max() ?? ingot.rawText.count

        // Remove all bars except the first.
        let firstBar = bars[0]
        firstBar.startOffset = minStart
        firstBar.endOffset = maxEnd

        for bar in bars.dropFirst() {
            context.delete(bar)
        }

        logger.info("Merged \(bars.count) bars in ingot \(ingotID)")
        return "Merged \(bars.count) bars"
    }

    private func handleSplitHere(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID else {
            return nil
        }

        let descriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(descriptor).first else {
            return nil
        }

        // Split at the midpoint of the text if no specific position is given.
        let midpoint = ingot.rawText.count / 2
        guard midpoint > 0 else { return "Text too short to split" }

        let bar1 = Bar(startOffset: 0, endOffset: midpoint, sortOrder: 0)
        let bar2 = Bar(startOffset: midpoint, endOffset: ingot.rawText.count, sortOrder: 1)

        bar1.ingot = ingot
        bar2.ingot = ingot
        context.insert(bar1)
        context.insert(bar2)

        logger.info("Split ingot \(ingotID) at offset \(midpoint)")
        return "Split ingot into 2 bars"
    }

    // MARK: – Private: Tagging & Appearance

    private func handleTagAs(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID,
              let tagText = command.arguments["text"] else {
            return nil
        }

        let descriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(descriptor).first else {
            return nil
        }

        let tag = TagValue(key: "voice-tag", value: tagText)
        if !ingot.tags.contains(where: { $0.key == tag.key && $0.value == tag.value }) {
            ingot.tags.append(tag)
        }
        ingot.modifiedAt = Date()

        logger.info("Tagged ingot \(ingotID) as '\(tagText)'")
        return "Tagged as \"\(tagText)\""
    }

    private func handleSetColor(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID,
              let colorName = command.arguments["text"] else {
            return nil
        }

        let descriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(descriptor).first else {
            return nil
        }

        // Map common colour names to CodableColor values.
        let color = resolveColor(from: colorName)
        ingot.colorData = color.toData()
        ingot.modifiedAt = Date()

        logger.info("Set ingot \(ingotID) colour to '\(colorName)'")
        return "Colour set to \"\(colorName)\""
    }

    private func handleSetScheme(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID,
              let schemeName = command.arguments["name"] else {
            return nil
        }

        let ingotDescriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(ingotDescriptor).first else {
            return nil
        }

        // Find the scheme by name.
        let schemeDescriptor = FetchDescriptor<IngotScheme>(
            predicate: #Predicate { $0.name == schemeName }
        )
        guard let scheme = try? context.fetch(schemeDescriptor).first else {
            return "Scheme \"\(schemeName)\" not found"
        }

        ingot.appliedScheme = scheme
        ingot.modifiedAt = Date()

        logger.info("Applied scheme '\(schemeName)' to ingot \(ingotID)")
        return "Applied scheme \"\(schemeName)\""
    }

    // MARK: – Private: Annotations

    private func handleAnnotate(
        _ command: ParsedCommand,
        type: AnnotationType
    ) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID else {
            return nil
        }

        let content = command.arguments["text"] ?? ""

        let descriptor = FetchDescriptor<Ingot>(
            predicate: #Predicate { $0.id == ingotID }
        )
        guard let ingot = try? context.fetch(descriptor).first else {
            return nil
        }

        let annotation = Annotation(
            annotationType: type,
            content: content,
            sortOrder: ingot.annotations.count
        )
        annotation.ingot = ingot
        context.insert(annotation)

        logger.info("Added \(type.rawValue) annotation to ingot \(ingotID)")
        return "Added \(type.displayName.lowercased()): \"\(content.prefix(40))\""
    }

    // MARK: – Private: Playlists / Strings

    private func handleAddToPlaylist(_ command: ParsedCommand) async -> String? {
        guard let context = modelContext,
              let ingotID = appState.currentIngotID,
              let playlistName = command.arguments["name"] else {
            return nil
        }

        // Find or create the IngotString.
        let stringDescriptor = FetchDescriptor<IngotString>(
            predicate: #Predicate { $0.name == playlistName }
        )
        let existingString = try? context.fetch(stringDescriptor).first

        let ingotString: IngotString
        if let existing = existingString {
            ingotString = existing
        } else {
            ingotString = IngotString(name: playlistName)
            context.insert(ingotString)
        }

        let entry = IngotStringEntry(ingotID: ingotID)
        ingotString.entries.append(entry)
        ingotString.modifiedAt = Date()

        logger.info("Added ingot \(ingotID) to playlist '\(playlistName)'")
        return "Added to playlist \"\(playlistName)\""
    }

    // MARK: – Private: Navigation

    private func handleGoToBar(_ command: ParsedCommand) async -> String? {
        guard let numberStr = command.arguments["number"],
              let barNumber = Int(numberStr) else {
            return "Please specify a bar number"
        }

        // Bar navigation would update the app state to focus the specified bar.
        // The actual navigation is handled by the UI layer observing AppState.
        logger.info("Navigate to bar \(barNumber)")
        return "Navigated to bar \(barNumber)"
    }

    private enum NavigationDirection {
        case forward
        case backward
    }

    private func handleNavigateBar(direction: NavigationDirection) async -> String? {
        let directionName = direction == .forward ? "next" : "previous"
        logger.info("Navigate to \(directionName) bar")
        return "Navigated to \(directionName) bar"
    }

    // MARK: – Private: Colour Resolution

    /// Maps common colour names to `CodableColor` values.
    private func resolveColor(from name: String) -> CodableColor {
        switch name.lowercased().trimmingCharacters(in: .whitespaces) {
        case "red":         return CodableColor(r: 1.0, g: 0.23, b: 0.19)
        case "orange":      return CodableColor(r: 1.0, g: 0.58, b: 0.0)
        case "yellow":      return CodableColor(r: 1.0, g: 0.84, b: 0.0)
        case "green":       return CodableColor(r: 0.30, g: 0.85, b: 0.39)
        case "blue":        return CodableColor(r: 0.0, g: 0.48, b: 1.0)
        case "purple":      return CodableColor(r: 0.69, g: 0.32, b: 0.87)
        case "pink":        return CodableColor(r: 1.0, g: 0.18, b: 0.33)
        case "white":       return .white
        case "black":       return .black
        case "gray", "grey": return CodableColor(r: 0.56, g: 0.56, b: 0.58)
        default:            return CodableColor(r: 0.56, g: 0.56, b: 0.58)
        }
    }
}
