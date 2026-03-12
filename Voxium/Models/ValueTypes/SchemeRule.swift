// SchemeRule.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - SchemeRule

/// A single rule within an `IngotScheme`. Evaluated in priority order.
struct SchemeRule: Codable, Hashable, Sendable {

    /// What aspect of the Ingot this rule targets.
    var ruleType: SchemeRuleType

    /// Evaluation priority (lower numbers evaluate first).
    var priority: Int

    /// The condition under which this rule fires.
    var condition: RuleCondition

    /// The action to perform when the condition is met.
    var action: RuleAction
}

// MARK: - SchemeRuleType

/// The domain of processing a scheme rule applies to.
enum SchemeRuleType: String, Codable, CaseIterable, Sendable {
    case parsing
    case tagging
    case coloring
    case splitting
    case merging
    case annotating
}

// MARK: - RuleCondition

/// A composable, recursive condition tree for matching Ingot/Bar content.
indirect enum RuleCondition: Codable, Hashable, Sendable {

    /// Always matches.
    case always

    /// The text contains the given substring.
    case textContains(String)

    /// The text matches the given regular expression pattern.
    case textMatches(regex: String)

    /// A tag with the specified key has the specified value.
    case tagEquals(key: String, value: String)

    /// The text length is greater than the given count.
    case lengthGreaterThan(Int)

    /// The text length is less than the given count.
    case lengthLessThan(Int)

    /// All sub-conditions must be true.
    case and([RuleCondition])

    /// At least one sub-condition must be true.
    case or([RuleCondition])

    /// The sub-condition must be false.
    case not(RuleCondition)
}

// MARK: - RuleAction

/// The action to perform when a `RuleCondition` is satisfied.
enum RuleAction: Codable, Hashable, Sendable {

    /// Attach a tag to the Ingot or Bar.
    case setTag(TagValue)

    /// Override the colour of the Ingot or Bar.
    case setColor(CodableColor)

    /// Split the text at occurrences of the given regex pattern.
    case splitAtPattern(String)

    /// Merge the current Bar with the next Bar.
    case mergeWithNext

    /// Assign a text granularity to parsed spans.
    case assignGranularity(TextGranularity)

    /// Add an annotation with the given content string.
    case addAnnotation(String)
}
