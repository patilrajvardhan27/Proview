import Foundation

/// Sends requests over HTTPS; abstracted so behaviour can be checked without a network.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// URLSession transport with no cookies, credential storage or response caching.
public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(timeout: TimeInterval = 180) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MessagesError.invalidResponse }
        return (data, http)
    }
}

public enum MessagesError: Error, Equatable, LocalizedError {
    case missingKey, unauthorized, rateLimited, overloaded, refused, truncated, invalidResponse
    case documentTooLong, unreadableDocument
    case rejected(String)
    case server(Int)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .missingKey: return "Add an API key in Settings to ask questions."
        case .unauthorized: return "The API key was rejected. Check it in Settings."
        case .rateLimited: return "Too many requests right now. Wait a moment and try again."
        case .overloaded: return "The service is busy. Try again shortly."
        case .refused: return "This question could not be answered for this document."
        case .truncated: return "The answer was cut short. Try a more specific question."
        case .invalidResponse: return "The service returned an unexpected response."
        case .documentTooLong: return "This document is too long for question search."
        case .unreadableDocument: return "This document has no selectable text to search."
        case .rejected(let message): return "The request was rejected: \(message)"
        case .server(let status): return "The service returned an error (\(status))."
        case .network(let message): return "Could not reach the service: \(message)"
        }
    }
}

/// Minimal JSON-over-HTTPS client for AI provider APIs, with bounded retries.
public struct MessagesClient: Sendable {
    public static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")
    static let apiVersion = "2026-10-21"
    static let retryableStatuses: Set<Int> = [429, 500, 502, 503, 504, 529]

    private let apiKey: String
    private let endpoint: URL?
    private let headers: [String: String]
    private let transport: HTTPTransport
    private let maxRetries: Int

    /// An Anthropic Messages API client.
    public init(apiKey: String, transport: HTTPTransport = URLSessionTransport(),
                betas: [String] = [], maxRetries: Int = 2) {
        var headers = AIProvider.anthropic.headers(apiKey: apiKey)
        headers["anthropic-version"] = Self.apiVersion
        if !betas.isEmpty { headers["anthropic-beta"] = betas.joined(separator: ",") }
        self.init(apiKey: apiKey, endpoint: Self.endpoint, headers: headers, transport: transport, maxRetries: maxRetries)
    }

    /// A client for any provider; `headers` must already carry the key.
    init(apiKey: String, endpoint: URL?, headers: [String: String],
         transport: HTTPTransport, maxRetries: Int = 2) {
        self.apiKey = apiKey
        self.endpoint = endpoint
        self.headers = headers
        self.transport = transport
        self.maxRetries = maxRetries
    }

    /// Posts `body` (a JSON object) and returns the decoded response JSON data.
    public func send(_ body: Data) async throws -> Data {
        guard !apiKey.isEmpty else { throw MessagesError.missingKey }
        guard let endpoint else { throw MessagesError.rejected("that model name isn’t valid.") }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }

        var attempt = 0
        while true {
            try Task.checkCancellation()
            let data: Data, response: HTTPURLResponse
            do {
                (data, response) = try await transport.send(request)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch let error as URLError {
                throw MessagesError.network(error.localizedDescription)
            }
            if (200..<300).contains(response.statusCode) { return data }
            if Self.retryableStatuses.contains(response.statusCode), attempt < maxRetries {
                attempt += 1
                try await Task.sleep(for: .seconds(delay(for: response, attempt: attempt)))
                continue
            }
            throw error(for: response.statusCode, body: data)
        }
    }

    private func delay(for response: HTTPURLResponse, attempt: Int) -> Double {
        if let header = response.value(forHTTPHeaderField: "retry-after"), let seconds = Double(header) {
            return min(max(seconds, 0), 30)
        }
        return Double(attempt * attempt)
    }

    private func error(for status: Int, body: Data) -> MessagesError {
        switch status {
        case 401, 403: return .unauthorized
        case 429: return .rateLimited
        case 529: return .overloaded
        case 400, 404, 413, 422:
            struct Envelope: Decodable { struct Detail: Decodable { let message: String }; let error: Detail }
            let message = (try? JSONDecoder().decode(Envelope.self, from: body))?.error.message
            // Gemini reports a bad key as a 400.
            if let message, message.localizedCaseInsensitiveContains("API key not valid") { return .unauthorized }
            return status == 413 ? .documentTooLong : .rejected(String((message ?? "status \(status)").prefix(300)))
        default: return .server(status)
        }
    }
}
