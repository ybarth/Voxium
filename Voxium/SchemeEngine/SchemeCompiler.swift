// SchemeCompiler.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - SchemeCompilerError

/// Errors specific to the scheme compilation process.
enum SchemeCompilerError: Error, Sendable, LocalizedError {
    case emptyDescription
    case compilationFailed(detail: String)
    case validationFailed(violations: [String])

    var errorDescription: String? {
        switch self {
        case .emptyDescription:
            return "SchemeCompiler: Cannot compile an empty description."
        case .compilationFailed(let detail):
            return "SchemeCompiler: Compilation failed — \(detail)"
        case .validationFailed(let violations):
            return "SchemeCompiler: Validation failed — \(violations.joined(separator: "; "))"
        }
    }
}

// MARK: - SchemeCompiler

/// Translates natural-language scheme descriptions into structured
/// ``SchemeRule`` arrays via the AI provider.
///
/// Usage:
/// ```swift
/// let compiler = SchemeCompiler(aiRouter: router)
/// let rules = try await compiler.compile(description: "Colour code-blocks blue and tag them as 'code'.")
/// ```
struct SchemeCompiler: Sendable {

    private let aiRouter: any AIRouting
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "SchemeCompiler")

    init(aiRouter: any AIRouting) {
        self.aiRouter = aiRouter
    }

    // MARK: – Public API

    /// Compile a natural-language scheme description into validated ``SchemeRule``s.
    func compile(description: String) async throws -> [SchemeRule] {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SchemeCompilerError.emptyDescription
        }

        logger.info("Compiling scheme from description (\(trimmed.count) chars).")

        let request = AIRequest(
            function: .schemeCompilation,
            systemPrompt: schemeCompilationSystemPrompt,
            userPrompt: trimmed,
            temperature: 0.2,
            maxTokens: 4096,
            responseFormat: .json
        )

        let response: CompiledSchemeResponse
        do {
            response = try await aiRouter.completeStructured(
                request: request,
                responseType: CompiledSchemeResponse.self
            )
        } catch {
            throw SchemeCompilerError.compilationFailed(detail: error.localizedDescription)
        }

        // Convert DTOs to SchemeRule instances.
        let rules = try response.rules.enumerated().map { index, dto in
            try convertRule(dto, index: index)
        }

        // Validate the compiled rules.
        let violations = validate(rules: rules)
        if !violations.isEmpty {
            logger.warning("Compiled rules have \(violations.count) validation issue(s).")
            throw SchemeCompilerError.validationFailed(violations: violations)
        }

        logger.info("Compiled \(rules.count) rule(s) successfully.")
        return rules
    }

    // MARK: – System Prompt

    private var schemeCompilationSystemPrompt: String {
        """
        You are a rule compiler for Voxium, a TTS-oriented note application. \
        Convert the user's natural-language description into a JSON object with \
        a "rules" array. Each rule has:

        - "ruleType": one of "parsing", "tagging", "coloring", "splitting", "merging", "annotating"
        - "priority": integer (lower = evaluated first)
        - "condition": a condition object (see below)
        - "action": an action object (see below)

        CONDITION TYPES (use "type" key):
        - {"type": "always"}
        - {"type": "textContains", "value": "<substring>"}
        - {"type": "textMatches", "regex": "<pattern>"}
        - {"type": "tagEquals", "key": "<key>", "value": "<value>"}
        - {"type": "lengthGreaterThan", "value": <int>}
        - {"type": "lengthLessThan", "value": <int>}
        - {"type": "and", "conditions": [<condition>, ...]}
        - {"type": "or", "conditions": [<condition>, ...]}
        - {"type": "not", "condition": <condition>}

        ACTION TYPES (use "type" key):
        - {"type": "setTag", "key": "<key>", "value": "<value>"}
        - {"type": "setColor", "r": <float>, "g": <float>, "b": <float>, "a": <float>}
        - {"type": "splitAtPattern", "pattern": "<regex>"}
        - {"type": "mergeWithNext"}
        - {"type": "assignGranularity", "granularity": "<word|clause|sentence|paragraph|bar|ingot>"}
        - {"type": "addAnnotation", "content": "<text>"}

        Return ONLY valid JSON. Do not include explanations.
        """
    }

    // MARK: – DTO → Model Conversion

    /// Convert a ``RuleDTO`` into a ``SchemeRule``.
    private func convertRule(_ dto: RuleDTO, index: Int) throws -> SchemeRule {
        guard let ruleType = SchemeRuleType(rawValue: dto.ruleType) else {
            throw SchemeCompilerError.compilationFailed(
                detail: "Unknown rule type '\(dto.ruleType)' at index \(index)."
            )
        }
        let condition = try convertCondition(dto.condition)
        let action = try convertAction(dto.action)

        return SchemeRule(
            ruleType: ruleType,
            priority: dto.priority,
            condition: condition,
            action: action
        )
    }

    /// Recursively convert a ``ConditionDTO`` into a ``RuleCondition``.
    private func convertCondition(_ dto: ConditionDTO) throws -> RuleCondition {
        switch dto.type {
        case "always":
            return .always

        case "textContains":
            guard let value = dto.value else {
                throw SchemeCompilerError.compilationFailed(detail: "textContains missing 'value'.")
            }
            return .textContains(value)

        case "textMatches":
            guard let regex = dto.regex else {
                throw SchemeCompilerError.compilationFailed(detail: "textMatches missing 'regex'.")
            }
            return .textMatches(regex: regex)

        case "tagEquals":
            guard let key = dto.key, let value = dto.value else {
                throw SchemeCompilerError.compilationFailed(detail: "tagEquals missing 'key' or 'value'.")
            }
            return .tagEquals(key: key, value: value)

        case "lengthGreaterThan":
            guard let intValue = dto.intValue else {
                throw SchemeCompilerError.compilationFailed(detail: "lengthGreaterThan missing 'value'.")
            }
            return .lengthGreaterThan(intValue)

        case "lengthLessThan":
            guard let intValue = dto.intValue else {
                throw SchemeCompilerError.compilationFailed(detail: "lengthLessThan missing 'value'.")
            }
            return .lengthLessThan(intValue)

        case "and":
            guard let conditions = dto.conditions else {
                throw SchemeCompilerError.compilationFailed(detail: "and missing 'conditions'.")
            }
            let converted = try conditions.map { try convertCondition($0) }
            return .and(converted)

        case "or":
            guard let conditions = dto.conditions else {
                throw SchemeCompilerError.compilationFailed(detail: "or missing 'conditions'.")
            }
            let converted = try conditions.map { try convertCondition($0) }
            return .or(converted)

        case "not":
            guard let sub = dto.condition else {
                throw SchemeCompilerError.compilationFailed(detail: "not missing 'condition'.")
            }
            let converted = try convertCondition(sub)
            return .not(converted)

        default:
            throw SchemeCompilerError.compilationFailed(detail: "Unknown condition type '\(dto.type)'.")
        }
    }

    /// Convert an ``ActionDTO`` into a ``RuleAction``.
    private func convertAction(_ dto: ActionDTO) throws -> RuleAction {
        switch dto.type {
        case "setTag":
            guard let key = dto.key, let value = dto.value else {
                throw SchemeCompilerError.compilationFailed(detail: "setTag missing 'key' or 'value'.")
            }
            return .setTag(TagValue(key: key, value: value))

        case "setColor":
            guard let r = dto.r, let g = dto.g, let b = dto.b else {
                throw SchemeCompilerError.compilationFailed(detail: "setColor missing colour components.")
            }
            return .setColor(CodableColor(r: r, g: g, b: b, a: dto.a ?? 1.0))

        case "splitAtPattern":
            guard let pattern = dto.pattern else {
                throw SchemeCompilerError.compilationFailed(detail: "splitAtPattern missing 'pattern'.")
            }
            return .splitAtPattern(pattern)

        case "mergeWithNext":
            return .mergeWithNext

        case "assignGranularity":
            guard let granStr = dto.granularity,
                  let gran = TextGranularity(rawValue: granStr) else {
                throw SchemeCompilerError.compilationFailed(detail: "assignGranularity missing or invalid 'granularity'.")
            }
            return .assignGranularity(gran)

        case "addAnnotation":
            guard let content = dto.content else {
                throw SchemeCompilerError.compilationFailed(detail: "addAnnotation missing 'content'.")
            }
            return .addAnnotation(content)

        default:
            throw SchemeCompilerError.compilationFailed(detail: "Unknown action type '\(dto.type)'.")
        }
    }

    // MARK: – Validation

    /// Validates compiled rules for structural soundness.
    private func validate(rules: [SchemeRule]) -> [String] {
        var violations: [String] = []

        // Check for duplicate priorities.
        let priorities = rules.map(\.priority)
        let uniquePriorities = Set(priorities)
        if uniquePriorities.count < priorities.count {
            violations.append("Duplicate priorities detected. Rules should have unique priority values.")
        }

        // Check for excessively deep condition trees (potential circular references).
        for (index, rule) in rules.enumerated() {
            let depth = conditionDepth(rule.condition)
            if depth > 10 {
                violations.append("Rule at index \(index) has a condition tree depth of \(depth), which exceeds the maximum of 10.")
            }
        }

        // Check that regex patterns are valid.
        for (index, rule) in rules.enumerated() {
            let regexIssues = validateConditionRegexes(rule.condition, ruleIndex: index)
            violations.append(contentsOf: regexIssues)

            if case .splitAtPattern(let pattern) = rule.action {
                if (try? NSRegularExpression(pattern: pattern)) == nil {
                    violations.append("Rule at index \(index) has an invalid split pattern: '\(pattern)'.")
                }
            }
        }

        return violations
    }

    /// Recursively compute the depth of a condition tree.
    private func conditionDepth(_ condition: RuleCondition) -> Int {
        switch condition {
        case .always, .textContains, .textMatches, .tagEquals,
             .lengthGreaterThan, .lengthLessThan:
            return 1
        case .and(let conditions), .or(let conditions):
            let maxChild = conditions.map { conditionDepth($0) }.max() ?? 0
            return 1 + maxChild
        case .not(let sub):
            return 1 + conditionDepth(sub)
        }
    }

    /// Recursively validate regex patterns within a condition tree.
    private func validateConditionRegexes(_ condition: RuleCondition, ruleIndex: Int) -> [String] {
        var issues: [String] = []
        switch condition {
        case .textMatches(regex: let pattern):
            if (try? NSRegularExpression(pattern: pattern)) == nil {
                issues.append("Rule at index \(ruleIndex) has an invalid regex pattern: '\(pattern)'.")
            }
        case .and(let conditions), .or(let conditions):
            for sub in conditions {
                issues.append(contentsOf: validateConditionRegexes(sub, ruleIndex: ruleIndex))
            }
        case .not(let sub):
            issues.append(contentsOf: validateConditionRegexes(sub, ruleIndex: ruleIndex))
        default:
            break
        }
        return issues
    }
}

// MARK: - AI Response DTOs

/// Top-level response from the AI compiler.
private struct CompiledSchemeResponse: Codable, Sendable {
    var rules: [RuleDTO]
}

private struct RuleDTO: Codable, Sendable {
    var ruleType: String
    var priority: Int
    var condition: ConditionDTO
    var action: ActionDTO
}

/// Recursive condition DTO supporting all RuleCondition cases.
///
/// The AI returns the `"value"` JSON key as either a string (for `textContains`,
/// `tagEquals`) or an integer (for `lengthGreaterThan`, `lengthLessThan`). A
/// custom `Codable` implementation handles both shapes.
private final class ConditionDTO: Codable, @unchecked Sendable {
    var type: String
    var value: String?
    var regex: String?
    var key: String?
    var intValue: Int?
    var conditions: [ConditionDTO]?
    var condition: ConditionDTO?

    enum CodingKeys: String, CodingKey {
        case type, value, regex, key, conditions, condition
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        regex = try container.decodeIfPresent(String.self, forKey: .regex)
        key = try container.decodeIfPresent(String.self, forKey: .key)
        conditions = try container.decodeIfPresent([ConditionDTO].self, forKey: .conditions)
        condition = try container.decodeIfPresent(ConditionDTO.self, forKey: .condition)

        // The "value" key can be either a String or an Int depending on the
        // condition type, so we attempt both.
        if let stringVal = try? container.decodeIfPresent(String.self, forKey: .value) {
            value = stringVal
            intValue = Int(stringVal)
        } else if let intVal = try? container.decodeIfPresent(Int.self, forKey: .value) {
            intValue = intVal
            value = String(intVal)
        } else {
            value = nil
            intValue = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(regex, forKey: .regex)
        try container.encodeIfPresent(key, forKey: .key)
        try container.encodeIfPresent(conditions, forKey: .conditions)
        try container.encodeIfPresent(condition, forKey: .condition)
        // Write the value as a string if present; callers that need an int
        // will parse it from the string representation.
        if let v = value {
            try container.encode(v, forKey: .value)
        } else if let iv = intValue {
            try container.encode(iv, forKey: .value)
        }
    }
}

/// Action DTO supporting all RuleAction cases.
private struct ActionDTO: Codable, Sendable {
    var type: String
    var key: String?
    var value: String?
    var r: Float?
    var g: Float?
    var b: Float?
    var a: Float?
    var pattern: String?
    var granularity: String?
    var content: String?
}
