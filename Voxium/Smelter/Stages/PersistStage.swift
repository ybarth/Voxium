// PersistStage.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData
import os.log

// MARK: - PersistStage

/// Stage 5: Persists the fully-processed context into SwiftData.
///
/// Uses ``SmelterActor`` (from Persistence/) to perform all writes off the
/// main thread. Sets `context.createdIngotID` on success.
struct PersistStage: SmelterStage {

    let stageName = "PersistStage"

    private let modelContainer: ModelContainer
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "PersistStage")

    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    func process(_ context: SmelterContext) async throws -> SmelterContext {
        var ctx = context

        do {
            let actor = PersistenceActor(modelContainer: modelContainer)
            let ingotID = try await actor.persistFromPipeline(context: ctx)
            ctx.createdIngotID = ingotID
            logger.info("Persisted Ingot \(ingotID.uuidString) with \(ctx.bars.count) bar(s), \(ctx.annotations.count) annotation(s).")
        } catch {
            logger.error("Persistence failed: \(error.localizedDescription)")
            ctx.addError(
                stage: stageName,
                description: "Failed to persist Ingot: \(error.localizedDescription)",
                isFatal: true
            )
        }

        return ctx
    }
}

// MARK: - PersistenceActor

/// A dedicated @ModelActor for the PersistStage that converts pipeline context
/// into SwiftData entities.
@ModelActor
actor PersistenceActor {

    /// Persist a fully-processed ``SmelterContext`` into SwiftData.
    func persistFromPipeline(context: SmelterContext) throws -> UUID {

        // 1. Create the Ingot.
        let ingotID = UUID()
        let ingot = Ingot(
            id: ingotID,
            rawText: context.rawText,
            channel: context.channel,
            parsedSpans: context.parsedSpans,
            colorData: context.color?.toData(),
            texture: context.texture,
            tags: context.tags,
            sortOrder: 0,
            metadata: context.metadata
        )
        modelContext.insert(ingot)

        // 2. Create Bar instances from drafts.
        var persistedBars: [Bar] = []
        for draft in context.bars {
            let bar = Bar(
                startOffset: draft.startOffset,
                endOffset: draft.endOffset,
                overrideColorData: draft.overrideColor?.toData(),
                overrideTexture: draft.overrideTexture,
                tags: draft.tags,
                inheritsTags: draft.inheritsTags,
                parsedSpans: draft.parsedSpans,
                sortOrder: draft.sortOrder
            )
            bar.ingot = ingot
            modelContext.insert(bar)
            persistedBars.append(bar)
        }

        // 3. Create the initial IngotSnapshot.
        let snapshotBarsData = encodeBarSnapshots(context.bars)
        let snapshot = IngotSnapshot(
            rawText: context.rawText,
            barsData: snapshotBarsData,
            changeDescription: "Initial smelter pipeline output"
        )
        snapshot.ingot = ingot
        modelContext.insert(snapshot)

        // 4. Create Annotation instances.
        for draft in context.annotations {
            let annotation = Annotation(
                annotationType: draft.annotationType,
                content: draft.content,
                resolved: false,
                aiGenerated: draft.aiGenerated,
                sortOrder: draft.sortOrder
            )
            annotation.ingot = ingot

            if let barIndex = draft.barIndex,
               barIndex >= 0,
               barIndex < persistedBars.count {
                annotation.bar = persistedBars[barIndex]
            }

            modelContext.insert(annotation)
        }

        // 5. Save.
        try modelContext.save()

        return ingotID
    }

    // MARK: – Helpers

    private func encodeBarSnapshots(_ bars: [BarDraft]) -> Data {
        let entries = bars.map { bar in
            BarSnapshotEntry(
                startOffset: bar.startOffset,
                endOffset: bar.endOffset,
                sortOrder: bar.sortOrder,
                tags: bar.tags
            )
        }
        return (try? JSONEncoder().encode(entries)) ?? Data()
    }
}

/// Internal DTO for serialising bar state into a snapshot.
private struct BarSnapshotEntry: Codable {
    var startOffset: Int
    var endOffset: Int
    var sortOrder: Int
    var tags: [TagValue]
}
