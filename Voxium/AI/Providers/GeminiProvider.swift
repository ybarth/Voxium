// GeminiProvider.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - GeminiProvider

/// `AIProvider` backed by the Google Generative Language (Gemini) API.
///
/// Default model: `gemini-2.0-flash`. The API key is passed as a query
/// parameter rather than a header.
actor GeminiProvider: AIProvider {

    // MARK: – Properties

    nonisolated let providerID: AIProviderID = .gemini

    private let apiKey: String
    private let baseURL: URL
    private let session: URLSession

    // MARK: – Initialiser

    init(
        apiKey: String,
        baseURL: URL = URL(string: "https://generativelanguage.googleapis.com")!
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
                    let model = await self.modelName(for: request.function)
                    if streaming {
                        let urlRequest = try await self.buildURLRequest(
                            for: request, model: model, streaming: true
                        )
                        try await self.streamResponse(urlRequest: urlRequest, continuation: continuation)
                    } else {
                        let urlRequest = try await self.buildURLRequest(
                            for: request, model: model, streaming: false
                        )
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
        case .schemeCompilation, .councilDeliberation:
            return "gemini-2.0-flash"
        default:
            return "gemini-2.0-flash"
        }
    }

    // MARK: – Request Building

    private func buildURLRequest(
        for request: AIRequest,
        model: String,
        streaming: Bool
    ) throws -> URLRequest {
        let action = streaming ? "streamGenerateContent" : "generateContent"
        let path = "v1beta/models/\(model):\(action)"
        var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [URLQueryItem(name: "key", value: apiKey)]

        if streaming {
            components.queryItems?.append(URLQueryItem(name: "alt", value: "sse"))
        }

        var urlRequest = URLRequest(url: components.url!)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Build Gemini-format contents.
        var parts: [[String: String]] = []
        var systemInstruction: [String: Any]?

        if let sys = request.systemPrompt, !sys.isEmpty {
            systemInstruction = [
                "parts": [["text": sys]]
            ]
        }

        // Map conversation messages to Gemini "contents".
        var contents: [[String: Any]] = []
        for msg in request.messages {
            switch msg.role {
            case .system:
                // Append to system instruction.
                if systemInstruction == nil {
                    systemInstruction = ["parts": [["text": msg.content]]]
                }
            case .user:
                contents.append([
                    "role": "user",
                    "parts": [["text": msg.content]],
                ])
            case .assistant:
                contents.append([
                    "role": "model",
                    "parts": [["text": msg.content]],
                ])
            }
        }

        // Always append the user prompt as the final turn.
        parts.append(["text": request.userPrompt])
        contents.append([
            "role": "user",
            "parts": parts,
        ])

        var body: [String: Any] = [
            "contents": contents,
        ]

        if let sysInst = systemInstruction {
            body["systemInstruction"] = sysInst
        }

        // Generation config.
        var generationConfig: [String: Any] = [:]
        if let temp = request.temperature {
            generationConfig["temperature"] = temp
        }
        if let maxTok = request.maxTokens {
            generationConfig["maxOutputTokens"] = maxTok
        }
        if request.responseFormat == .json {
            generationConfig["responseMimeType"] = "application/json"
        }
        if !generationConfig.isEmpty {
            body["generationConfig"] = generationConfig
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
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw AIProviderError.responseParsingFailed(detail: "Unexpected Gemini response.")
        }

        let text = parts.compactMap { $0["text"] as? String }.joined()
        let finishReason = first["finishReason"] as? String

        var usage: AIUsage?
        if let usageMeta = json["usageMetadata"] as? [String: Int] {
            usage = AIUsage(
                promptTokens: usageMeta["promptTokenCount"] ?? 0,
                completionTokens: usageMeta["candidatesTokenCount"] ?? 0
            )
        }

        continuation.yield(AIResponseChunk(text: text, finishReason: finishReason, usage: usage))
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

            guard let payloadData = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
                  let candidates = json["candidates"] as? [[String: Any]],
                  let first = candidates.first,
                  let content = first["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]] else {
                continue
            }

            let text = parts.compactMap { $0["text"] as? String }.joined()
            let finishReason = first["finishReason"] as? String

            var usage: AIUsage?
            if let usageMeta = json["usageMetadata"] as? [String: Int] {
                usage = AIUsage(
                    promptTokens: usageMeta["promptTokenCount"] ?? 0,
                    completionTokens: usageMeta["candidatesTokenCount"] ?? 0
                )
            }

            if !text.isEmpty || finishReason != nil {
                continuation.yield(
                    AIResponseChunk(text: text, finishReason: finishReason, usage: usage)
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
        case 400:
            throw AIProviderError.invalidRequest(detail: body)
        case 401, 403:
            throw AIProviderError.authenticationFailed(provider: .gemini, message: body)
        case 429:
            throw AIProviderError.rateLimited(provider: .gemini, retryAfter: nil)
        default:
            throw AIProviderError.serverError(statusCode: statusCode, body: body)
        }
    }
}
