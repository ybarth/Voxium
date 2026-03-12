// PerplexityProvider.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - PerplexityProvider

/// `AIProvider` backed by the Perplexity search-augmented generation API.
///
/// The Perplexity API is wire-compatible with the OpenAI Chat Completions
/// format, so this implementation shares much of the same parsing logic.
/// Default model: `sonar` (general-purpose search-grounded).
actor PerplexityProvider: AIProvider {

    // MARK: – Properties

    nonisolated let providerID: AIProviderID = .perplexity

    private let apiKey: String
    private let baseURL: URL
    private let session: URLSession

    // MARK: – Initialiser

    init(
        apiKey: String,
        baseURL: URL = URL(string: "https://api.perplexity.ai")!
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        self.session = URLSession(configuration: config)
    }

    // MARK: – AIProvider Conformance

    nonisolated func supports(_ function: AIFunction) -> Bool {
        switch function {
        case .textureGeneration:
            return false
        case .summarization, .contentClassification, .councilDeliberation:
            return true
        default:
            // Perplexity excels at search-grounded tasks; still usable for others.
            return true
        }
    }

    nonisolated func complete(
        request: AIRequest,
        streaming: Bool
    ) -> AsyncThrowingStream<AIResponseChunk, Error> {
        AsyncThrowingStream { continuation in
            Task { [self] in
                do {
                    let urlRequest = try await self.buildURLRequest(for: request, streaming: streaming)
                    if streaming {
                        try await self.streamResponse(urlRequest: urlRequest, continuation: continuation)
                    } else {
                        try await self.singleResponse(urlRequest: urlRequest, continuation: continuation)
                    }
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func completeStructured<T: Decodable & Sendable>(
        request: AIRequest,
        responseType: T.Type
    ) async throws -> T {
        var jsonRequest = request
        jsonRequest.responseFormat = .json
        if let sys = jsonRequest.systemPrompt {
            jsonRequest.systemPrompt = sys + "\nRespond with valid JSON only."
        } else {
            jsonRequest.systemPrompt = "Respond with valid JSON only."
        }

        var accumulated = ""
        for try await chunk in complete(request: jsonRequest, streaming: false) {
            accumulated += chunk.text
        }

        guard let data = accumulated.data(using: .utf8) else {
            throw AIProviderError.responseParsingFailed(detail: "Response is not valid UTF-8.")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw AIProviderError.responseParsingFailed(
                detail: "JSON decode failed: \(error.localizedDescription)"
            )
        }
    }

    // MARK: – Model Selection

    private func modelName(for function: AIFunction) -> String {
        switch function {
        case .summarization, .contentClassification:
            return "sonar"
        case .councilDeliberation, .schemeCompilation, .editingSuggestions:
            return "sonar-pro"
        default:
            return "sonar"
        }
    }

    // MARK: – Request Building

    private func buildURLRequest(for request: AIRequest, streaming: Bool) throws -> URLRequest {
        let endpoint = baseURL.appendingPathComponent("chat/completions")
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let messages: [[String: String]] = request.buildMessages().map { msg in
            ["role": msg.role.rawValue, "content": msg.content]
        }

        var body: [String: Any] = [
            "model": modelName(for: request.function),
            "messages": messages,
            "stream": streaming,
        ]

        if let temp = request.temperature {
            body["temperature"] = temp
        }
        if let maxTok = request.maxTokens {
            body["max_tokens"] = maxTok
        }

        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return urlRequest
    }

    // MARK: – Non-Streaming

    private func singleResponse(
        urlRequest: URLRequest,
        continuation: AsyncThrowingStream<AIResponseChunk, Error>.Continuation
    ) async throws {
        let (data, response) = try await session.data(for: urlRequest)
        try mapHTTPErrors(response: response, data: data)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIProviderError.responseParsingFailed(detail: "Unexpected Perplexity response.")
        }

        let finishReason = first["finish_reason"] as? String

        var usage: AIUsage?
        if let usageDict = json["usage"] as? [String: Int] {
            usage = AIUsage(
                promptTokens: usageDict["prompt_tokens"] ?? 0,
                completionTokens: usageDict["completion_tokens"] ?? 0
            )
        }

        continuation.yield(AIResponseChunk(text: content, finishReason: finishReason, usage: usage))
        continuation.finish()
    }

    // MARK: – Streaming (SSE)

    private func streamResponse(
        urlRequest: URLRequest,
        continuation: AsyncThrowingStream<AIResponseChunk, Error>.Continuation
    ) async throws {
        let (bytes, response) = try await session.bytes(for: urlRequest)
        try mapHTTPErrors(response: response, data: nil)

        for try await line in bytes.lines {
            guard line.hasPrefix("data: ") else { continue }
            let payload = String(line.dropFirst(6))
            if payload == "[DONE]" { break }

            guard let payloadData = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let first = choices.first else {
                continue
            }

            let finishReason = first["finish_reason"] as? String
            let delta = first["delta"] as? [String: Any]
            let content = delta?["content"] as? String ?? ""

            var usage: AIUsage?
            if let usageDict = json["usage"] as? [String: Int] {
                usage = AIUsage(
                    promptTokens: usageDict["prompt_tokens"] ?? 0,
                    completionTokens: usageDict["completion_tokens"] ?? 0
                )
            }

            if !content.isEmpty || finishReason != nil {
                continuation.yield(
                    AIResponseChunk(text: content, finishReason: finishReason, usage: usage)
                )
            }
        }

        continuation.finish()
    }

    // MARK: – Error Mapping

    private func mapHTTPErrors(response: URLResponse, data: Data?) throws {
        guard let http = response as? HTTPURLResponse else { return }
        let statusCode = http.statusCode

        guard !(200 ..< 300).contains(statusCode) else { return }

        let body: String
        if let data {
            body = String(data: data, encoding: .utf8) ?? "<binary>"
        } else {
            body = "<streaming>"
        }

        switch statusCode {
        case 401:
            throw AIProviderError.authenticationFailed(provider: .perplexity, message: body)
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
                .flatMap(TimeInterval.init)
            throw AIProviderError.rateLimited(provider: .perplexity, retryAfter: retryAfter)
        default:
            throw AIProviderError.serverError(statusCode: statusCode, body: body)
        }
    }
}
