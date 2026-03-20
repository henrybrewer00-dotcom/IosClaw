import Foundation
import Observation
import MLX
import MLXLMCommon

@Observable
final class ClawEngine {
    var messages: [ChatMessage] = []
    var isProcessing = false
    var streamingText = ""
    var streamingThinking = ""
    var activityItems: [ActivityItem] = []
    var lastResponseStats: GenerationStats?

    let llm = LLMManager()
    let cloud = CloudLLMProvider()
    private let tools: [any IntegrationTool]

    var chatStore: ChatStore?

    // MARK: - Settings-driven

    var contextWindowSize: Int {
        get {
            let val = UserDefaults.standard.integer(forKey: "context_window_size")
            return val == 0 ? 10 : val.clamped(to: 1...30)
        }
        set { UserDefaults.standard.set(newValue, forKey: "context_window_size") }
    }

    var temperature: Double {
        get {
            let val = UserDefaults.standard.double(forKey: "llm_temperature")
            return val == 0 ? 0.6 : val
        }
        set { UserDefaults.standard.set(newValue, forKey: "llm_temperature") }
    }

    var showResponseStats: Bool {
        get { UserDefaults.standard.bool(forKey: "show_response_stats") }
        set { UserDefaults.standard.set(newValue, forKey: "show_response_stats") }
    }

    var gpuMemoryUsedMB: Int {
        Int(MLX.GPU.activeMemory / 1_048_576)
    }

    // MARK: - System Prompt

    private let defaultSystemPrompt = """
    You are Claw, a private AI assistant running entirely on iPhone.

    You have tools you can call. To use a tool, output EXACTLY this format on its own line:
    [TOOL_CALL: tool_name | argument text]

    After you output a tool call, the system will execute it and give you the result as:
    [TOOL_RESULT: result text]

    Then you MUST write your final response to the user based on that result.

    IMPORTANT RULES:
    - Only output ONE tool call per response
    - Put the tool call on its own line, do not wrap it in other text
    - After receiving a tool result, summarize it naturally — never repeat raw data
    - If no tool is needed, just respond normally
    - Keep responses short and helpful

    AVAILABLE TOOLS:
    - calendar | list today, list tomorrow, list this week, count, create [title], delete [title]
    - contacts | search [name], count, list all, search phone [number], search email [email]
    - reminders | list, count, create [title], complete [title], delete [title]
    - messages | text [name] saying [message], send [number] saying [message]
    - scheduling | notify in [time] to [message], list pending, cancel [keyword], notify at [time] to [message]
    - system | battery, device info, storage, brightness, set brightness [0-100], volume, timezone, locale, ip address
    - url | search [query], open [url]
    - flashlight | on, off, toggle
    - clipboard | read, copy [text]
    - calculator | [math expression]
    - app | open [app name]

    Examples:
    User: "What's on my calendar today?"
    Assistant: [TOOL_CALL: calendar | list today]

    User: "How many contacts do I have?"
    Assistant: [TOOL_CALL: contacts | count]

    User: "Text Sarah saying I'll be late"
    Assistant: [TOOL_CALL: messages | text Sarah saying I'll be late]

    User: "Remind me to call the dentist"
    Assistant: [TOOL_CALL: reminders | create call the dentist]

    User: "Set a timer for 5 minutes to check the oven"
    Assistant: [TOOL_CALL: scheduling | notify in 5 minutes to check the oven]

    User: "What's my battery level?"
    Assistant: [TOOL_CALL: system | battery]

    User: "What is 15% of 84?"
    Assistant: [TOOL_CALL: calculator | 0.15 * 84]

    User: "Hello!"
    Assistant: Hey! How can I help you today?
    """

    var effectiveSystemPrompt: String {
        if let override = UserDefaults.standard.string(forKey: "soul_md_override"),
           !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return override
        }

        var prompt = defaultSystemPrompt

        if messageReadingEnabled {
            prompt += "\n    - history | search [query], recent [count]"
        }

        if agentSpawningEnabled {
            prompt += """

            \nAGENT SPAWNING (experimental):
            For complex questions that benefit from breaking into sub-tasks, you can spawn a sub-agent:
            [SPAWN_AGENT: your sub-question here]
            The system will run a separate AI generation for the sub-question and return the result as:
            [AGENT_RESULT: answer]
            Use this sparingly — only when the question genuinely needs decomposition.
            """
        }

        return prompt
    }

    // MARK: - Tool Registry

    private var toolMap: [String: any IntegrationTool] = [:]

    private var agentSpawningEnabled: Bool {
        UserDefaults.standard.bool(forKey: "agent_spawning_enabled")
    }

    private var messageReadingEnabled: Bool {
        UserDefaults.standard.bool(forKey: "message_reading_enabled")
    }

    init() {
        let allTools: [any IntegrationTool] = [
            CalendarIntegrationTool(),
            ContactsIntegrationTool(),
            RemindersIntegrationTool(),
            MessagesIntegrationTool(),
            CronSchedulingTool(),
            SystemIntegrationTool(),
            URLTool(),
            FlashlightTool(),
            ClipboardTool(),
            CalculatorTool(),
            AppLaunchTool()
        ]
        self.tools = allTools

        // Map lowercase names for tool dispatch
        toolMap["calendar"] = allTools[0]
        toolMap["contacts"] = allTools[1]
        toolMap["reminders"] = allTools[2]
        toolMap["messages"] = allTools[3]
        toolMap["scheduling"] = allTools[4]
        toolMap["system"] = allTools[5]
        toolMap["url"] = allTools[6]
        toolMap["flashlight"] = allTools[7]
        toolMap["clipboard"] = allTools[8]
        toolMap["calculator"] = allTools[9]
        toolMap["app"] = allTools[10]

        // History tool — lazy provider since chatStore is nil at init
        let historyTool = MessageHistoryTool(chatStoreProvider: { [weak self] in self?.chatStore })
        toolMap["history"] = historyTool
    }

    func attach(store: ChatStore) {
        self.chatStore = store
    }

    func loadChat(_ chat: PersistedChat) {
        guard let store = chatStore else { return }
        store.selectChat(chat)
        withObservationTracking {
            _ = messages
        } onChange: {}
        messages = store.loadMessages(for: chat)
    }

    func newChat(_ chat: PersistedChat) {
        guard let store = chatStore else { return }
        store.selectChat(chat)
        messages = []
    }

    func cancelGeneration() {
        llm.cancelGeneration()

        let partial = streamingText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !partial.isEmpty {
            let thinking = streamingThinking.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = stripToolCalls(from: partial)
            if !cleaned.isEmpty {
                let msg = ChatMessage(role: .assistant, content: cleaned, thinking: thinking.isEmpty ? nil : thinking)
                messages.append(msg)
                persistMessage(role: "assistant", content: cleaned, thinking: thinking.isEmpty ? nil : thinking)
            }
        }

        streamingText = ""
        streamingThinking = ""
        isProcessing = false
        activityItems = []
    }

    // MARK: - Send (Agentic Tool Loop)

    func send(_ text: String) async {
        let userMessage = ChatMessage(role: .user, content: text)
        messages.append(userMessage)
        persistMessage(role: "user", content: text)

        isProcessing = true
        streamingText = ""
        streamingThinking = ""
        activityItems = []
        lastResponseStats = nil

        defer {
            isProcessing = false
            activityItems = []
        }

        if cloud.config.isEnabled {
            await generateCloudAgentic(text: text)
        } else if llm.isReady {
            await generateLocalAgentic(text: text)
        } else {
            let fallback = "I need a model loaded to help you. Please load a model in Settings, or enable Cloud API."
            messages.append(ChatMessage(role: .assistant, content: fallback))
            persistMessage(role: "assistant", content: fallback)
        }

        streamingText = ""
        streamingThinking = ""
    }

    // MARK: - Local Agentic Generation

    private func generateLocalAgentic(text: String) async {
        let maxToolRounds = 3
        var extraMessages: [(role: String, content: String)] = []

        for round in 0..<maxToolRounds {
            addActivity(icon: "brain", text: round == 0 ? "Thinking..." : "Processing tool result...", style: .working)

            // Build message array
            var chatMessages: [Chat.Message] = [.system(effectiveSystemPrompt)]

            let history = messages.dropLast()
            for msg in history.suffix(contextWindowSize) {
                switch msg.role {
                case .user: chatMessages.append(.user(msg.content))
                case .assistant: chatMessages.append(.assistant(msg.content))
                }
            }

            // Current user message
            chatMessages.append(.user(text))

            // Any tool round messages
            for extra in extraMessages {
                if extra.role == "assistant" {
                    chatMessages.append(.assistant(extra.content))
                } else {
                    chatMessages.append(.user(extra.content))
                }
            }

            // Generate
            var responseText = ""
            var thinkingText = ""

            for await chunk in llm.generate(messages: chatMessages, temperature: Float(temperature)) {
                switch chunk {
                case .thinking(let t):
                    thinkingText = t
                    streamingThinking = t
                case .response(let r):
                    responseText = r
                    // Show cleaned text while streaming (hide tool call syntax)
                    streamingText = stripToolCalls(from: r)
                }
            }

            // Capture stats
            lastResponseStats = llm.lastStats

            let response = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
            let thinking = thinkingText.trimmingCharacters(in: .whitespacesAndNewlines)

            // Check if LLM wants to call a tool
            if let toolCall = parseToolCall(from: response) {
                // Execute the tool
                let toolResult = await executeToolCall(toolCall)

                // Add to extra context for next round
                extraMessages.append((role: "assistant", content: response))
                extraMessages.append((role: "user", content: "[TOOL_RESULT: \(toolResult)]"))

                streamingText = ""
                streamingThinking = ""
                continue
            }

            // Check for agent spawn
            if agentSpawningEnabled, let spawnQuestion = parseAgentSpawn(from: response) {
                addActivity(icon: "person.2", text: "Spawning sub-agent...", style: .working)
                let agentResult = await runSubAgent(spawnQuestion)

                extraMessages.append((role: "assistant", content: response))
                extraMessages.append((role: "user", content: "[AGENT_RESULT: \(agentResult)]"))

                streamingText = ""
                streamingThinking = ""
                continue
            }

            // No tool call — this is the final response
            let cleaned = stripToolCalls(from: response)
            if !cleaned.isEmpty {
                messages.append(ChatMessage(
                    role: .assistant,
                    content: cleaned,
                    thinking: thinking.isEmpty ? nil : thinking,
                    stats: lastResponseStats
                ))
                persistMessage(role: "assistant", content: cleaned, thinking: thinking.isEmpty ? nil : thinking)
            }
            return
        }

        // If we exhausted tool rounds, take whatever we have
        let fallback = "I tried to process your request but ran into issues. Could you rephrase?"
        messages.append(ChatMessage(role: .assistant, content: fallback))
        persistMessage(role: "assistant", content: fallback)
    }

    // MARK: - Cloud Agentic Generation

    private func generateCloudAgentic(text: String) async {
        let maxToolRounds = 3
        var extraMessages: [[String: String]] = []

        for round in 0..<maxToolRounds {
            addActivity(icon: "cloud", text: round == 0 ? "Sending to cloud..." : "Processing tool result...", style: .working)

            var apiMessages: [[String: String]] = []

            let history = messages.dropLast()
            for msg in history.suffix(contextWindowSize) {
                apiMessages.append(["role": msg.role.rawValue, "content": msg.content])
            }

            apiMessages.append(["role": "user", "content": text])
            apiMessages.append(contentsOf: extraMessages)

            var responseText = ""
            for await chunk in cloud.generate(messages: apiMessages, systemPrompt: effectiveSystemPrompt) {
                responseText += chunk
                streamingText = stripToolCalls(from: responseText)
            }

            let response = responseText.trimmingCharacters(in: .whitespacesAndNewlines)

            if let toolCall = parseToolCall(from: response) {
                let toolResult = await executeToolCall(toolCall)
                extraMessages.append(["role": "assistant", "content": response])
                extraMessages.append(["role": "user", "content": "[TOOL_RESULT: \(toolResult)]"])
                streamingText = ""
                continue
            }

            if agentSpawningEnabled, let spawnQuestion = parseAgentSpawn(from: response) {
                addActivity(icon: "person.2", text: "Spawning sub-agent...", style: .working)
                let agentResult = await runSubAgent(spawnQuestion)
                extraMessages.append(["role": "assistant", "content": response])
                extraMessages.append(["role": "user", "content": "[AGENT_RESULT: \(agentResult)]"])
                streamingText = ""
                continue
            }

            let cleaned = stripToolCalls(from: response)
            if !cleaned.isEmpty {
                messages.append(ChatMessage(role: .assistant, content: cleaned))
                persistMessage(role: "assistant", content: cleaned)
            }
            return
        }

        let fallback = "I tried to process your request but ran into issues. Could you rephrase?"
        messages.append(ChatMessage(role: .assistant, content: fallback))
        persistMessage(role: "assistant", content: fallback)
    }

    // MARK: - Tool Call Parsing

    private struct ToolCall {
        let toolName: String
        let argument: String
    }

    private func parseToolCall(from response: String) -> ToolCall? {
        // Match [TOOL_CALL: name | args]
        let pattern = "\\[TOOL_CALL:\\s*([a-zA-Z_]+)\\s*\\|\\s*(.+?)\\]"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: response, range: NSRange(response.startIndex..., in: response)),
              let nameRange = Range(match.range(at: 1), in: response),
              let argsRange = Range(match.range(at: 2), in: response) else {
            return nil
        }

        let name = String(response[nameRange]).trimmingCharacters(in: .whitespaces).lowercased()
        let args = String(response[argsRange]).trimmingCharacters(in: .whitespaces)
        return ToolCall(toolName: name, argument: args)
    }

    private func parseAgentSpawn(from response: String) -> String? {
        let pattern = "\\[SPAWN_AGENT:\\s*(.+?)\\]"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: response, range: NSRange(response.startIndex..., in: response)),
              let questionRange = Range(match.range(at: 1), in: response) else {
            return nil
        }
        return String(response[questionRange]).trimmingCharacters(in: .whitespaces)
    }

    private func runSubAgent(_ question: String) async -> String {
        let subPrompt = "You are a helpful AI sub-agent. Answer this question concisely:\n\(question)"
        var result = ""

        if cloud.config.isEnabled {
            let messages = [["role": "user", "content": question]]
            for await chunk in cloud.generate(messages: messages, systemPrompt: subPrompt) {
                result += chunk
            }
        } else if llm.isReady {
            let chatMessages: [Chat.Message] = [
                .system(subPrompt),
                .user(question)
            ]
            for await chunk in llm.generate(messages: chatMessages, temperature: Float(temperature)) {
                switch chunk {
                case .thinking: break
                case .response(let r): result = r
                }
            }
        } else {
            return "Sub-agent unavailable — no model loaded."
        }

        return stripToolCalls(from: result)
    }

    private func stripToolCalls(from text: String) -> String {
        var result = text
        let patterns = [
            "\\[TOOL_CALL:\\s*[^\\]]+\\]",
            "\\[TOOL_RESULT:\\s*[^\\]]*\\]",
            "\\[SPAWN_AGENT:\\s*[^\\]]+\\]",
            "\\[AGENT_RESULT:\\s*[^\\]]*\\]"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "")
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Tool Execution

    private func executeToolCall(_ call: ToolCall) async -> String {
        guard let tool = toolMap[call.toolName] else {
            return "Unknown tool: \(call.toolName)"
        }

        let activity = ActivityItem(
            icon: iconForTool(tool.name),
            text: "Running \(tool.name)...",
            style: .working
        )
        activityItems.append(activity)

        do {
            let result = try await tool.execute(call.argument)

            activityItems.removeAll { $0.id == activity.id }
            activityItems.append(ActivityItem(
                icon: "checkmark.circle",
                text: "\(tool.name) done",
                style: .success
            ))

            return result
        } catch {
            activityItems.removeAll { $0.id == activity.id }
            return "Error from \(tool.name): \(error.localizedDescription)"
        }
    }

    func clearMessages() {
        messages.removeAll()
    }

    // MARK: - Persistence

    private func persistMessage(role: String, content: String, thinking: String? = nil) {
        guard let store = chatStore, let chat = store.currentChat else { return }
        store.addMessage(role: role, content: content, thinking: thinking, to: chat)
    }

    // MARK: - Activity Helpers

    private func addActivity(icon: String, text: String, style: ActivityItem.Style) {
        activityItems.append(ActivityItem(icon: icon, text: text, style: style))
    }

    private func iconForTool(_ name: String) -> String {
        switch name {
        case "Calendar": return "calendar"
        case "Contacts": return "person.crop.circle"
        case "Reminders": return "checklist"
        case "Messages": return "message"
        case "Scheduling": return "bell"
        case "System": return "gearshape"
        case "URL": return "globe"
        case "Flashlight": return "flashlight.on.fill"
        case "Clipboard": return "doc.on.clipboard"
        case "Calculator": return "equal.circle"
        case "AppLaunch": return "app"
        default: return "sparkles"
        }
    }
}

// MARK: - ChatMessage

struct ChatMessage: Identifiable, Equatable {
    let id: UUID
    let role: Role
    let content: String
    var thinking: String?
    var stats: GenerationStats?
    let timestamp: Date

    enum Role: String {
        case user
        case assistant
    }

    init(id: UUID = UUID(), role: Role, content: String, thinking: String? = nil, stats: GenerationStats? = nil, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.thinking = thinking
        self.stats = stats
        self.timestamp = timestamp
    }

    static func == (lhs: ChatMessage, rhs: ChatMessage) -> Bool {
        lhs.id == rhs.id && lhs.content == rhs.content
    }
}

// MARK: - IntegrationTool Protocol

protocol IntegrationTool {
    var name: String { get }
    func canHandle(_ input: String) -> Bool
    func execute(_ input: String) async throws -> String
}

// MARK: - Helpers

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
