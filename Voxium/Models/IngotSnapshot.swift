// IngotSnapshot.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - IngotSnapshot

/// A point-in-time snapshot of an Ingot's content and bar layout,
/// providing undo/history support.
@Model
final class IngotSnapshot {

    // MARK: Identity & Timestamps

    @Attribute(.unique) var id: UUID
    var createdAt: Date

    // MARK: Relationships

    /// The Ingot this snapshot belongs to.
    @Relationship(inverse: \Ingot.snapshots)
    var ingot: Ingot?

    // MARK: Captured State

    /// The raw text at the time of the snapshot.
    var rawText: String

    /// Serialised bar information (offsets, tags, colours) stored as JSON `Data`.
    var barsData: Data

    /// An optional human-readable description of what changed.
    var changeDescription: String?

    // MARK: Init

    init(
        id: UUID = UUID(),
        rawText: String = "",
        barsData: Data = Data(),
        changeDescription: String? = nil
    ) {
        self.id = id
        self.createdAt = Date()
        self.rawText = rawText
        self.barsData = barsData
        self.changeDescription = changeDescription
    }
}
