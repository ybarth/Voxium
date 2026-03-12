// SmelterStage.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - SmelterStage

/// A single processing stage within the Smelter pipeline.
///
/// Each stage receives a mutable `SmelterContext`, transforms it, and returns
/// the updated context. Stages must be `Sendable` so the pipeline can be
/// driven from any concurrency domain.
protocol SmelterStage: Sendable {

    /// Human-readable name used for logging and error attribution.
    var stageName: String { get }

    /// Process the context and return an updated version.
    ///
    /// - Parameter context: The mutable pipeline context.
    /// - Returns: The context after this stage's transformations.
    /// - Throws: ``SmelterError`` (or any `Error`). Non-fatal errors should be
    ///   appended to `context.errors` rather than thrown; throwing signals a
    ///   potentially fatal issue that the orchestrator will evaluate.
    func process(_ context: SmelterContext) async throws -> SmelterContext
}

// MARK: - SmelterResult

/// The output produced by a complete (or partially-complete) pipeline run.
struct SmelterResult: Sendable {

    /// The persistent identifier of the Ingot created by the `PersistStage`,
    /// or `nil` if the pipeline did not reach that stage.
    var ingotID: UUID?

    /// All errors collected during the pipeline run (both fatal and non-fatal).
    var errors: [SmelterError]

    /// The names of stages that completed successfully.
    var completedStages: [String]

    /// The final pipeline context, available for inspection even after partial runs.
    var context: SmelterContext
}

// MARK: - AIRouting

/// Thin abstraction consumed by pipeline stages that need AI completions.
///
/// The concrete implementation lives outside the Smelter module (e.g. an
/// `AIRouter` actor). Accepting the protocol keeps the pipeline testable.
protocol AIRouting: Sendable {

    /// Execute a structured AI request and decode the result.
    func completeStructured<T: Decodable & Sendable>(
        request: AIRequest,
        responseType: T.Type
    ) async throws -> T

    /// Execute an AI request returning a plain-text response.
    func completeText(request: AIRequest) async throws -> String
}
