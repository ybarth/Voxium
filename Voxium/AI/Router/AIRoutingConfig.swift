// AIRoutingConfig.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - ConsensusStrategy

/// Determines how the LLM Council resolves multiple provider responses into
/// a single output.
enum ConsensusStrategy: String, Codable, Hashable, Sendable {
    /// The chair provider makes the final call based on all member responses.
    case chairDecides
    /// The most common answer (by content similarity) is selected.
    case majorityVote
    /// The chair synthesises a new response drawing from all member responses.
    case chairSynthesizes
    /// All members must agree, otherwise the chair decides.
    case unanimousOrChair
}

// MARK: - AIRoutingConfig

/// Maps each `AIFunction` to a preferred `AIProviderID` and holds council
/// configuration. Codable for user-preferences persistence.
struct AIRoutingConfig: Codable, Sendable {

    // MARK: – Function → Provider Mapping

    /// Explicit function-to-provider overrides. Functions not present here
    /// fall through to `defaultProvider`.
    var functionMapping: [AIFunction: AIProviderID]

    /// The provider used when no explicit mapping exists for a function.
    var defaultProvider: AIProviderID

    // MARK: – Council Configuration

    /// Provider IDs that participate in council deliberations.
    var councilMembers: [AIProviderID]

    /// The provider that serves as the council chair (synthesiser / arbiter).
    var councilChair: AIProviderID

    /// Functions that should be handled by the LLM Council rather than a
    /// single provider.
    var councilEnabledFunctions: Set<AIFunction>

    /// How the council resolves divergent member responses.
    var consensusStrategy: ConsensusStrategy

    /// Maximum time (in seconds) to wait for a single council member before
    /// proceeding without its response.
    var councilMemberTimeout: TimeInterval

    // MARK: – Lookup

    /// Returns the preferred provider for `function`, falling back to
    /// `defaultProvider` if no explicit mapping is set.
    func providerID(for function: AIFunction) -> AIProviderID {
        functionMapping[function] ?? defaultProvider
    }

    // MARK: – Defaults

    /// Sensible out-of-the-box configuration.
    ///
    /// - OpenAI handles most text-centric tasks.
    /// - Replicate handles image / texture generation.
    /// - Perplexity handles search-grounded summarisation.
    /// - Council mode is disabled by default.
    static let `default` = AIRoutingConfig(
        functionMapping: [
            .textParsing: .openAI,
            .schemeCompilation: .openAI,
            .schemeApplication: .openAI,
            .attributeAssignment: .openAI,
            .contentClassification: .openAI,
            .textureGeneration: .replicate,
            .summarization: .perplexity,
            .editingSuggestions: .openAI,
            .transcriptionCorrection: .openAI,
            .dictationFormatting: .openAI,
            .councilDeliberation: .openAI,
        ],
        defaultProvider: .openAI,
        councilMembers: [.openAI, .anthropic, .gemini],
        councilChair: .anthropic,
        councilEnabledFunctions: [],
        consensusStrategy: .chairSynthesizes,
        councilMemberTimeout: 30
    )
}
