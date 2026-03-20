import Foundation

enum CloudProviderType: String, Codable, CaseIterable, Identifiable {
    case openRouter = "OpenRouter"
    case openAI = "OpenAI"
    case anthropic = "Anthropic"
    case custom = "Custom"

    var id: String { rawValue }

    var defaultBaseURL: String {
        switch self {
        case .openRouter: return "https://openrouter.ai/api/v1"
        case .openAI: return "https://api.openai.com/v1"
        case .anthropic: return "https://api.anthropic.com/v1"
        case .custom: return ""
        }
    }

    var defaultModelName: String {
        switch self {
        case .openRouter: return "meta-llama/llama-3.1-8b-instruct:free"
        case .openAI: return "gpt-4o-mini"
        case .anthropic: return "claude-sonnet-4-20250514"
        case .custom: return ""
        }
    }

    var isOpenAICompatible: Bool {
        switch self {
        case .openRouter, .openAI, .custom: return true
        case .anthropic: return false
        }
    }
}

struct CloudProviderConfig: Codable, Equatable {
    var providerType: CloudProviderType = .openRouter
    var baseURL: String = CloudProviderType.openRouter.defaultBaseURL
    var modelName: String = CloudProviderType.openRouter.defaultModelName
    var isEnabled: Bool = false
}
