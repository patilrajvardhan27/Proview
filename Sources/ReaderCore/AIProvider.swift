import Foundation

/// The AI platforms question search can use, each with the person's own API key.
public enum AIProvider: String, CaseIterable, Sendable {
    case anthropic, openAI, google, perplexity, xAI, mistral, deepSeek

    /// How requests and responses are shaped.
    enum Style: Sendable {
        /// Anthropic Messages API.
        case messages
        /// OpenAI-style Chat Completions; `schema` is false where only JSON mode exists.
        case chatCompletions(schema: Bool)
        /// Google Gemini generateContent.
        case gemini
    }

    /// The product people know, shown in menus.
    public var title: String {
        switch self {
        case .anthropic: return "Claude"
        case .openAI: return "ChatGPT"
        case .google: return "Gemini"
        case .perplexity: return "Perplexity"
        case .xAI: return "Grok"
        case .mistral: return "Mistral"
        case .deepSeek: return "DeepSeek"
        }
    }

    /// The company the document is sent to, for messages about where it goes.
    public var company: String {
        switch self {
        case .anthropic: return "Anthropic"
        case .openAI: return "OpenAI"
        case .google: return "Google"
        case .perplexity: return "Perplexity"
        case .xAI: return "xAI"
        case .mistral: return "Mistral AI"
        case .deepSeek: return "DeepSeek"
        }
    }

    /// The model used unless the person picks another in Settings.
    public var defaultModel: String { models[0].id }

    /// Models offered in Settings, the recommended one first. Any other model name
    /// from the same platform can still be typed in as a custom model.
    public var models: [AIModel] {
        switch self {
        case .anthropic:
            return [AIModel("claude-sonnet-5-5", "Claude Sonnet 5.5", "Balanced"),
                    AIModel("claude-opus-5-5", "Claude Opus 5.5", "Most capable"),
                    AIModel("claude-fable-5-2", "Claude Fable 5.2"),
                    AIModel("claude-haiku-5-5", "Claude Haiku 5.5", "Fastest")]
        case .openAI:
            return [AIModel("gpt-6.2-sol", "GPT-6.2 Sol", "Everyday"),
                    AIModel("gpt-6.2-astra", "GPT-6.2 Astra", "Deep reasoning"),
                    AIModel("gpt-6-sol", "GPT-6 Sol"),
                    AIModel("gpt-6-luna", "GPT-6 Luna", "Fastest"),
                    AIModel("chat-latest", "ChatGPT Latest", "Model used in ChatGPT")]
        case .google:
            return [AIModel("gemini-4-argon", "Gemini 4 Argon", "Most capable"),
                    AIModel("gemini-3.8-flash", "Gemini 3.8 Flash", "Fast"),
                    AIModel("gemini-3.5-flash-lite", "Gemini 3.5 Flash-Lite", "Fastest")]
        case .perplexity:
            return [AIModel("sonar-pro", "Sonar Pro"),
                    AIModel("sonar", "Sonar", "Fastest"),
                    AIModel("sonar-reasoning-pro", "Sonar Reasoning Pro", "Deep reasoning")]
        case .xAI:
            return [AIModel("grok-4.7", "Grok 4.7"),
                    AIModel("grok-4.6", "Grok 4.6")]
        case .mistral:
            return [AIModel("mistral-large-latest", "Mistral Large", "Most capable"),
                    AIModel("mistral-medium-latest", "Mistral Medium"),
                    AIModel("mistral-small-latest", "Mistral Small", "Fastest")]
        case .deepSeek:
            return [AIModel("deepseek-chat", "DeepSeek Chat"),
                    AIModel("deepseek-reasoner", "DeepSeek Reasoner", "Deep reasoning")]
        }
    }

    /// Where keys are created.
    public var keyPage: String {
        switch self {
        case .anthropic: return "console.anthropic.com"
        case .openAI: return "platform.openai.com/api-keys"
        case .google: return "aistudio.google.com/apikey"
        case .perplexity: return "perplexity.ai/account/api"
        case .xAI: return "console.x.ai"
        case .mistral: return "console.mistral.ai/api-keys"
        case .deepSeek: return "platform.deepseek.com/api_keys"
        }
    }

    /// The provider's own guide to creating an API key, opened from Settings' info button.
    public var keyGuide: URL {
        let address: String
        switch self {
        case .anthropic: address = "https://docs.claude.com/en/api/overview"
        case .openAI: address = "https://platform.openai.com/docs/quickstart"
        case .google: address = "https://ai.google.dev/gemini-api/docs/api-key"
        case .perplexity: address = "https://docs.perplexity.ai/getting-started/quickstart"
        case .xAI: address = "https://docs.x.ai/docs/tutorial"
        case .mistral: address = "https://docs.mistral.ai/getting-started/quickstart/"
        case .deepSeek: address = "https://api-docs.deepseek.com/"
        }
        return URL(string: address) ?? URL(fileURLWithPath: "/")
    }

    public var keyPlaceholder: String {
        switch self {
        case .anthropic: return "sk-ant-…"
        case .openAI, .deepSeek: return "sk-…"
        case .google: return "AIza…"
        case .perplexity: return "pplx-…"
        case .xAI: return "xai-…"
        case .mistral: return "API key"
        }
    }

    /// The only host each provider's requests go to.
    public var host: String {
        switch self {
        case .anthropic: return "api.anthropic.com"
        case .openAI: return "api.openai.com"
        case .google: return "generativelanguage.googleapis.com"
        case .perplexity: return "api.perplexity.ai"
        case .xAI: return "api.x.ai"
        case .mistral: return "api.mistral.ai"
        case .deepSeek: return "api.deepseek.com"
        }
    }

    /// Roughly four characters a token, leaving room for the reply. Smaller-context
    /// models refuse long documents here rather than after an upload.
    public var maximumDocumentCharacters: Int {
        switch self {
        case .anthropic, .google: return 2_400_000
        case .openAI: return 1_000_000
        case .xAI: return 1_200_000
        case .perplexity, .mistral, .deepSeek: return 300_000
        }
    }

    var style: Style {
        switch self {
        case .anthropic: return .messages
        case .google: return .gemini
        case .deepSeek: return .chatCompletions(schema: false)
        case .openAI, .perplexity, .xAI, .mistral: return .chatCompletions(schema: true)
        }
    }

    func endpoint(model: String) -> URL? {
        switch self {
        case .anthropic: return URL(string: "https://api.anthropic.com/v1/messages")
        case .openAI: return URL(string: "https://api.openai.com/v1/chat/completions")
        case .perplexity: return URL(string: "https://api.perplexity.ai/chat/completions")
        case .xAI: return URL(string: "https://api.x.ai/v1/chat/completions")
        case .mistral: return URL(string: "https://api.mistral.ai/v1/chat/completions")
        case .deepSeek: return URL(string: "https://api.deepseek.com/chat/completions")
        case .google:
            // The model goes in the path, so only plain model names are accepted.
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))
            guard !model.isEmpty, model.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
            return URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")
        }
    }

    func headers(apiKey: String) -> [String: String] {
        switch self {
        case .anthropic: return ["x-api-key": apiKey]
        case .google: return ["x-goog-api-key": apiKey]
        default: return ["authorization": "Bearer \(apiKey)"]
        }
    }
}

/// A model a provider offers, as listed in Settings.
public struct AIModel: Equatable, Sendable {
    /// The name sent to the API.
    public let id: String
    /// The name people know it by.
    public let name: String
    /// A few words on when to pick it, if any.
    public let note: String?

    public init(_ id: String, _ name: String, _ note: String? = nil) {
        self.id = id
        self.name = name
        self.note = note
    }
}
