// LLMCouncil.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - MemberResponse

/// A single council member's completed response.
struct MemberResponse: Sendable {
    let providerID: AIProviderID
    let text: String
    let usage: AIUsage?
}

// MARK: - LLMCouncil

/// Implements a two-round deliberation protocol across multiple AI providers.
///
/// **Round 1 (Fan-out):** The original request is dispatched to every council
/// member in parallel via a `TaskGroup`. Each member has a configurable
/// timeout; members that fail or time out are silently excluded.
///
/// **Round 2 (Chair synthesis):** The chair provider receives the original
/// request plus all member responses and produces the final answer according
/// to the active `ConsensusStrategy`.
final class LLMCouncil: Sendable {

    // MARK: – Properties

    private let members: [any AIProvider]
    private let chair: any AIProvider
    private let strategy: ConsensusStrategy
    private let memberTimeout: TimeInterval

    // MARK: – Initialiser

    init(
        members: [any AIProvider],
        chair: any AIProvider,
        strategy: ConsensusStrategy = .chairSynthesizes,
        memberTimeout: TimeInterval = 30
    ) {
        self.members = members
        self.chair = chair
        self.strategy = strategy
        self.memberTimeout = memberTimeout
    }

    // MARK: – Deliberation

    /// Runs the two-round council protocol and returns a stream of response
    /// chunks from the final answer.
    func deliberate(request: AIRequest) -> AsyncThrowingStream<AIResponseChunk, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    // ── Round 1: Fan-out ─────────────────────────────────
                    let memberResponses = await self.fanOut(request: request)

                    guard !memberResponses.isEmpty else {
                        throw AIProviderError.invalidRequest(
                            detail: "All council members failed or timed out."
                        )
                    }

                    // ── Round 2: Chair resolution ────────────────────────
                    let chairRequest = self.buildChairRequest(
                        original: request,
                        memberResponses: memberResponses
                    )

                    let chairStream = self.chair.complete(
                        request: chairRequest,
                        streaming: true
                    )
                    for try await chunk in chairStream {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    // MARK: – Round 1: Fan-out

    /// Dispatches the request to all members concurrently and collects their
    /// full text responses. Members that exceed `memberTimeout` or throw are
    /// excluded from the results.
    private func fanOut(request: AIRequest) async -> [MemberResponse] {
        await withTaskGroup(of: MemberResponse?.self) { group in
            for member in members {
                group.addTask {
                    await self.collectMemberResponse(member: member, request: request)
                }
            }

            var results: [MemberResponse] = []
            for await result in group {
                if let response = result {
                    results.append(response)
                }
            }
            return results
        }
    }

    /// Collects the full response from a single member, respecting the
    /// configured timeout.
    private func collectMemberResponse(
        member: any AIProvider,
        request: AIRequest
    ) async -> MemberResponse? {
        do {
            return try await withThrowingTaskGroup(of: MemberResponse.self) { group in
                group.addTask {
                    var accumulated = ""
                    var lastUsage: AIUsage?
                    let stream = member.complete(request: request, streaming: false)
                    for try await chunk in stream {
                        accumulated += chunk.text
                        if let usage = chunk.usage {
                            lastUsage = usage
                        }
                    }
                    return MemberResponse(
                        providerID: member.providerID,
                        text: accumulated,
                        usage: lastUsage
                    )
                }

                // Timeout task.
                group.addTask {
                    try await Task.sleep(for: .seconds(self.memberTimeout))
                    throw AIProviderError.timeout(provider: member.providerID)
                }

                // Return whichever finishes first.
                let result = try await group.next()!
                group.cancelAll()
                return result
            }
        } catch {
            // Member failed or timed out – exclude silently.
            return nil
        }
    }

    // MARK: – Round 2: Chair Request Building

    /// Constructs the request sent to the chair, embedding all member
    /// responses and the consensus strategy instructions.
    private func buildChairRequest(
        original: AIRequest,
        memberResponses: [MemberResponse]
    ) -> AIRequest {
        let strategyInstruction = strategyPrompt(for: strategy)

        var memberSummary = "The following responses were collected from council members:\n\n"
        for (index, response) in memberResponses.enumerated() {
            memberSummary += "--- Response \(index + 1) (Provider: \(response.providerID.rawValue)) ---\n"
            memberSummary += response.text
            memberSummary += "\n\n"
        }

        let chairSystemPrompt = """
        You are the chair of an AI council. Your task is to produce a final, \
        authoritative response based on the original request and the responses \
        from multiple AI providers.

        \(strategyInstruction)

        \(memberSummary)
        """

        return AIRequest(
            function: original.function,
            systemPrompt: chairSystemPrompt,
            userPrompt: original.userPrompt,
            messages: original.messages,
            temperature: original.temperature,
            maxTokens: original.maxTokens,
            responseFormat: original.responseFormat
        )
    }

    /// Returns human-readable instructions for the chair based on the
    /// selected consensus strategy.
    private func strategyPrompt(for strategy: ConsensusStrategy) -> String {
        switch strategy {
        case .chairDecides:
            return """
            Strategy: CHAIR DECIDES. Review all member responses and select \
            the best one. You may use your own judgement to pick the most \
            accurate and helpful answer. Output only your chosen answer.
            """
        case .majorityVote:
            return """
            Strategy: MAJORITY VOTE. Identify the response that most closely \
            aligns with the majority of member answers. If no clear majority \
            exists, synthesise from the most common elements. Output only the \
            consensus answer.
            """
        case .chairSynthesizes:
            return """
            Strategy: CHAIR SYNTHESISES. Create a new, improved response that \
            draws on the best elements from each member response. Resolve any \
            contradictions thoughtfully. Output only the synthesised answer.
            """
        case .unanimousOrChair:
            return """
            Strategy: UNANIMOUS OR CHAIR. If all member responses substantially \
            agree, output the common answer. If there is any significant \
            disagreement, use your own judgement to produce the best answer. \
            Output only the final answer.
            """
        }
    }
}
