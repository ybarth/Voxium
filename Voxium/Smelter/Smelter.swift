// Smelter.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - SmelterPipelineError

/// Errors thrown by the pipeline orchestrator itself (not individual stages).
enum SmelterPipelineError: Error, Sendable, LocalizedError {
    case emptyInput
    case fatalStageError(stageName: String, underlying: String)
    case pipelineAborted(completedStages: [String], errors: [SmelterError])

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "Smelter: Cannot process empty input text."
        case .fatalStageError(let stage, let underlying):
            return "Smelter: Fatal error in stage '\(stage)': \(underlying)"
        case .pipelineAborted(let completed, let errors):
            return "Smelter: Pipeline aborted after \(completed.count) stages with \(errors.count) error(s)."
        }
    }
}

// MARK: - Smelter

/// The pipeline orchestrator. Holds an ordered sequence of ``SmelterStage``
/// instances and drives a ``SmelterContext`` through each one sequentially.
///
/// Usage:
/// ```swift
/// let smelter = Smelter(stages: [
///     CaptureStage(),
///     AIParseStage(aiRouter: router),
///     SchemeExecuteStage(aiRouter: router),
///     AttributeResolveStage(aiRouter: router),
///     PersistStage(smelterActor: actor),
/// ])
/// let result = try await smelter.smelt(rawText: text, channel: .clipboard)
/// ```
final class Smelter: Sendable {

    // MARK: – Properties

    private let stages: [any SmelterStage]
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "Pipeline")

    // MARK: – Init

    /// Create a pipeline with the given stages, executed in array order.
    init(stages: [any SmelterStage]) {
        self.stages = stages
    }

    // MARK: – Public API

    /// Build a fresh context from raw text and a channel, then run the pipeline.
    func smelt(rawText: String, channel: IngestionChannel) async throws -> SmelterResult {
        guard !rawText.isEmpty else {
            throw SmelterPipelineError.emptyInput
        }
        let context = SmelterContext(rawText: rawText, channel: channel)
        return try await smelt(context: context)
    }

    /// Run the pipeline with a pre-built context (useful when the caller has
    /// already attached structural hints, metadata, or a scheme).
    func smelt(context: SmelterContext) async throws -> SmelterResult {
        var current = context
        var completedStages: [String] = []

        for stage in stages {
            let name = stage.stageName
            logger.info("Smelter: entering stage '\(name)'")

            do {
                current = try await stage.process(current)
                completedStages.append(name)
                logger.info("Smelter: completed stage '\(name)'")
            } catch {
                // Wrap the thrown error as a SmelterError so we can evaluate fatality.
                let smelterError = classifyError(error, stageName: name)
                current.errors.append(smelterError)

                if smelterError.isFatal {
                    logger.error("Smelter: FATAL error in stage '\(name)': \(smelterError.errorDescription)")
                    // Return a partial result rather than throwing, so callers
                    // still receive whatever was processed so far.
                    return SmelterResult(
                        ingotID: current.createdIngotID,
                        errors: current.errors,
                        completedStages: completedStages,
                        context: current
                    )
                } else {
                    logger.warning("Smelter: non-fatal error in stage '\(name)': \(smelterError.errorDescription)")
                    // Non-fatal: continue to the next stage.
                    completedStages.append(name)
                }
            }

            // Also check if any previously-collected error was retroactively
            // marked fatal (e.g. by the stage itself via context.addError).
            if current.hasFatalError {
                logger.error("Smelter: context contains fatal error after stage '\(name)'. Aborting.")
                return SmelterResult(
                    ingotID: current.createdIngotID,
                    errors: current.errors,
                    completedStages: completedStages,
                    context: current
                )
            }
        }

        logger.info("Smelter: pipeline completed. \(completedStages.count) stages succeeded.")

        return SmelterResult(
            ingotID: current.createdIngotID,
            errors: current.errors,
            completedStages: completedStages,
            context: current
        )
    }

    // MARK: – Helpers

    /// Classify a thrown error into a ``SmelterError``, deciding fatality.
    private func classifyError(_ error: Error, stageName: String) -> SmelterError {
        // If the stage already threw a SmelterPipelineError, treat it as fatal.
        if error is SmelterPipelineError {
            return SmelterError(
                stageName: stageName,
                errorDescription: error.localizedDescription,
                isFatal: true
            )
        }

        // AI provider errors: rate-limit and auth are fatal; parsing failures
        // are non-fatal (the stage should have a fallback).
        if let aiError = error as? AIProviderError {
            switch aiError {
            case .authenticationFailed, .timeout:
                return SmelterError(
                    stageName: stageName,
                    errorDescription: aiError.localizedDescription,
                    isFatal: true
                )
            case .rateLimited, .serverError:
                return SmelterError(
                    stageName: stageName,
                    errorDescription: aiError.localizedDescription,
                    isFatal: false
                )
            case .responseParsingFailed, .unsupportedFunction, .invalidRequest, .networkError:
                return SmelterError(
                    stageName: stageName,
                    errorDescription: aiError.localizedDescription,
                    isFatal: false
                )
            }
        }

        // Default: treat unknown errors as non-fatal so the pipeline continues.
        return SmelterError(
            stageName: stageName,
            errorDescription: error.localizedDescription,
            isFatal: false
        )
    }
}
