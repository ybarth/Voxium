// SmelterActor.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - SmelterActor

/// A background model actor for performing SwiftData operations off the main thread.
/// All CRUD operations on Ingots, Bars, Snapshots, Annotations, and IngotStrings
/// are routed through this actor to avoid blocking the UI.
@ModelActor
actor SmelterActor {

    // MARK: - Ingot Operations

    /// Create a new Ingot with the given parameters and persist it.
    /// - Returns: The persistent model ID of the newly created Ingot.
    @discardableResult
    func createIngot(
        rawText: String,
        channel: IngestionChannel = .clipboard,
        tags: [TagValue] = [],
        color: CodableColor? = nil,
        metadata: [String: String] = [:]
    ) throws -> PersistentIdentifier {
        let ingot = Ingot(
            rawText: rawText,
            channel: channel,
            colorData: color?.toData(),
            tags: tags,
            metadata: metadata
        )
        modelContext.insert(ingot)
        try modelContext.save()
        return ingot.persistentModelID
    }

    /// Update an existing Ingot identified by its persistent model ID.
    func updateIngot(
        id: PersistentIdentifier,
        rawText: String? = nil,
        channel: IngestionChannel? = nil,
        tags: [TagValue]? = nil,
        color: CodableColor? = nil,
        metadata: [String: String]? = nil
    ) throws {
        guard let ingot = modelContext.model(for: id) as? Ingot else { return }

        if let rawText { ingot.rawText = rawText }
        if let channel { ingot.channel = channel }
        if let tags { ingot.tags = tags }
        if let color { ingot.color = color }
        if let metadata { ingot.metadata = metadata }
        ingot.modifiedAt = Date()

        try modelContext.save()
    }

    /// Delete the Ingot with the given persistent model ID (cascades to children, bars, etc.).
    func deleteIngot(id: PersistentIdentifier) throws {
        guard let ingot = modelContext.model(for: id) as? Ingot else { return }
        modelContext.delete(ingot)
        try modelContext.save()
    }

    /// Fetch Ingots matching an optional predicate, sorted by creation date descending.
    func fetchIngots(
        filter: Predicate<Ingot>? = nil,
        sortBy: [SortDescriptor<Ingot>] = [SortDescriptor(\.createdAt, order: .reverse)],
        limit: Int? = nil
    ) throws -> [Ingot] {
        var descriptor = FetchDescriptor<Ingot>(predicate: filter, sortBy: sortBy)
        if let limit {
            descriptor.fetchLimit = limit
        }
        return try modelContext.fetch(descriptor)
    }

    // MARK: - Bar Operations

    /// Create a new Bar within the specified Ingot.
    /// - Returns: The persistent model ID of the newly created Bar.
    @discardableResult
    func createBar(
        in ingotID: PersistentIdentifier,
        startOffset: Int,
        endOffset: Int,
        tags: [TagValue] = [],
        inheritsTags: Bool = true,
        sortOrder: Int = 0
    ) throws -> PersistentIdentifier {
        guard let ingot = modelContext.model(for: ingotID) as? Ingot else {
            throw PersistenceError.ingotNotFound
        }

        let bar = Bar(
            startOffset: startOffset,
            endOffset: endOffset,
            tags: tags,
            inheritsTags: inheritsTags,
            sortOrder: sortOrder
        )
        bar.ingot = ingot
        modelContext.insert(bar)
        try modelContext.save()
        return bar.persistentModelID
    }

    // MARK: - Snapshot Operations

    /// Create a snapshot of the current state of an Ingot.
    /// - Returns: The persistent model ID of the newly created snapshot.
    @discardableResult
    func createSnapshot(
        for ingotID: PersistentIdentifier,
        changeDescription: String? = nil
    ) throws -> PersistentIdentifier {
        guard let ingot = modelContext.model(for: ingotID) as? Ingot else {
            throw PersistenceError.ingotNotFound
        }

        // Serialise current bar state.
        let barSnapshots = ingot.bars.sorted(by: { $0.sortOrder < $1.sortOrder }).map { bar in
            BarSnapshotData(
                startOffset: bar.startOffset,
                endOffset: bar.endOffset,
                sortOrder: bar.sortOrder
            )
        }
        let barsData = (try? JSONEncoder().encode(barSnapshots)) ?? Data()

        let snapshot = IngotSnapshot(
            rawText: ingot.rawText,
            barsData: barsData,
            changeDescription: changeDescription
        )
        snapshot.ingot = ingot
        modelContext.insert(snapshot)
        try modelContext.save()
        return snapshot.persistentModelID
    }

    // MARK: - Annotation Operations

    /// Create an annotation on an Ingot, optionally targeting a specific Bar.
    /// - Returns: The persistent model ID of the newly created annotation.
    @discardableResult
    func createAnnotation(
        on ingotID: PersistentIdentifier,
        bar: Bar? = nil,
        type: AnnotationType = .comment,
        content: String,
        aiGenerated: Bool = false,
        sortOrder: Int = 0
    ) throws -> PersistentIdentifier {
        guard let ingot = modelContext.model(for: ingotID) as? Ingot else {
            throw PersistenceError.ingotNotFound
        }

        let annotation = Annotation(
            annotationType: type,
            content: content,
            aiGenerated: aiGenerated,
            sortOrder: sortOrder
        )
        annotation.ingot = ingot
        annotation.bar = bar
        modelContext.insert(annotation)
        try modelContext.save()
        return annotation.persistentModelID
    }

    // MARK: - IngotString Operations

    /// Create a new IngotString (playlist).
    /// - Returns: The persistent model ID of the newly created IngotString.
    @discardableResult
    func createIngotString(
        name: String,
        entries: [IngotStringEntry] = [],
        descriptionText: String? = nil,
        tags: [TagValue] = []
    ) throws -> PersistentIdentifier {
        let string = IngotString(
            name: name,
            entries: entries,
            descriptionText: descriptionText,
            tags: tags
        )
        modelContext.insert(string)
        try modelContext.save()
        return string.persistentModelID
    }
}

// MARK: - Supporting Types

/// Lightweight struct for serialising Bar state into snapshot `barsData`.
private struct BarSnapshotData: Codable {
    let startOffset: Int
    let endOffset: Int
    let sortOrder: Int
}

// MARK: - PersistenceError

/// Errors that can occur during `SmelterActor` operations.
enum PersistenceError: LocalizedError {
    case ingotNotFound
    case barNotFound
    case snapshotFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .ingotNotFound:
            return "The requested Ingot could not be found in the data store."
        case .barNotFound:
            return "The requested Bar could not be found in the data store."
        case .snapshotFailed(let underlying):
            return "Failed to create snapshot: \(underlying.localizedDescription)"
        }
    }
}
