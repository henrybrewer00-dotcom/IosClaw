import Foundation
import Observation
import MLX
import MLXLLM
@preconcurrency import MLXLMCommon

/// Output chunk from generation, separating thinking from response text.
enum GenerationChunk {
    case thinking(String)   // Text inside <think>...</think>
    case response(String)   // Visible response text
}

struct GenerationStats {
    var tokensGenerated: Int = 0
    var tokensPerSecond: Double = 0
    var promptTokens: Int = 0
    var generateTime: TimeInterval = 0
}

@Observable
final class LLMManager {
    enum State: Equatable {
        case idle
        case downloading(progress: Double)
        case loading
        case ready
        case generating
        case error(String)
    }

    var state: State = .idle
    var downloadProgress: Double = 0
    var lastStats: GenerationStats?

    private var modelContainer: ModelContainer?
    private var isLoading = false
    private var generationTask: Task<Void, Never>?

    var currentModelID: String {
        get { UserDefaults.standard.string(forKey: "selected_model_id") ?? ModelPreset.defaultModelID }
        set { UserDefaults.standard.set(newValue, forKey: "selected_model_id") }
    }

    var currentModelName: String {
        if let preset = ModelPreset.preset(for: currentModelID) {
            return preset.displayName
        }
        // Extract last path component for custom IDs
        return currentModelID.components(separatedBy: "/").last ?? currentModelID
    }

    var isThinkingModel: Bool {
        currentModelID.lowercased().contains("thinking")
    }

    var isReady: Bool {
        if case .ready = state { return true }
        if case .generating = state { return true }
        return false
    }

    func loadModel() async {
        guard modelContainer == nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        state = .downloading(progress: 0)

        let config = ModelConfiguration(
            id: currentModelID,
            defaultPrompt: "Hello"
        )

        do {
            let container = try await LLMModelFactory.shared.loadContainer(
                configuration: config
            ) { [weak self] progress in
                Task { @MainActor in
                    self?.downloadProgress = progress.fractionCompleted
                    self?.state = .downloading(progress: progress.fractionCompleted)
                }
            }

            modelContainer = container
            state = .ready
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func switchModel(to modelID: String) async {
        unloadModel()
        currentModelID = modelID
        await loadModel()
    }

    func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        state = .ready
    }

    /// Generate with full chat message array (multi-turn). Streams GenerationChunks
    /// that separate `<think>` blocks from visible response text.
    func generate(messages: [Chat.Message], temperature: Float = 0.6) -> AsyncStream<GenerationChunk> {
        let thinkingModel = isThinkingModel
        return AsyncStream<GenerationChunk> { continuation in
            let task = Task {
                guard let container = modelContainer else {
                    continuation.finish()
                    return
                }

                await MainActor.run { state = .generating }
                let startTime = Date()

                do {
                    _ = try await container.perform { context in
                        let userInput = UserInput(chat: messages)
                        let input = try await context.processor.prepare(input: userInput)

                        let parameters = GenerateParameters(
                            maxTokens: 4096,
                            temperature: temperature,
                            topP: 0.9,
                            repetitionPenalty: 1.1
                        )

                        let stream = try MLXLMCommon.generate(
                            input: input,
                            parameters: parameters,
                            context: context
                        )

                        var rawText = ""
                        var inThinking = false
                        var thinkingDone = false
                        var tokenCount = 0

                        for await generation in stream {
                            if Task.isCancelled { break }

                            switch generation {
                            case .chunk(let text):
                                rawText += text
                                tokenCount += 1

                                if thinkingModel {
                                    // Parse thinking tags from accumulated raw text
                                    if !thinkingDone {
                                        if !inThinking && rawText.contains("<think>") {
                                            inThinking = true
                                        }
                                        if inThinking {
                                            if let endRange = rawText.range(of: "</think>") {
                                                let thinkStart = rawText.range(of: "<think>")!.upperBound
                                                let thinkText = String(rawText[thinkStart..<endRange.lowerBound])
                                                continuation.yield(.thinking(thinkText))

                                                let responseText = String(rawText[endRange.upperBound...])
                                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                                if !responseText.isEmpty {
                                                    continuation.yield(.response(responseText))
                                                }
                                                inThinking = false
                                                thinkingDone = true
                                            } else {
                                                if let thinkStart = rawText.range(of: "<think>") {
                                                    let thinkContent = String(rawText[thinkStart.upperBound...])
                                                    continuation.yield(.thinking(thinkContent))
                                                }
                                            }
                                        } else {
                                            if rawText.count > 10 {
                                                thinkingDone = true
                                                continuation.yield(.response(rawText))
                                            }
                                        }
                                    } else {
                                        if let endRange = rawText.range(of: "</think>") {
                                            let responseStart = String(rawText[endRange.upperBound...])
                                                .trimmingCharacters(in: .whitespacesAndNewlines)
                                            continuation.yield(.response(responseStart))
                                        } else {
                                            continuation.yield(.response(rawText))
                                        }
                                    }
                                } else {
                                    // Non-thinking model: all text is response
                                    continuation.yield(.response(rawText))
                                }

                            case .info(let info):
                                let elapsed = Date().timeIntervalSince(startTime)
                                let stats = GenerationStats(
                                    tokensGenerated: tokenCount,
                                    tokensPerSecond: elapsed > 0 ? Double(tokenCount) / elapsed : 0,
                                    promptTokens: info.promptTokenCount ?? 0,
                                    generateTime: elapsed
                                )
                                await MainActor.run { [stats] in
                                    self.lastStats = stats
                                }
                            case .toolCall:
                                break
                            }
                        }

                        return rawText
                    }

                    await MainActor.run { state = .ready }
                    continuation.finish()
                } catch {
                    if !Task.isCancelled {
                        await MainActor.run { state = .error(error.localizedDescription) }
                    }
                    continuation.finish()
                }
            }
            generationTask = task
        }
    }

    func unloadModel() {
        cancelGeneration()
        modelContainer = nil
        MLX.GPU.clearCache()
        state = .idle
    }
}
