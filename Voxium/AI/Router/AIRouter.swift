// AIRouter.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - AIRouter

/// Central dispatch layer that routes `AIRequest`s to the correct provider
/// based on the active `AIRoutingConfig`.
///
/// When the requested function is enrolled in LLM Council mode, the router
/// delegates to `LLMCouncil` for multi-provider deliberation.
actor AIRouter {

    // MARK: – Properties

    /// All registered providers keyed by their ID.
    private var providers: [AIProviderID: any AIProvider] = [:]

    /// Current routing configuration.
    private(set) var config: AIRoutingConfig

    /// The LLM Council instance, lazily created when council mode is first used.
    private var council: LLMCouncil?

    // MARK: – Initialiser

    init(config: AIRoutingConfig = .default) {
        self.config = config
    }

    // MARK: – Provider Registration

    /// Registers a provider. Replaces any previously registered provider
    /// with the same `providerID`.
    func register(_ provider: any AIProvider) {
        providers[provider.providerID] = provider
    }

    /// Removes a provider registration.
    @discardableResult
    func unregister(_ providerID: AIProviderID) -> (any AIProvider)? {
        providers.removeValue(forKey: providerID)
    }

    /// Returns the registered provider for the given ID, if any.
    func provider(for id: AIProviderID) -> (any AIProvider)? {
        providers[id]
    }

    // MARK: – Configuration

    /// Replaces the active routing config.
    func updateConfig(_ newConfig: AIRoutingConfig) {
        self.config = newConfig
        self.council = nil // Force rebuild on next council call.
    }

    // MARK: – Routing

    /// Selects the best provider for the given request by consulting the
    /// routing config and verifying that the chosen provider actually
    /// supports the function.
    func route(request: AIRequest) throws -> any AIProvider {
        let preferredID = config.providerID(for: request.function)

        if let provider = providers[preferredID], provider.supports(request.function) {
            return provider
        }

        // Fallback: try the default provider.
        if let defaultProvider = providers[config.defaultProvider],
           defaultProvider.supports(request.function) {
            return defaultProvider
        }

        // Last resort: find any provider that supports the function.
        if let fallback = providers.values.first(where: { $0.supports(request.function) }) {
            return fallback
        }

        throw AIProviderError.unsupportedFunction(
            function: request.function,
            provider: preferredID
        )
    }

    // MARK: – Convenience: Complete

    /// Routes and completes a request, returning a stream of response chunks.
    func complete(
        function: AIFunction,
        prompt: String,
        systemPrompt: String? = nil,
        streaming: Bool = true,
        temperature: Double? = nil,
        maxTokens: Int? = nil
    ) -> AsyncThrowingStream<AIResponseChunk, Error> {
        let request = AIRequest(
            function: function,
            systemPrompt: systemPrompt,
            userPrompt: prompt,
            temperature: temperature,
            maxTokens: maxTokens
        )

        // Check for council mode.
        if config.councilEnabledFunctions.contains(function) {
            return councilComplete(request: request)
        }

        return AsyncThrowingStream { continuation in
            Task { [self] in
                do {
                    let provider = try await self.route(request: request)
                    let stream = provider.complete(request: request, streaming: streaming)
                    for try await chunk in stream {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Routes and completes a structured (JSON-decoded) request.
    func completeStructured<T: Decodable & Sendable>(
        function: AIFunction,
        prompt: String,
        systemPrompt: String? = nil,
        responseType: T.Type,
        temperature: Double? = nil,
        maxTokens: Int? = nil
    ) async throws -> T {
        let request = AIRequest(
            function: function,
            systemPrompt: systemPrompt,
            userPrompt: prompt,
            temperature: temperature,
            maxTokens: maxTokens,
            responseFormat: .json
        )

        let provider = try route(request: request)
        return try await provider.completeStructured(request: request, responseType: T.self)
    }

    // MARK: – Council Mode

    /// Dispatches a request through the LLM Council for multi-provider
    /// deliberation.
    private func councilComplete(request: AIRequest) -> AsyncThrowingStream<AIResponseChunk, Error> {
        AsyncThrowingStream { continuation in
            Task { [self] in
                do {
                    let council = try await self.getOrCreateCouncil()
                    let stream = await council.deliberate(request: request)
                    for try await chunk in stream {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func getOrCreateCouncil() throws -> LLMCouncil {
        if let existing = council {
            return existing
        }

        let memberProviders: [any AIProvider] = config.councilMembers.compactMap { id in
            providers[id]
        }

        guard let chairProvider = providers[config.councilChair] else {
            throw AIProviderError.invalidRequest(
                detail: "Council chair provider '\(config.councilChair.rawValue)' is not registered."
            )
        }

        guard !memberProviders.isEmpty else {
            throw AIProviderError.invalidRequest(detail: "No council member providers are registered.")
        }

        let newCouncil = LLMCouncil(
            members: memberProviders,
            chair: chairProvider,
            strategy: config.consensusStrategy,
            memberTimeout: config.councilMemberTimeout
        )
        self.council = newCouncil
        return newCouncil
    }
}
