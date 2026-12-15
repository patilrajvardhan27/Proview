import Foundation

/// Tokens one request used, as the AI platform reported them. `input` excludes cached tokens.
public struct TokenUsage: Codable, Equatable, Sendable {
    public var input: Int
    public var output: Int
    /// Tokens written to the platform's prompt cache (Claude bills these at a premium).
    public var cacheWrite: Int
    /// Tokens served from the prompt cache, billed at a discount.
    public var cacheRead: Int

    public init(input: Int = 0, output: Int = 0, cacheWrite: Int = 0, cacheRead: Int = 0) {
        self.input = input
        self.output = output
        self.cacheWrite = cacheWrite
        self.cacheRead = cacheRead
    }

    public var total: Int { input + output + cacheWrite + cacheRead }
    /// Everything sent to the model, cached or not.
    public var prompt: Int { input + cacheWrite + cacheRead }

    public static func + (lhs: TokenUsage, rhs: TokenUsage) -> TokenUsage {
        TokenUsage(input: lhs.input + rhs.input, output: lhs.output + rhs.output,
                   cacheWrite: lhs.cacheWrite + rhs.cacheWrite, cacheRead: lhs.cacheRead + rhs.cacheRead)
    }

    /// Reads the usage block of a response in the provider's format, with the model that answered.
    /// Returns nil when the response carries no usage.
    static func parse(_ data: Data, provider: AIProvider) -> (usage: TokenUsage, model: String?)? {
        switch provider.style {
        case .messages:
            struct Usage: Decodable {
                let input_tokens: Int?, output_tokens: Int?
                let cache_creation_input_tokens: Int?, cache_read_input_tokens: Int?
            }
            struct Response: Decodable { let usage: Usage?; let model: String? }
            guard let response = try? JSONDecoder().decode(Response.self, from: data), let u = response.usage else { return nil }
            return (TokenUsage(input: u.input_tokens ?? 0, output: u.output_tokens ?? 0,
                               cacheWrite: u.cache_creation_input_tokens ?? 0,
                               cacheRead: u.cache_read_input_tokens ?? 0), response.model)
        case .chatCompletions:
            struct Details: Decodable { let cached_tokens: Int? }
            struct Usage: Decodable {
                let prompt_tokens: Int?, completion_tokens: Int?
                let prompt_tokens_details: Details?
                /// DeepSeek reports cache hits here instead.
                let prompt_cache_hit_tokens: Int?
            }
            struct Response: Decodable { let usage: Usage?; let model: String? }
            guard let response = try? JSONDecoder().decode(Response.self, from: data), let u = response.usage else { return nil }
            let prompt = u.prompt_tokens ?? 0
            let cached = min(u.prompt_tokens_details?.cached_tokens ?? u.prompt_cache_hit_tokens ?? 0, prompt)
            return (TokenUsage(input: prompt - cached, output: u.completion_tokens ?? 0, cacheRead: cached), response.model)
        case .gemini:
            struct Usage: Decodable {
                let promptTokenCount: Int?, candidatesTokenCount: Int?
                let thoughtsTokenCount: Int?, cachedContentTokenCount: Int?
            }
            struct Response: Decodable { let usageMetadata: Usage?; let modelVersion: String? }
            guard let response = try? JSONDecoder().decode(Response.self, from: data),
                  let u = response.usageMetadata else { return nil }
            let prompt = u.promptTokenCount ?? 0
            let cached = min(u.cachedContentTokenCount ?? 0, prompt)
            // Thinking tokens are billed as output.
            return (TokenUsage(input: prompt - cached,
                               output: (u.candidatesTokenCount ?? 0) + (u.thoughtsTokenCount ?? 0),
                               cacheRead: cached), response.modelVersion)
        }
    }
}

/// List prices, in US dollars per million tokens, for estimating what a question cost.
///
/// Only models whose prices are known are listed (Claude, at Anthropic's list prices).
/// Other models get no estimate rather than a guess: their token counts are still shown,
/// and the platform's own console has the exact charges.
public enum UsagePricing {
    public struct Rates: Equatable, Sendable {
        public let input, output, cacheWrite, cacheRead: Double
    }

    /// 5-minute cache writes cost 1.25 times the input price.
    private static func rates(_ input: Double, _ output: Double, cacheRead: Double) -> Rates {
        Rates(input: input, output: output, cacheWrite: input * 1.25, cacheRead: cacheRead)
    }

    /// The rates for `model`, or nil when they aren't known. Claude Haiku 5.5 has a
    /// higher rate card for prompts over 100K tokens.
    public static func rates(for model: String, provider: AIProvider, promptTokens: Int) -> Rates? {
        guard provider == .anthropic else { return nil }
        switch model {
        case "claude-fable-5-2": return rates(8, 40, cacheRead: 0.20)
        case "claude-opus-5-5": return rates(4, 20, cacheRead: 0.20)
        case "claude-sonnet-5-5": return rates(2, 10, cacheRead: 0.10)
        // Fallback models a refused request may be re-run on.
        case "claude-sonnet-5": return rates(2, 10, cacheRead: 0.20)
        case "claude-opus-5": return rates(5, 25, cacheRead: 0.50)
        case "claude-opus-4-8": return rates(5, 25, cacheRead: 0.50)
        case "claude-haiku-5-5":
            return promptTokens > 100_000 ? rates(0.50, 2.50, cacheRead: 0.05) : rates(0.10, 0.50, cacheRead: 0.01)
        default: return nil
        }
    }

    /// The estimated cost in US dollars, or nil when the model's prices aren't known.
    public static func cost(of usage: TokenUsage, model: String, provider: AIProvider) -> Double? {
        guard let r = rates(for: model, provider: provider, promptTokens: usage.prompt) else { return nil }
        let millionths = Double(usage.input) * r.input + Double(usage.output) * r.output
            + Double(usage.cacheWrite) * r.cacheWrite + Double(usage.cacheRead) * r.cacheRead
        return millionths / 1_000_000
    }
}
