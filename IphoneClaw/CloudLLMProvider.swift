import Foundation
import Observation

@Observable
final class CloudLLMProvider {
    var config: CloudProviderConfig {
        didSet { saveConfig() }
    }
    var isConnecting = false
    var lastError: String?

    private static let configKey = "cloud_provider_config"
    private static let apiKeyPrefix = "cloud_api_key_"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.configKey),
           let saved = try? JSONDecoder().decode(CloudProviderConfig.self, from: data) {
            self.config = saved
        } else {
            self.config = CloudProviderConfig()
        }
    }

    private func saveConfig() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.configKey)
        }
    }

    var apiKey: String {
        get { KeychainHelper.load(key: Self.apiKeyPrefix + config.providerType.rawValue) ?? "" }
        set { KeychainHelper.save(key: Self.apiKeyPrefix + config.providerType.rawValue, value: newValue) }
    }

    func testConnection() async -> Bool {
        isConnecting = true
        defer { isConnecting = false }
        lastError = nil

        do {
            let messages: [[String: String]] = [
                ["role": "user", "content": "Hi"]
            ]
            var collected = ""
            for await chunk in generate(messages: messages, systemPrompt: "Reply with OK") {
                collected += chunk
                if collected.count > 2 { break }
            }
            return !collected.isEmpty
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func generate(messages: [[String: String]], systemPrompt: String) -> AsyncStream<String> {
        let currentConfig = config
        let currentKey = apiKey

        return AsyncStream { continuation in
            Task {
                do {
                    if currentConfig.providerType == .anthropic {
                        try await streamAnthropic(
                            messages: messages,
                            systemPrompt: systemPrompt,
                            config: currentConfig,
                            apiKey: currentKey,
                            continuation: continuation
                        )
                    } else {
                        try await streamOpenAICompatible(
                            messages: messages,
                            systemPrompt: systemPrompt,
                            config: currentConfig,
                            apiKey: currentKey,
                            continuation: continuation
                        )
                    }
                } catch {
                    if !Task.isCancelled {
                        await MainActor.run { self.lastError = error.localizedDescription }
                    }
                }
                continuation.finish()
            }
        }
    }

    // MARK: - OpenAI-Compatible Streaming (OpenRouter, OpenAI, Custom)

    private func streamOpenAICompatible(
        messages: [[String: String]],
        systemPrompt: String,
        config: CloudProviderConfig,
        apiKey: String,
        continuation: AsyncStream<String>.Continuation
    ) async throws {
        let url = URL(string: "\(config.baseURL)/chat/completions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        var allMessages: [[String: String]] = [["role": "system", "content": systemPrompt]]
        allMessages.append(contentsOf: messages)

        let body: [String: Any] = [
            "model": config.modelName,
            "messages": allMessages,
            "stream": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let httpResponse = response as? HTTPURLResponse
            throw CloudError.httpError(httpResponse?.statusCode ?? 0)
        }

        for try await line in bytes.lines {
            if Task.isCancelled { break }

            guard line.hasPrefix("data: ") else { continue }
            let jsonString = String(line.dropFirst(6))
            if jsonString == "[DONE]" { break }

            guard let data = jsonString.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any],
                  let content = delta["content"] as? String else { continue }

            continuation.yield(content)
        }
    }

    // MARK: - Anthropic Streaming

    private func streamAnthropic(
        messages: [[String: String]],
        systemPrompt: String,
        config: CloudProviderConfig,
        apiKey: String,
        continuation: AsyncStream<String>.Continuation
    ) async throws {
        let url = URL(string: "\(config.baseURL)/messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let anthropicMessages = messages.map { msg -> [String: Any] in
            ["role": msg["role"] ?? "user", "content": msg["content"] ?? ""]
        }

        let body: [String: Any] = [
            "model": config.modelName,
            "max_tokens": 4096,
            "system": systemPrompt,
            "messages": anthropicMessages,
            "stream": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let httpResponse = response as? HTTPURLResponse
            throw CloudError.httpError(httpResponse?.statusCode ?? 0)
        }

        for try await line in bytes.lines {
            if Task.isCancelled { break }

            guard line.hasPrefix("data: ") else { continue }
            let jsonString = String(line.dropFirst(6))

            guard let data = jsonString.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            let type = json["type"] as? String
            if type == "content_block_delta",
               let delta = json["delta"] as? [String: Any],
               let text = delta["text"] as? String {
                continuation.yield(text)
            } else if type == "message_stop" {
                break
            }
        }
    }
}

enum CloudError: LocalizedError {
    case httpError(Int)

    var errorDescription: String? {
        switch self {
        case .httpError(let code): return "HTTP error \(code)"
        }
    }
}
