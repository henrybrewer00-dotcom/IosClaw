import Foundation

struct ModelPreset: Identifiable, Equatable {
    let id: String // HuggingFace model ID
    let displayName: String
    let sizeLabel: String
    let sizeCategory: SizeCategory

    enum SizeCategory: String {
        case small = "Small"
        case medium = "Medium"
        case large = "Large"
    }

    var isThinkingModel: Bool {
        id.lowercased().contains("thinking")
    }
}

extension ModelPreset {
    static let allPresets: [ModelPreset] = [
        ModelPreset(
            id: "mlx-community/SmolLM2-360M-Instruct-4bit",
            displayName: "SmolLM2 360M",
            sizeLabel: "~200 MB",
            sizeCategory: .small
        ),
        ModelPreset(
            id: "LiquidAI/LFM2.5-1.2B-Thinking-MLX-4bit",
            displayName: "LFM2.5 Thinking 1.2B",
            sizeLabel: "~700 MB",
            sizeCategory: .medium
        ),
        ModelPreset(
            id: "mlx-community/Qwen2.5-3B-Instruct-4bit",
            displayName: "Qwen2.5 3B",
            sizeLabel: "~1.8 GB",
            sizeCategory: .large
        ),
        ModelPreset(
            id: "mlx-community/Llama-3.2-3B-Instruct-4bit",
            displayName: "Llama 3.2 3B",
            sizeLabel: "~1.8 GB",
            sizeCategory: .large
        ),
    ]

    static let defaultModelID = "LiquidAI/LFM2.5-1.2B-Thinking-MLX-4bit"

    static func preset(for id: String) -> ModelPreset? {
        allPresets.first { $0.id == id }
    }
}
