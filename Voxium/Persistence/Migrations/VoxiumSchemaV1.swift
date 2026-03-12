// VoxiumSchemaV1.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - VoxiumSchemaV1

/// The initial versioned schema for Voxium's SwiftData store.
/// Lists every `@Model` type that participates in this schema version.
enum VoxiumSchemaV1: VersionedSchema {

    static var versionIdentifier: Schema.Version {
        Schema.Version(1, 0, 0)
    }

    static var models: [any PersistentModel.Type] {
        [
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
        ]
    }
}

// MARK: - Migration Plan (placeholder for future versions)

/// The migration plan that SwiftData uses to move between schema versions.
/// Currently contains only V1; add stages here as new versions are introduced.
enum VoxiumMigrationPlan: SchemaMigrationPlan {

    static var schemas: [any VersionedSchema.Type] {
        [VoxiumSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        // No migrations yet – V1 is the initial version.
        []
    }
}
