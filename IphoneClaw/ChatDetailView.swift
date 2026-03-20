import SwiftUI
import UIKit

struct ChatDetailView: View {
    @Environment(ClawEngine.self) private var engine
    @AppStorage("reduce_animations") private var reduceAnimations = false
    @State private var inputText = ""
    @State private var showSettings = false
    @State private var speechRecognizer = SpeechRecognizer()
    @State private var sendScale: CGFloat = 1.0
    @State private var badgePulse = false
    @FocusState private var isInputFocused: Bool

    let chat: PersistedChat

    var body: some View {
        VStack(spacing: 0) {
            if engine.messages.isEmpty {
                emptyState
            } else {
                messageList
            }

            if speechRecognizer.isRecording {
                VoicePill(transcript: speechRecognizer.transcript)
                    .padding(.horizontal)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            inputBar
        }
        .id(chat.id)
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                modelStatusBadge
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    statsDisplay
                    Menu {
                        Button("Clear Chat", role: .destructive) {
                            engine.clearMessages()
                        }
                        Button {
                            showSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(engine: engine)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Stats Display (top right)

    private var statsDisplay: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                Image(systemName: "memorychip")
                    .font(.system(size: 9))
                Text("\(engine.gpuMemoryUsedMB)MB")
                    .font(.system(size: 10, design: .monospaced))
            }
            .foregroundStyle(.secondary)

            HStack(spacing: 2) {
                Image(systemName: "thermometer.medium")
                    .font(.system(size: 9))
                Text(String(format: "%.1f", engine.temperature))
                    .font(.system(size: 10, design: .monospaced))
            }
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Model Status Badge

    private var modelStatusBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(badgeColor)
                .frame(width: 7, height: 7)
                .scaleEffect(engine.isProcessing && !reduceAnimations ? (badgePulse ? 1.3 : 1.0) : 1.0)
                .animation(
                    engine.isProcessing && !reduceAnimations
                        ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true)
                        : .default,
                    value: badgePulse
                )
            Text(badgeText)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .onChange(of: engine.isProcessing) {
            badgePulse = engine.isProcessing
        }
    }

    private var badgeColor: Color {
        if engine.cloud.config.isEnabled { return .blue }
        if engine.llm.isReady { return .green }
        return .orange
    }

    private var badgeText: String {
        if engine.cloud.config.isEnabled { return engine.cloud.config.providerType.rawValue }
        return engine.llm.isReady ? engine.llm.currentModelName : "AI Offline"
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "cpu")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text("Claw")
                .font(.title.bold())
            Text("Private. On-device. Yours.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !engine.llm.isReady && !engine.cloud.config.isEnabled {
                Button {
                    Task { await engine.llm.loadModel() }
                } label: {
                    Label("Load AI Model", systemImage: "arrow.down.circle")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
                .padding(.top, 8)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    SuggestionChip(text: "What's on my calendar?") {
                        sendQuick("What's on my calendar today?")
                    }
                    SuggestionChip(text: "Show my reminders") {
                        sendQuick("Show my reminders")
                    }
                    SuggestionChip(text: "How many contacts?") {
                        sendQuick("How many contacts do I have?")
                    }
                    SuggestionChip(text: "Calculate 15% of 84") {
                        sendQuick("Calculate 15% of 84")
                    }
                    SuggestionChip(text: "Text John saying hi") {
                        sendQuick("Text John saying hello")
                    }
                    SuggestionChip(text: "Battery level") {
                        sendQuick("What's my battery level?")
                    }
                    SuggestionChip(text: "Notify in 5 min") {
                        sendQuick("Notify me in 5 minutes to check email")
                    }
                    SuggestionChip(text: "Device info") {
                        sendQuick("Show device info")
                    }
                }
                .padding(.horizontal)
            }
            .padding(.top, 16)

            Spacer()
        }
        .padding()
    }

    // MARK: - Message List

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(engine.messages) { message in
                        VStack(alignment: .leading, spacing: 2) {
                            MessageBubble(message: message)

                            // Response stats footer
                            if message.role == .assistant,
                               engine.showResponseStats,
                               let stats = message.stats {
                                ResponseStatsView(stats: stats)
                            }
                        }
                        .id(message.id)
                    }

                    if engine.isProcessing {
                        let filteredItems = engine.streamingThinking.isEmpty
                            ? engine.activityItems
                            : engine.activityItems.filter { item in
                                !item.text.lowercased().contains("thinking") &&
                                !item.text.lowercased().contains("composing")
                            }
                        ActivityFeed(items: filteredItems)

                        if !engine.streamingText.isEmpty || !engine.streamingThinking.isEmpty {
                            StreamingBubble(
                                text: engine.streamingText,
                                thinking: engine.streamingThinking
                            )
                        } else if engine.activityItems.isEmpty {
                            TypingIndicator()
                        }
                    }
                }
                .padding()
            }
            .onChange(of: engine.messages.count) {
                scrollToBottom(proxy)
            }
            .onChange(of: engine.streamingText) {
                scrollToBottom(proxy)
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        if let last = engine.messages.last {
            withAnimation(.easeOut(duration: 0.2)) {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    // MARK: - Input Bar

    private var inputBar: some View {
        HStack(spacing: 12) {
            if inputText.isEmpty && !engine.isProcessing {
                Button {
                    toggleRecording()
                } label: {
                    Image(systemName: speechRecognizer.isRecording ? "mic.fill" : "mic")
                        .font(.title2)
                        .foregroundStyle(speechRecognizer.isRecording ? .red : Color(.systemGray2))
                }
            }

            TextField("Ask Claw...", text: $inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .focused($isInputFocused)
                .onSubmit { sendMessage() }

            if engine.isProcessing {
                Button {
                    engine.cancelGeneration()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.red)
                }
            } else {
                Button {
                    sendMessage()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundStyle(canSend ? Color.accentColor : Color(.systemGray4))
                        .scaleEffect(sendScale)
                }
                .disabled(!canSend)
            }
        }
        .padding()
        .background(.bar)
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !engine.isProcessing
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputText = ""

        let impact = UIImpactFeedbackGenerator(style: .light)
        impact.impactOccurred()

        if !reduceAnimations {
            withAnimation(.easeIn(duration: 0.1)) { sendScale = 0.85 }
            withAnimation(.spring(duration: 0.3, bounce: 0.4).delay(0.1)) { sendScale = 1.0 }
        }

        Task { await engine.send(text) }
    }

    private func sendQuick(_ text: String) {
        Task { await engine.send(text) }
    }

    // MARK: - Voice

    private func toggleRecording() {
        if speechRecognizer.isRecording {
            speechRecognizer.stopRecording()
            let transcript = speechRecognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            if !transcript.isEmpty {
                inputText = transcript
            }
        } else {
            Task {
                let granted = await speechRecognizer.requestPermission()
                if granted {
                    speechRecognizer.startRecording()
                }
            }
        }
    }
}

// MARK: - Response Stats View

struct ResponseStatsView: View {
    let stats: GenerationStats

    var body: some View {
        HStack(spacing: 12) {
            statItem(label: "tok/s", value: String(format: "%.1f", stats.tokensPerSecond))
            statItem(label: "tokens", value: "\(stats.tokensGenerated)")
            statItem(label: "time", value: String(format: "%.1fs", stats.generateTime))
            if stats.promptTokens > 0 {
                statItem(label: "prompt", value: "\(stats.promptTokens)")
            }
        }
        .font(.system(size: 10, design: .monospaced))
        .foregroundStyle(.tertiary)
        .padding(.leading, 4)
    }

    private func statItem(label: String, value: String) -> some View {
        HStack(spacing: 2) {
            Text(label)
            Text(value)
        }
    }
}
