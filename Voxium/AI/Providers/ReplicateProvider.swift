// ReplicateProvider.swift
// Voxium – Phase 5 AI Integration
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - ReplicateProvider

/// `AIProvider` backed by the Replicate prediction API, primarily for
/// image and texture generation workloads.
///
/// Uses a poll-based workflow: submit a prediction, then poll until it
/// reaches a terminal status (`succeeded`, `failed`, `canceled`).
actor ReplicateProvider: AIProvider {

    // MARK: – Properties

    nonisolated let providerID: AIProviderID = .replicate

    private let apiKey: String
    private let baseURL: URL
    private let session: URLSession

    /// How long (in seconds) to wait between poll attempts.
    private let pollInterval: TimeInterval

    /// Maximum total wall-clock time (in seconds) to wait for a prediction.
    private let maxPollDuration: TimeInterval

    // MARK: – Default Model Versions

    /// SDXL model version for general image generation.
    private static let sdxlVersion =
        "39ed52f2a78e934b3ba6e2a89f5b1c712de7dfea535525255b1aa35c5565e08b"

    // MARK: – Initialiser

    init(
        apiKey: String,
        baseURL: URL = URL(string: "https://api.replicate.com")!,
        pollInterval: TimeInterval = 2.0,
        maxPollDuration: TimeInterval = 300
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.pollInterval = pollInterval
        self.maxPollDuration = maxPollDuration
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        self.session = URLSession(configuration: config)
    }

    // MARK: – AIProvider Conformance

    nonisolated func supports(_ function: AIFunction) -> Bool {
        switch function {
        case .textureGeneration:
            return true
        default:
            return false
        }
    }

    nonisolated func complete(
        request: AIRequest,
        streaming: Bool
    ) -> AsyncThrowingStream<AIResponseChunk, Error> {
        AsyncThrowingStream { continuation in
            Task { [self] in
                do {
                    let prediction = try await self.createPrediction(for: request)
                    let result = try await self.pollPrediction(id: prediction.id)
                    continuation.yield(AIResponseChunk(text: result, finishReason: "stop"))
                    continuation.finish()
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
        var accumulated = ""
        for try await chunk in complete(request: request, streaming: false) {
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

    // MARK: – Prediction Lifecycle

    private struct PredictionRef {
        let id: String
        let getURL: URL
    }

    private func createPrediction(for request: AIRequest) async throws -> PredictionRef {
        let endpoint = baseURL.appendingPathComponent("v1/predictions")
        var urlRequest = URLRequest(url: endpoint)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let input: [String: Any] = buildInput(for: request)

        let body: [String: Any] = [
            "version": Self.sdxlVersion,
            "input": input,
        ]

        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: urlRequest)
        try mapHTTPErrors(response: response, data: data)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? String else {
            throw AIProviderError.responseParsingFailed(
                detail: "Missing 'id' in Replicate create response."
            )
        }

        let getURLString = (json["urls"] as? [String: Any])?["get"] as? String
        let getURL: URL
        if let urlStr = getURLString, let parsed = URL(string: urlStr) {
            getURL = parsed
        } else {
            getURL = baseURL.appendingPathComponent("v1/predictions/\(id)")
        }

        return PredictionRef(id: id, getURL: getURL)
    }

    private func pollPrediction(id: String) async throws -> String {
        let getURL = baseURL.appendingPathComponent("v1/predictions/\(id)")
        let deadline = Date().addingTimeInterval(maxPollDuration)

        while Date() < deadline {
            try await Task.sleep(for: .seconds(pollInterval))

            var urlRequest = URLRequest(url: getURL)
            urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

            let (data, response) = try await session.data(for: urlRequest)
            try mapHTTPErrors(response: response, data: data)

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let status = json["status"] as? String else {
                continue
            }

            switch status {
            case "succeeded":
                return outputToString(json["output"])
            case "failed":
                let errorDetail = (json["error"] as? String) ?? "Unknown Replicate error"
                throw AIProviderError.serverError(statusCode: 0, body: errorDetail)
            case "canceled":
                throw AIProviderError.serverError(statusCode: 0, body: "Prediction was canceled.")
            default:
                // "starting", "processing" — keep polling.
                continue
            }
        }

        throw AIProviderError.timeout(provider: .replicate)
    }

    // MARK: – Helpers

    /// Builds the `input` dictionary for image generation models.
    private func buildInput(for request: AIRequest) -> [String: Any] {
        var input: [String: Any] = [
            "prompt": request.userPrompt,
        ]
        if let sys = request.systemPrompt, !sys.isEmpty {
            input["negative_prompt"] = sys // Repurpose system prompt as negative prompt.
        }
        return input
    }

    /// Converts the heterogeneous `output` value from Replicate into a string.
    /// For image models the output is typically an array of URL strings.
    private func outputToString(_ output: Any?) -> String {
        if let array = output as? [String] {
            return array.joined(separator: "\n")
        }
        if let str = output as? String {
            return str
        }
        if let output {
            if let data = try? JSONSerialization.data(withJSONObject: output),
               let str = String(data: data, encoding: .utf8) {
                return str
            }
        }
        return ""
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
            body = "<no body>"
        }

        switch statusCode {
        case 401:
            throw AIProviderError.authenticationFailed(provider: .replicate, message: body)
        case 422:
            throw AIProviderError.invalidRequest(detail: body)
        case 429:
            throw AIProviderError.rateLimited(provider: .replicate, retryAfter: nil)
        default:
            throw AIProviderError.serverError(statusCode: statusCode, body: body)
        }
    }
}
