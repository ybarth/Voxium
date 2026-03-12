// AnthropicProvider.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - AnthropicProvider

/// `AIProvider` backed by the Anthropic Messages API.
///
/// Default model: `claude-sonnet-4-20250514`. System prompts are sent via the
/// top-level `system` field rather than inside the `messages` array, per
/// Anthropic's API spec.
actor AnthropicProvider: AIProvider {

    // MARK: – Properties

    nonisolated let providerID: AIProviderID = .anthropic

    private let apiKey: String
    private let baseURL: URL
    private let session: URLSession
    private let anthropicVersion: String

    // MARK: – Initialiser

    init(
        apiKey: String,
        baseURL: URL = URL(string: "https://api.anthropic.com")!,
        anthropicVersion: String = "2023-06-01"
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.anthropicVersion = anthropicVersion
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        self.session = URLSession(configuration: config)
    }

    // MARK: – AIProvider Conformance

    nonisolated func supports(_ function: AIFunction) -> Bool {
        switch function {
        case .textureGeneration:
            return false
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

    // MARK: – Model Selection

    private func modelName(for function: AIFunction) -> String {
        switch function {
        case .schemeCompilation, .councilDeliberation, .editingSuggestions,
             .schemeApplication, .attributeAssignment:
            return "claude-sonnet-4-20250514"
        default:
            return "claude-sonnet-4-20250514"
        }
    }

    // MARK: – Request Building

    private func buildURLRequest(for request: AIRequest, streaming: Bool) throws -> URLRequest {
        let endpoint = baseURL.appendingPathComponent("v1/messages")
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(anthropicVersion, forHTTPHeaderField: "anthropic-version")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Build messages excluding the system role – Anthropic uses a separate field.
        var conversationMessages: [[String: String]] = []
        for msg in request.buildMessages() where msg.role != .system {
            conversationMessages.append([
                "role": msg.role.rawValue,
                "content": msg.content,
            ])
        }

        // Ensure at least one user message exists.
        if conversationMessages.isEmpty {
            conversationMessages.append(["role": "user", "content": request.userPrompt])
        }

        var body: [String: Any] = [
            "model": modelName(for: request.function),
            "messages": conversationMessages,
            "stream": streaming,
        ]

        // System prompt goes in the top-level "system" field.
        if let sys = request.systemPrompt, !sys.isEmpty {
            body["system"] = sys
        }
        if let temp = request.temperature {
            body["temperature"] = temp
        }
        body["max_tokens"] = request.maxTokens ?? 4096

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
              let contentBlocks = json["content"] as? [[String: Any]] else {
            throw AIProviderError.responseParsingFailed(detail: "Unexpected Anthropic response.")
        }

        let text = contentBlocks.compactMap { block -> String? in
            guard (block["type"] as? String) == "text" else { return nil }
            return block["text"] as? String
        }.joined()

        let stopReason = json["stop_reason"] as? String

        var usage: AIUsage?
        if let usageDict = json["usage"] as? [String: Int] {
            usage = AIUsage(
                promptTokens: usageDict["input_tokens"] ?? 0,
                completionTokens: usageDict["output_tokens"] ?? 0
            )
        }

        continuation.yield(AIResponseChunk(text: text, finishReason: stopReason, usage: usage))
        continuation.finish()
    }

    // MARK: – Streaming (SSE)

    private func streamResponse(
        urlRequest: URLRequest,
        continuation: AsyncThrowingStream<AIResponseChunk, Error>.Continuation
    ) async throws {
        let (bytes, response) = try await session.bytes(for: urlRequest)
        try mapHTTPErrors(response: response, data: nil)

        var currentEvent: String?
        for try await line in bytes.lines {
            if line.hasPrefix("event: ") {
                currentEvent = String(line.dropFirst(7))
                continue
            }
            guard line.hasPrefix("data: ") else { continue }
            let payload = String(line.dropFirst(6))

            guard let payloadData = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any]
            else { continue }

            switch currentEvent {
            case "content_block_delta":
                if let delta = json["delta"] as? [String: Any],
                   let text = delta["text"] as? String, !text.isEmpty {
                    continuation.yield(AIResponseChunk(text: text))
                }

            case "message_delta":
                let stopReason = (json["delta"] as? [String: Any])?["stop_reason"] as? String
                var usage: AIUsage?
                if let usageDict = json["usage"] as? [String: Int] {
                    usage = AIUsage(
                        promptTokens: usageDict["input_tokens"] ?? 0,
                        completionTokens: usageDict["output_tokens"] ?? 0
                    )
                }
                continuation.yield(AIResponseChunk(text: "", finishReason: stopReason, usage: usage))

            case "message_stop":
                break

            case "error":
                let errMsg = (json["error"] as? [String: Any])?["message"] as? String ?? "Unknown"
                continuation.finish(throwing: AIProviderError.serverError(statusCode: 0, body: errMsg))
                return

            default:
                break
            }
            currentEvent = nil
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
            throw AIProviderError.authenticationFailed(provider: .anthropic, message: body)
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
                .flatMap(TimeInterval.init)
            throw AIProviderError.rateLimited(provider: .anthropic, retryAfter: retryAfter)
        case 529:
            throw AIProviderError.serverError(statusCode: statusCode, body: "Anthropic overloaded")
        default:
            throw AIProviderError.serverError(statusCode: statusCode, body: body)
        }
    }
}
