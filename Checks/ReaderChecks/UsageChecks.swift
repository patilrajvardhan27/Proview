import Foundation
@testable import ReaderCore

/// Token counts read from each platform's response, and the cost estimates built on them.
enum UsageChecks {
    static func run(_ r: CheckRunner) async {
        let claude = #"{"model":"claude-sonnet-5-5","usage":{"input_tokens":1000,"output_tokens":200,"cache_creation_input_tokens":50000,"cache_read_input_tokens":0}}"#
        let parsed = TokenUsage.parse(Data(claude.utf8), provider: .anthropic)
        r.expectEqual(parsed?.usage, TokenUsage(input: 1000, output: 200, cacheWrite: 50000), "Claude usage fields")
        r.expectEqual(parsed?.model, "claude-sonnet-5-5", "Claude answering model")

        let openAI = #"{"model":"gpt-x","usage":{"prompt_tokens":1200,"completion_tokens":40,"prompt_tokens_details":{"cached_tokens":1000}}}"#
        r.expectEqual(TokenUsage.parse(Data(openAI.utf8), provider: .openAI)?.usage,
                      TokenUsage(input: 200, output: 40, cacheRead: 1000), "cached prompt tokens split out")
        let deepSeek = #"{"usage":{"prompt_tokens":500,"completion_tokens":10,"prompt_cache_hit_tokens":300}}"#
        r.expectEqual(TokenUsage.parse(Data(deepSeek.utf8), provider: .deepSeek)?.usage,
                      TokenUsage(input: 200, output: 10, cacheRead: 300), "DeepSeek cache hits")
        let gemini = #"{"modelVersion":"g","usageMetadata":{"promptTokenCount":800,"candidatesTokenCount":30,"thoughtsTokenCount":70}}"#
        r.expectEqual(TokenUsage.parse(Data(gemini.utf8), provider: .google)?.usage,
                      TokenUsage(input: 800, output: 100), "Gemini thinking billed as output")
        r.expect(TokenUsage.parse(Data("{}".utf8), provider: .anthropic) == nil, "no usage block, no record")

        // Sonnet 5.5: $2 in, $10 out, $2.50 cache write, $0.10 cache read per million.
        let sonnet = UsagePricing.cost(of: TokenUsage(input: 1_000_000, output: 100_000, cacheWrite: 1_000_000,
                                                      cacheRead: 1_000_000), model: "claude-sonnet-5-5", provider: .anthropic)
        r.expect(abs((sonnet ?? 0) - 5.6) < 1e-9, "Sonnet 5.5 cost at list prices")
        let haikuSmall = UsagePricing.cost(of: TokenUsage(input: 100_000), model: "claude-haiku-5-5", provider: .anthropic)
        let haikuLarge = UsagePricing.cost(of: TokenUsage(input: 100_001), model: "claude-haiku-5-5", provider: .anthropic)
        r.expect(abs((haikuSmall ?? 0) - 0.01) < 1e-9, "Haiku 5.5 short-prompt rate")
        r.expect(abs((haikuLarge ?? 0) - 0.0500005) < 1e-9, "Haiku 5.5 long-prompt rate")
        r.expect(UsagePricing.cost(of: TokenUsage(input: 10), model: "gpt-6.2-sol", provider: .openAI) == nil,
                 "unknown prices give no estimate, not a guess")

        // The answerer reports usage even when the reply itself can't be used.
        let passages = [Passage(id: 0, pageIndex: 0, range: NSRange(location: 0, length: 1), text: "p")]
        let unusable = #"{"model":"claude-sonnet-5-5","content":[{"type":"text","text":"not json"}],"stop_reason":"end_turn","usage":{"input_tokens":7,"output_tokens":3}}"#
        let seen = UsageBox()
        _ = try? await QuestionAnswerer(apiKey: "k", transport: StubTransport([(200, unusable, [:])]))
            .respond(to: "q", in: passages) { usage, model in seen.set(usage, model) }
        r.expectEqual(seen.value?.0, TokenUsage(input: 7, output: 3), "billed reply still reports usage")

        // Send-on-open: the real request with a one-token cap, so the cached prefix matches.
        let warmReply = #"{"model":"claude-sonnet-5-5","content":[],"stop_reason":"max_tokens","usage":{"input_tokens":5,"output_tokens":1,"cache_creation_input_tokens":40000}}"#
        let warmTransport = StubTransport([(200, warmReply, [:])])
        let warmSeen = UsageBox()
        let warmed = (try? await QuestionAnswerer(apiKey: "k", transport: warmTransport)
            .prewarm(passages) { usage, model in warmSeen.set(usage, model) }) ?? false
        r.expect(warmed, "Claude documents are sent on open")
        let sent = warmTransport.requests.first?.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let real = (try? QuestionAnswerer.requestBody(question: "(document opened)", passages: passages))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        r.expectEqual(sent?["max_tokens"] as? Int, 1, "warm-up asks for one token")
        var sentRest = sent ?? [:], realRest = real ?? [:]
        sentRest["max_tokens"] = nil; realRest["max_tokens"] = nil
        r.expect(NSDictionary(dictionary: sentRest).isEqual(to: realRest), "warm-up matches the real request otherwise (cache prefix)")
        r.expectEqual(warmSeen.value?.0.cacheWrite, 40000, "warm-up cache write is recorded as usage")
        let other = StubTransport([])
        let otherWarmed = (try? await QuestionAnswerer(provider: .openAI, apiKey: "k", transport: other).prewarm(passages)) ?? true
        r.expect(!otherWarmed && other.requestCount == 0, "other platforms send nothing on open")
    }
}

final class UsageBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: (TokenUsage, String)?
    func set(_ usage: TokenUsage, _ model: String) { lock.withLock { stored = (usage, model) } }
    var value: (TokenUsage, String)? { lock.withLock { stored } }
}
