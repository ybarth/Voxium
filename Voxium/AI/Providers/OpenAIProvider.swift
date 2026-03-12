// OpenAIProvider.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - OpenAIProvider

/// `AIProvider` backed by the OpenAI Chat Completions API.
///
/// Uses `gpt-4o` for complex functions (scheme compilation, council
/// deliberation, editing suggestions) and `gpt-4o-mini` for everything else.
actor OpenAIProvider: AIProvider {

    // MARK: – Properties

    nonisolated let providerID: AIProviderID = .openAI

    private let apiKey: String
    private let baseURL: URL
    private let session: URLSession

    // MARK: – Initialiser

    init(apiKey: String, baseURL: URL = URL(string: "https://api.openai.com")!) {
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
            return false // Prefer Replicate for image generation
        default:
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

    // MARK: – Request Building

    private func modelName(for function: AIFunction) -> String {
        switch function {
        case .schemeCompilation, .councilDeliberation, .editingSuggestions,
             .schemeApplication, .attributeAssignment:
            return "gpt-4o"
        default:
            return "gpt-4o-mini"
        }
    }

    private func buildURLRequest(for request: AIRequest, streaming: Bool) throws -> URLRequest {
        let endpoint = baseURL.appendingPathComponent("v1/chat/completions")
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "model": modelName(for: request.function),
            "stream": streaming,
        ]

        // Messages
        let messages: [[String: String]] = request.buildMessages().map { msg in
            ["role": msg.role.rawValue, "content": msg.content]
        }
        body["messages"] = messages

        if let temp = request.temperature {
            body["temperature"] = temp
        }
        if let maxTok = request.maxTokens {
            body["max_tokens"] = maxTok
        }
        if request.responseFormat == .json {
            body["response_format"] = ["type": "json_object"]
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
            throw AIProviderError.responseParsingFailed(detail: "Unexpected response structure.")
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
            if payload == "[DONE]" {
                break
            }
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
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
            throw AIProviderError.authenticationFailed(
                provider: .openAI, message: body
            )
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
                .flatMap(TimeInterval.init)
            throw AIProviderError.rateLimited(
                provider: .openAI, retryAfter: retryAfter
            )
        default:
            throw AIProviderError.serverError(statusCode: statusCode, body: body)
        }
    }
}
