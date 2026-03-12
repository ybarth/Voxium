// SchemeExecuteStage.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - SchemeExecuteStage

/// Stage 3: Evaluates the ``IngotScheme``'s compiled rules against the
/// current pipeline context.
///
/// For each rule whose ``RuleCondition`` evaluates to `true`, the
/// corresponding ``RuleAction`` is applied — modifying tags, colours,
/// splits, merges, and annotations on the context's bar drafts.
///
/// If no scheme is present on the context, this stage passes through
/// unchanged.
struct SchemeExecuteStage: SmelterStage {

    let stageName = "SchemeExecuteStage"

    private let aiRouter: any AIRouting
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "SchemeExecuteStage")

    init(aiRouter: any AIRouting) {
        self.aiRouter = aiRouter
    }

    func process(_ context: SmelterContext) async throws -> SmelterContext {
        guard let scheme = context.scheme else {
            logger.info("No scheme attached — passing through unchanged.")
            return context
        }

        var ctx = context
        let rules = scheme.compiledRules.sorted { $0.priority < $1.priority }

        logger.info("Executing \(rules.count) scheme rule(s) from '\(scheme.name)'.")

        let executor = SchemeExecutor(aiRouter: aiRouter)

        for rule in rules {
            do {
                ctx = try await executor.apply(rule: rule, to: ctx)
            } catch {
                ctx.addError(
                    stage: stageName,
                    description: "Rule (priority \(rule.priority), type \(rule.ruleType.rawValue)) failed: \(error.localizedDescription)"
                )
                // Non-fatal: continue with remaining rules.
            }
        }

        return ctx
    }
}
