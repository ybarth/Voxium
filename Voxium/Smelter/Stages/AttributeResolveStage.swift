// AttributeResolveStage.swift
// Voxium – Phase 6 Smelter Pipeline
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - AttributeResolveStage

/// Stage 4: Resolves any remaining visual and organisational attributes.
///
/// - AI-assigns colours to the Ingot and any bars that lack an explicit colour.
/// - Generates textures for bars whose ``TextureSource`` is `.aiPrompt`.
/// - Resolves tag inheritance so every bar has a fully-resolved tag set.
/// - Ensures every bar has at minimum a sort order and valid offsets.
struct AttributeResolveStage: SmelterStage {

    let stageName = "AttributeResolveStage"

    private let aiRouter: any AIRouting
    private let logger = Logger(subsystem: "com.voxium.smelter", category: "AttributeResolveStage")

    init(aiRouter: any AIRouting) {
        self.aiRouter = aiRouter
    }

    func process(_ context: SmelterContext) async throws -> SmelterContext {
        var ctx = context

        // 1. Resolve ingot-level colour if not already set.
        if ctx.color == nil {
            ctx = await resolveIngotColor(ctx)
        }

        // 2. Resolve per-bar colours.
        ctx = await resolveBarColors(ctx)

        // 3. Generate textures from aiPrompt sources.
        ctx = await resolveTextures(ctx)

        // 4. Resolve tag inheritance.
        ctx = resolveTagInheritance(ctx)

        // 5. Validate and normalise bar drafts.
        ctx = normaliseBars(ctx)

        logger.info("Attribute resolution complete. \(ctx.bars.count) bar(s), ingot colour: \(ctx.color != nil ? "set" : "unset").")
        return ctx
    }

    // MARK: – Colour Resolution

    /// Ask the AI to suggest an Ingot-level colour based on content semantics.
    private func resolveIngotColor(_ context: SmelterContext) async -> SmelterContext {
        var ctx = context

        let preview = String(ctx.rawText.prefix(500))
        let request = AIRequest(
            function: .attributeAssignment,
            systemPrompt: """
                You assign a single semantic colour to a text snippet for a \
                TTS note application. Return JSON with keys "r", "g", "b", "a" \
                (Float 0.0-1.0). Choose a colour that reflects the content's \
                mood, topic, or urgency. Return ONLY valid JSON.
                """,
            userPrompt: preview,
            temperature: 0.3,
            maxTokens: 128,
            responseFormat: .json
        )

        do {
            let colorDTO = try await aiRouter.completeStructured(
                request: request,
                responseType: ColorDTO.self
            )
            ctx.color = CodableColor(
                r: colorDTO.r,
                g: colorDTO.g,
                b: colorDTO.b,
                a: colorDTO.a
            )
        } catch {
            ctx.addError(
                stage: stageName,
                description: "AI colour assignment failed: \(error.localizedDescription). Using default."
            )
            // Fallback: a neutral warm grey.
            ctx.color = CodableColor(r: 0.65, g: 0.63, b: 0.60, a: 1.0)
        }

        return ctx
    }

    /// Assign colours to bars that do not already have an override.
    private func resolveBarColors(_ context: SmelterContext) async -> SmelterContext {
        var ctx = context

        // Collect indices of bars that need colour.
        let uncoloredIndices = ctx.bars.indices.filter { ctx.bars[$0].overrideColor == nil }
        guard !uncoloredIndices.isEmpty else { return ctx }

        // For efficiency, ask AI for all bar colours in a single call.
        let barDescriptions = uncoloredIndices.map { idx -> String in
            let bar = ctx.bars[idx]
            let start = ctx.rawText.index(
                ctx.rawText.startIndex,
                offsetBy: min(bar.startOffset, ctx.rawText.count)
            )
            let end = ctx.rawText.index(
                ctx.rawText.startIndex,
                offsetBy: min(bar.endOffset, ctx.rawText.count)
            )
            let snippet = String(ctx.rawText[start..<end].prefix(200))
            return "Bar \(idx): \"\(snippet)\""
        }

        let request = AIRequest(
            function: .attributeAssignment,
            systemPrompt: """
                Assign semantic colours to each text bar. Return a JSON array \
                of objects with keys "index" (Int), "r", "g", "b", "a" (Float 0-1). \
                Each colour should subtly reflect the bar's content while being \
                visually cohesive with others. Return ONLY valid JSON.
                """,
            userPrompt: barDescriptions.joined(separator: "\n"),
            temperature: 0.3,
            maxTokens: 1024,
            responseFormat: .json
        )

        do {
            let response = try await aiRouter.completeStructured(
                request: request,
                responseType: BarColorsResponse.self
            )
            for item in response.colors {
                guard item.index >= 0, item.index < ctx.bars.count else { continue }
                ctx.bars[item.index].overrideColor = CodableColor(
                    r: item.r, g: item.g, b: item.b, a: item.a
                )
            }
        } catch {
            ctx.addError(
                stage: stageName,
                description: "AI bar colour assignment failed: \(error.localizedDescription). Bars will inherit ingot colour."
            )
            // Non-fatal: bars simply inherit the ingot colour.
        }

        return ctx
    }

    // MARK: – Texture Resolution

    /// Generate textures for bars (or the ingot) whose texture source is `.aiPrompt`.
    private func resolveTextures(_ context: SmelterContext) async -> SmelterContext {
        var ctx = context

        // Ingot-level texture.
        if case .aiPrompt(let prompt) = ctx.texture {
            do {
                let imageData = try await generateTexture(prompt: prompt)
                ctx.texture = .imageData(imageData)
            } catch {
                ctx.addError(
                    stage: stageName,
                    description: "Ingot texture generation failed: \(error.localizedDescription)."
                )
                ctx.texture = nil
            }
        }

        // Per-bar textures.
        for i in ctx.bars.indices {
            if case .aiPrompt(let prompt) = ctx.bars[i].overrideTexture {
                do {
                    let imageData = try await generateTexture(prompt: prompt)
                    ctx.bars[i].overrideTexture = .imageData(imageData)
                } catch {
                    ctx.addError(
                        stage: stageName,
                        description: "Bar \(i) texture generation failed: \(error.localizedDescription)."
                    )
                    ctx.bars[i].overrideTexture = nil
                }
            }
        }

        return ctx
    }

    /// Request texture generation from the AI provider (Replicate-backed).
    private func generateTexture(prompt: String) async throws -> Data {
        let request = AIRequest(
            function: .textureGeneration,
            systemPrompt: "Generate a subtle, tiled visual texture described by the user prompt. Return the raw image data as a base64-encoded JSON string under the key \"image\".",
            userPrompt: prompt,
            temperature: 0.5,
            maxTokens: 8192,
            responseFormat: .json
        )

        let response = try await aiRouter.completeStructured(
            request: request,
            responseType: TextureResponse.self
        )

        guard let data = Data(base64Encoded: response.image) else {
            throw AIProviderError.responseParsingFailed(
                detail: "Texture response contained invalid base64 data."
            )
        }
        return data
    }

    // MARK: – Tag Inheritance

    /// Ensures every bar that has `inheritsTags == true` carries the
    /// ingot-level tags (without duplicating keys that already exist on the bar).
    private func resolveTagInheritance(_ context: SmelterContext) -> SmelterContext {
        var ctx = context
        let ingotTagKeys = Set(ctx.tags.map(\.key))

        for i in ctx.bars.indices {
            guard ctx.bars[i].inheritsTags else { continue }
            let barTagKeys = Set(ctx.bars[i].tags.map(\.key))
            let inherited = ctx.tags.filter { !barTagKeys.contains($0.key) }
            ctx.bars[i].tags.append(contentsOf: inherited)
        }

        // Deduplicate ingot-level tags.
        var seen = Set<String>()
        ctx.tags = ctx.tags.filter { seen.insert($0.key).inserted }

        _ = ingotTagKeys // silence unused-variable warning

        return ctx
    }

    // MARK: – Normalisation

    /// Validates offsets, ensures sort orders are contiguous, and fills gaps.
    private func normaliseBars(_ context: SmelterContext) -> SmelterContext {
        var ctx = context

        // Remove invalid bars.
        ctx.bars = ctx.bars.filter { bar in
            bar.startOffset >= 0 &&
            bar.endOffset > bar.startOffset &&
            bar.endOffset <= ctx.rawText.count
        }

        // Sort by start offset.
        ctx.bars.sort { $0.startOffset < $1.startOffset }

        // Re-assign contiguous sort orders.
        for i in ctx.bars.indices {
            ctx.bars[i].sortOrder = i
        }

        // If there are no bars at all, create a single bar spanning the full text.
        if ctx.bars.isEmpty && !ctx.rawText.isEmpty {
            ctx.bars.append(BarDraft(
                startOffset: 0,
                endOffset: ctx.rawText.count,
                sortOrder: 0
            ))
        }

        return ctx
    }
}

// MARK: - DTOs

private struct ColorDTO: Codable, Sendable {
    var r: Float
    var g: Float
    var b: Float
    var a: Float
}

private struct BarColorItem: Codable, Sendable {
    var index: Int
    var r: Float
    var g: Float
    var b: Float
    var a: Float
}

private struct BarColorsResponse: Codable, Sendable {
    var colors: [BarColorItem]
}

private struct TextureResponse: Codable, Sendable {
    var image: String
}
