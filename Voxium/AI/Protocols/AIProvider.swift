// AIProvider.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - AIProviderID

/// Identifies which third-party LLM / generation service is being targeted.
enum AIProviderID: String, Codable, Hashable, CaseIterable, Sendable {
    case openAI
    case anthropic
    case gemini
    case replicate
    case elevenLabs
    case perplexity
}

// MARK: - AIFunction

/// Discrete capabilities that the AI subsystem exposes. Each function may be
/// routed to a different provider depending on the current `AIRoutingConfig`.
enum AIFunction: String, Codable, Hashable, CaseIterable, Sendable {
    case textParsing
    case schemeCompilation
    case schemeApplication
    case attributeAssignment
    case contentClassification
    case textureGeneration
    case summarization
    case editingSuggestions
    case transcriptionCorrection
    case dictationFormatting
    case councilDeliberation
}

// MARK: - AIResponseFormat

/// Requested response serialisation from the provider.
enum AIResponseFormat: String, Codable, Hashable, Sendable {
    case json
    case text
}

// MARK: - AIMessage

/// A single conversational turn in a multi-turn exchange.
struct AIMessage: Codable, Hashable, Sendable {

    /// The role of the message author.
    enum Role: String, Codable, Hashable, Sendable {
        case system
        case user
        case assistant
    }

    var role: Role
    var content: String

    init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

// MARK: - AIRequest

/// Everything needed to dispatch a single AI completion.
struct AIRequest: Sendable {

    /// The logical function this request serves.
    var function: AIFunction

    /// Optional top-level system prompt.
    var systemPrompt: String?

    /// The primary user-facing prompt text.
    var userPrompt: String

    /// Full conversational history (used instead of systemPrompt/userPrompt
    /// when multi-turn context is needed).
    var messages: [AIMessage]

    /// Sampling temperature (0.0 – 2.0). `nil` lets the provider use its default.
    var temperature: Double?

    /// Maximum tokens to generate. `nil` lets the provider use its default.
    var maxTokens: Int?

    /// Desired response serialisation.
    var responseFormat: AIResponseFormat

    init(
        function: AIFunction,
        systemPrompt: String? = nil,
        userPrompt: String,
        messages: [AIMessage] = [],
        temperature: Double? = nil,
        maxTokens: Int? = nil,
        responseFormat: AIResponseFormat = .text
    ) {
        self.function = function
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
        self.messages = messages
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.responseFormat = responseFormat
    }

    /// Convenience: builds the full `[AIMessage]` array from the request,
    /// prepending the system prompt and appending the user prompt to the
    /// existing messages array.
    func buildMessages() -> [AIMessage] {
        var result: [AIMessage] = []
        if let sys = systemPrompt, !sys.isEmpty {
            result.append(AIMessage(role: .system, content: sys))
        }
        result.append(contentsOf: messages)
        result.append(AIMessage(role: .user, content: userPrompt))
        return result
    }
}

// MARK: - AIUsage

/// Token usage statistics returned (optionally) by a provider.
struct AIUsage: Codable, Hashable, Sendable {
    var promptTokens: Int
    var completionTokens: Int

    var totalTokens: Int { promptTokens + completionTokens }

    init(promptTokens: Int = 0, completionTokens: Int = 0) {
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
    }
}

// MARK: - AIResponseChunk

/// A single piece of a (potentially streamed) response.
struct AIResponseChunk: Sendable {

    /// The text content of this chunk.
    var text: String

    /// Non-nil when the provider signals the response is complete.
    var finishReason: String?

    /// Token usage, typically populated only on the final chunk.
    var usage: AIUsage?

    init(text: String, finishReason: String? = nil, usage: AIUsage? = nil) {
        self.text = text
        self.finishReason = finishReason
        self.usage = usage
    }
}

// MARK: - AIProviderError

/// Errors that any `AIProvider` conformance may throw.
enum AIProviderError: Error, Sendable, LocalizedError {
    case authenticationFailed(provider: AIProviderID, message: String)
    case rateLimited(provider: AIProviderID, retryAfter: TimeInterval?)
    case networkError(underlying: String)
    case responseParsingFailed(detail: String)
    case unsupportedFunction(function: AIFunction, provider: AIProviderID)
    case invalidRequest(detail: String)
    case serverError(statusCode: Int, body: String)
    case timeout(provider: AIProviderID)

    var errorDescription: String? {
        switch self {
        case .authenticationFailed(let provider, let message):
            "[\(provider.rawValue)] Authentication failed: \(message)"
        case .rateLimited(let provider, let retryAfter):
            "[\(provider.rawValue)] Rate limited" +
                (retryAfter.map { ". Retry after \($0)s" } ?? "")
        case .networkError(let underlying):
            "Network error: \(underlying)"
        case .responseParsingFailed(let detail):
            "Response parsing failed: \(detail)"
        case .unsupportedFunction(let function, let provider):
            "[\(provider.rawValue)] does not support \(function.rawValue)"
        case .invalidRequest(let detail):
            "Invalid request: \(detail)"
        case .serverError(let statusCode, let body):
            "Server error \(statusCode): \(body)"
        case .timeout(let provider):
            "[\(provider.rawValue)] Request timed out"
        }
    }
}

// MARK: - AIProvider Protocol

/// Abstraction over any LLM / generative-AI service.
///
/// Conforming types must be `Sendable` so they can be held by the `AIRouter`
/// and invoked from any concurrency domain.
protocol AIProvider: Sendable {

    /// Unique identifier for this provider.
    var providerID: AIProviderID { get }

    /// Returns `true` when the provider can meaningfully handle `function`.
    func supports(_ function: AIFunction) -> Bool

    /// Executes a completion request, returning a stream of response chunks.
    /// When `streaming` is `false` the stream will emit a single chunk.
    func complete(
        request: AIRequest,
        streaming: Bool
    ) -> AsyncThrowingStream<AIResponseChunk, Error>

    /// Executes a completion request and decodes the entire response into `T`.
    /// Implementations should set `responseFormat = .json` if the provider
    /// supports structured output.
    func completeStructured<T: Decodable & Sendable>(
        request: AIRequest,
        responseType: T.Type
    ) async throws -> T
}
