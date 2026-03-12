// SchemeExecutor.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - SchemeExecutor

/// Evaluates ``RuleCondition``s and applies ``RuleAction``s against the
/// pipeline context. Used by ``SchemeExecuteStage`` to process each rule.
///
/// Supports the full recursive condition tree (`and`, `or`, `not`) and all
/// action types (tags, colours, splits, merges, annotations, granularity).
struct SchemeExecutor: Sendable {

    private let aiRouter: any AIRouting
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "SchemeExecutor")

    init(aiRouter: any AIRouting) {
        self.aiRouter = aiRouter
    }

    // MARK: – Public API

    /// Evaluate a single ``SchemeRule`` and, if the condition matches, apply
    /// its action to the context.
    func apply(rule: SchemeRule, to context: SmelterContext) async throws -> SmelterContext {
        let matched = try await evaluate(condition: rule.condition, context: context)
        guard matched else { return context }

        logger.info("Rule (priority \(rule.priority), type \(rule.ruleType.rawValue)) matched. Applying action.")
        return try await execute(action: rule.action, context: context, ruleType: rule.ruleType)
    }

    // MARK: – Condition Evaluation

    /// Recursively evaluate a ``RuleCondition`` against the context.
    func evaluate(condition: RuleCondition, context: SmelterContext) async throws -> Bool {
        switch condition {

        case .always:
            return true

        case .textContains(let substring):
            return context.rawText.localizedCaseInsensitiveContains(substring)

        case .textMatches(regex: let pattern):
            return evaluateRegex(pattern: pattern, text: context.rawText)

        case .tagEquals(key: let key, value: let value):
            return context.tags.contains { $0.key == key && $0.value == value }

        case .lengthGreaterThan(let count):
            return context.rawText.count > count

        case .lengthLessThan(let count):
            return context.rawText.count < count

        case .and(let conditions):
            for sub in conditions {
                let result = try await evaluate(condition: sub, context: context)
                if !result { return false }
            }
            return true

        case .or(let conditions):
            for sub in conditions {
                let result = try await evaluate(condition: sub, context: context)
                if result { return true }
            }
            return false

        case .not(let sub):
            let result = try await evaluate(condition: sub, context: context)
            return !result
        }
    }

    /// Evaluates a regex pattern against the full text. Returns `false` on
    /// invalid patterns rather than throwing.
    private func evaluateRegex(pattern: String, text: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            logger.warning("Invalid regex pattern: \(pattern)")
            return false
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.firstMatch(in: text, range: range) != nil
    }

    // MARK: – Action Execution

    /// Apply a ``RuleAction`` to the context, returning the modified context.
    func execute(
        action: RuleAction,
        context: SmelterContext,
        ruleType: SchemeRuleType
    ) async throws -> SmelterContext {
        var ctx = context

        switch action {

        case .setTag(let tag):
            ctx = applySetTag(tag, to: ctx, ruleType: ruleType)

        case .setColor(let color):
            ctx = applySetColor(color, to: ctx, ruleType: ruleType)

        case .splitAtPattern(let pattern):
            ctx = applySplitAtPattern(pattern, to: ctx)

        case .mergeWithNext:
            ctx = applyMergeWithNext(ctx)

        case .assignGranularity(let granularity):
            ctx = applyAssignGranularity(granularity, to: ctx)

        case .addAnnotation(let content):
            ctx = applyAddAnnotation(content, to: ctx)
        }

        return ctx
    }

    // MARK: – Action Implementations

    /// Attach a tag to the ingot (or to all bars, depending on rule type).
    private func applySetTag(_ tag: TagValue, to context: SmelterContext, ruleType: SchemeRuleType) -> SmelterContext {
        var ctx = context

        switch ruleType {
        case .tagging:
            // Apply at ingot level.
            if let idx = ctx.tags.firstIndex(where: { $0.key == tag.key }) {
                ctx.tags[idx] = tag
            } else {
                ctx.tags.append(tag)
            }
        default:
            // Apply to all bars.
            for i in ctx.bars.indices {
                if let idx = ctx.bars[i].tags.firstIndex(where: { $0.key == tag.key }) {
                    ctx.bars[i].tags[idx] = tag
                } else {
                    ctx.bars[i].tags.append(tag)
                }
            }
        }

        return ctx
    }

    /// Override the colour of the ingot or all bars.
    private func applySetColor(_ color: CodableColor, to context: SmelterContext, ruleType: SchemeRuleType) -> SmelterContext {
        var ctx = context

        switch ruleType {
        case .coloring:
            ctx.color = color
        default:
            for i in ctx.bars.indices {
                ctx.bars[i].overrideColor = color
            }
        }

        return ctx
    }

    /// Split existing bars at occurrences of the given regex pattern.
    private func applySplitAtPattern(_ pattern: String, to context: SmelterContext) -> SmelterContext {
        var ctx = context
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            ctx.addError(
                stage: "SchemeExecutor",
                description: "Invalid split pattern: \(pattern)"
            )
            return ctx
        }

        var newBars: [BarDraft] = []

        for bar in ctx.bars {
            let startIdx = ctx.rawText.index(
                ctx.rawText.startIndex,
                offsetBy: min(bar.startOffset, ctx.rawText.count)
            )
            let endIdx = ctx.rawText.index(
                ctx.rawText.startIndex,
                offsetBy: min(bar.endOffset, ctx.rawText.count)
            )
            let barText = String(ctx.rawText[startIdx..<endIdx])
            let nsRange = NSRange(barText.startIndex..., in: barText)
            let matches = regex.matches(in: barText, range: nsRange)

            if matches.isEmpty {
                newBars.append(bar)
                continue
            }

            // Split the bar at each match boundary.
            var splitStart = bar.startOffset
            for match in matches {
                guard let range = Range(match.range, in: barText) else { continue }
                let matchStartOffset = bar.startOffset + barText.distance(from: barText.startIndex, to: range.lowerBound)
                let matchEndOffset = bar.startOffset + barText.distance(from: barText.startIndex, to: range.upperBound)

                // Bar before the match.
                if matchStartOffset > splitStart {
                    newBars.append(BarDraft(
                        startOffset: splitStart,
                        endOffset: matchStartOffset,
                        tags: bar.tags,
                        inheritsTags: bar.inheritsTags,
                        sortOrder: newBars.count
                    ))
                }

                splitStart = matchEndOffset
            }

            // Remaining text after the last match.
            if splitStart < bar.endOffset {
                newBars.append(BarDraft(
                    startOffset: splitStart,
                    endOffset: bar.endOffset,
                    tags: bar.tags,
                    inheritsTags: bar.inheritsTags,
                    sortOrder: newBars.count
                ))
            }
        }

        // Re-assign sort orders.
        for i in newBars.indices {
            newBars[i].sortOrder = i
        }

        ctx.bars = newBars
        return ctx
    }

    /// Merge each bar with the one following it, producing half as many bars
    /// (the last bar is kept as-is if there is an odd count).
    private func applyMergeWithNext(_ context: SmelterContext) -> SmelterContext {
        var ctx = context
        guard ctx.bars.count >= 2 else { return ctx }

        var merged: [BarDraft] = []
        var i = 0
        while i < ctx.bars.count {
            if i + 1 < ctx.bars.count {
                let a = ctx.bars[i]
                let b = ctx.bars[i + 1]
                var combinedTags = a.tags
                for tag in b.tags where !combinedTags.contains(where: { $0.key == tag.key }) {
                    combinedTags.append(tag)
                }
                merged.append(BarDraft(
                    startOffset: a.startOffset,
                    endOffset: b.endOffset,
                    tags: combinedTags,
                    inheritsTags: a.inheritsTags && b.inheritsTags,
                    parsedSpans: a.parsedSpans + b.parsedSpans,
                    overrideColor: a.overrideColor ?? b.overrideColor,
                    overrideTexture: a.overrideTexture ?? b.overrideTexture,
                    sortOrder: merged.count
                ))
                i += 2
            } else {
                var last = ctx.bars[i]
                last.sortOrder = merged.count
                merged.append(last)
                i += 1
            }
        }

        ctx.bars = merged
        return ctx
    }

    /// Assign a granularity level to all existing parsed spans.
    private func applyAssignGranularity(_ granularity: TextGranularity, to context: SmelterContext) -> SmelterContext {
        var ctx = context
        for i in ctx.parsedSpans.indices {
            ctx.parsedSpans[i].granularity = granularity
        }
        return ctx
    }

    /// Add an annotation draft to the context.
    private func applyAddAnnotation(_ content: String, to context: SmelterContext) -> SmelterContext {
        var ctx = context
        ctx.annotations.append(AnnotationDraft(
            annotationType: .comment,
            content: content,
            aiGenerated: true,
            sortOrder: ctx.annotations.count
        ))
        return ctx
    }
}
