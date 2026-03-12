// SmelterContext.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - SmelterError

/// A non-fatal (or fatal) error recorded during a pipeline stage.
struct SmelterError: Sendable, Hashable, CustomStringConvertible {

    /// The name of the stage that produced this error.
    var stageName: String

    /// A human-readable description of what went wrong.
    var errorDescription: String

    /// When `true` the pipeline should stop immediately.
    var isFatal: Bool

    var description: String {
        let severity = isFatal ? "FATAL" : "WARNING"
        return "[\(severity)] \(stageName): \(errorDescription)"
    }
}

// MARK: - BarDraft

/// A lightweight, non-persisted draft of a Bar produced during parsing.
/// The `PersistStage` converts these into SwiftData `Bar` instances.
struct BarDraft: Sendable {

    var startOffset: Int
    var endOffset: Int
    var tags: [TagValue]
    var inheritsTags: Bool
    var parsedSpans: [ParsedSpan]
    var overrideColor: CodableColor?
    var overrideTexture: TextureSource?
    var sortOrder: Int

    init(
        startOffset: Int,
        endOffset: Int,
        tags: [TagValue] = [],
        inheritsTags: Bool = true,
        parsedSpans: [ParsedSpan] = [],
        overrideColor: CodableColor? = nil,
        overrideTexture: TextureSource? = nil,
        sortOrder: Int = 0
    ) {
        self.startOffset = startOffset
        self.endOffset = endOffset
        self.tags = tags
        self.inheritsTags = inheritsTags
        self.parsedSpans = parsedSpans
        self.overrideColor = overrideColor
        self.overrideTexture = overrideTexture
        self.sortOrder = sortOrder
    }
}

// MARK: - AnnotationDraft

/// A lightweight, non-persisted draft of an Annotation produced during scheme
/// execution. The `PersistStage` converts these into SwiftData `Annotation`
/// instances.
struct AnnotationDraft: Sendable {

    var annotationType: AnnotationType
    var content: String
    var barIndex: Int?          // nil = ingot-level annotation
    var aiGenerated: Bool
    var sortOrder: Int

    init(
        annotationType: AnnotationType = .comment,
        content: String,
        barIndex: Int? = nil,
        aiGenerated: Bool = false,
        sortOrder: Int = 0
    ) {
        self.annotationType = annotationType
        self.content = content
        self.barIndex = barIndex
        self.aiGenerated = aiGenerated
        self.sortOrder = sortOrder
    }
}

// MARK: - SmelterContext
// StructuralHint is defined in Documents/Import/DocumentImporter.swift

/// The mutable state object that flows through every stage of the Smelter
/// pipeline. Each stage reads from and writes to this context.
struct SmelterContext: @unchecked Sendable {

    // MARK: – Input

    /// The raw text being processed. Stages may clean / transform this.
    var rawText: String

    /// How the text was ingested.
    var channel: IngestionChannel

    /// Structural hints from document import (headings, lists, etc.).
    var structuralHints: [StructuralHint]

    /// An optional reference to a linked audio recording (by file URL).
    var audioRecordingFileURL: String?

    // MARK: – Parsing Output

    /// Parsed spans produced by the AI / NLP parsing stage.
    var parsedSpans: [ParsedSpan]

    /// Draft bars produced during parsing and refined by later stages.
    var bars: [BarDraft]

    // MARK: – Scheme & Attributes

    /// The scheme to evaluate, if any.
    var scheme: IngotScheme?

    /// Tags to attach at the Ingot level.
    var tags: [TagValue]

    /// Ingot-level colour.
    var color: CodableColor?

    /// Ingot-level texture.
    var texture: TextureSource?

    // MARK: – Annotations

    /// Draft annotations produced during scheme execution.
    var annotations: [AnnotationDraft]

    // MARK: – Metadata & Errors

    /// Arbitrary key-value metadata carried through the pipeline.
    var metadata: [String: String]

    /// Non-fatal (and fatal) errors collected as the pipeline runs.
    var errors: [SmelterError]

    // MARK: – Result

    /// Set by the PersistStage once the Ingot is saved.
    var createdIngotID: UUID?

    // MARK: – Initialisers

    /// Basic initialiser for clipboard / quick-capture ingestion.
    init(rawText: String, channel: IngestionChannel) {
        self.rawText = rawText
        self.channel = channel
        self.structuralHints = []
        self.audioRecordingFileURL = nil
        self.parsedSpans = []
        self.bars = []
        self.scheme = nil
        self.tags = []
        self.color = nil
        self.texture = nil
        self.annotations = []
        self.metadata = [:]
        self.errors = []
        self.createdIngotID = nil
    }

    /// Extended initialiser for document import with structural hints.
    init(
        rawText: String,
        channel: IngestionChannel,
        structuralHints: [StructuralHint],
        metadata: [String: String]
    ) {
        self.rawText = rawText
        self.channel = channel
        self.structuralHints = structuralHints
        self.audioRecordingFileURL = nil
        self.parsedSpans = []
        self.bars = []
        self.scheme = nil
        self.tags = []
        self.color = nil
        self.texture = nil
        self.annotations = []
        self.metadata = metadata
        self.errors = []
        self.createdIngotID = nil
    }

    // MARK: – Error Helpers

    /// Appends a non-fatal error to the context.
    mutating func addError(stage: String, description: String, isFatal: Bool = false) {
        errors.append(SmelterError(
            stageName: stage,
            errorDescription: description,
            isFatal: isFatal
        ))
    }

    /// Returns `true` if any collected error is marked as fatal.
    var hasFatalError: Bool {
        errors.contains { $0.isFatal }
    }
}
