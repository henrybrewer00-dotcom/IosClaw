import SwiftUI
import SwiftData
import EventKit
import Contacts
import UserNotifications
import AVFoundation
import Speech

struct ContentView: View {
    @Environment(ClawEngine.self) private var engine
    @Environment(\.modelContext) private var modelContext
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            ChatListSidebar()
        } detail: {
            if let chat = engine.chatStore?.currentChat {
                ChatDetailView(chat: chat)
            } else {
                emptyStateView
            }
        }
        .onAppear {
            setupStoreIfNeeded()
        }
    }

    private var emptyStateView: some View {
        NavigationStack {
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
                Spacer()
            }
            .navigationTitle("Claw")
        }
    }

    private func setupStoreIfNeeded() {
        guard engine.chatStore == nil else { return }
        let store = ChatStore(modelContext: modelContext)
        engine.attach(store: store)

        if let first = store.allChats.first {
            engine.loadChat(first)
        } else {
            let chat = store.createNewChat()
            engine.newChat(chat)
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: ChatMessage
    @Environment(ThemeManager.self) private var themeManager
    @AppStorage("reduce_animations") private var reduceAnimations = false
    @State private var showThinking = false
    @State private var appeared = false

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 48) }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
                // Collapsible thinking section for assistant messages
                if let thinking = message.thinking, !thinking.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showThinking.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "brain")
                                .font(.caption2)
                            Text("Thought process")
                                .font(.caption2)
                            Image(systemName: showThinking ? "chevron.up" : "chevron.down")
                                .font(.caption2)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color(.systemGray6))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    if showThinking {
                        Text(thinking)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                // Message content
                if message.role == .assistant {
                    MarkdownMessageView(content: message.content)
                        .font(.system(.body, design: themeManager.currentTheme.fontDesign))
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                } else {
                    Text(message.content)
                        .font(.system(.body, design: themeManager.currentTheme.fontDesign))
                        .padding(12)
                        .background(themeManager.currentTheme.userBubbleColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: themeManager.currentTheme.bubbleRadius))
                }

                Text(message.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if message.role == .assistant { Spacer(minLength: 48) }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .onAppear {
            if reduceAnimations {
                appeared = true
            } else {
                withAnimation(.spring(duration: 0.4, bounce: 0.2)) {
                    appeared = true
                }
            }
        }
    }
}

// MARK: - Streaming Bubble

struct StreamingBubble: View {
    let text: String
    let thinking: String
    @State private var cursorVisible = true
    @State private var showThinking = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                // Thinking indicator
                if !thinking.isEmpty {
                    if text.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "brain")
                                .font(.caption2)
                            Text("Thinking...")
                                .font(.caption2)
                            ProgressView()
                                .controlSize(.mini)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color(.systemGray6))
                        .clipShape(Capsule())
                    } else {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showThinking.toggle()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "brain")
                                    .font(.caption2)
                                Text("Thought process")
                                    .font(.caption2)
                                Image(systemName: showThinking ? "chevron.up" : "chevron.down")
                                    .font(.caption2)
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color(.systemGray6))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        if showThinking {
                            Text(thinking)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.systemGray6))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                // Response text with cursor
                if !text.isEmpty {
                    HStack(spacing: 0) {
                        MarkdownMessageView(content: text)
                        Text("|")
                            .opacity(cursorVisible ? 1 : 0)
                            .animation(.easeInOut(duration: 0.5).repeatForever(), value: cursorVisible)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Spacer(minLength: 48)
        }
        .onAppear { cursorVisible.toggle() }
    }
}

// MARK: - Suggestion Chip

struct SuggestionChip: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(.systemGray6))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Settings Sheet

struct SettingsSheet: View {
    let engine: ClawEngine
    @Environment(\.dismiss) private var dismiss
    @AppStorage("developer_mode") private var developerMode = false
    @AppStorage("reduce_animations") private var reduceAnimations = false
    @State private var aboutTapCount = 0
    @State private var showModelPicker = false
    @State private var showCloudSettings = false
    @State private var permissionStatuses: [String: Bool] = [:]

    var body: some View {
        NavigationStack {
            List {
                Section("AI Model") {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(statusText)
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("Current Model")
                        Spacer()
                        Text(engine.llm.currentModelName)
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }

                    Button("Switch Model") {
                        showModelPicker = true
                    }

                    if !engine.llm.isReady {
                        Button("Load Model") {
                            Task { await engine.llm.loadModel() }
                        }
                    } else {
                        Button("Unload Model", role: .destructive) {
                            engine.llm.unloadModel()
                        }
                    }
                }

                Section("Cloud API") {
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(engine.cloud.config.isEnabled ? "Enabled (\(engine.cloud.config.providerType.rawValue))" : "Disabled")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }

                    Button("Configure Cloud API") {
                        showCloudSettings = true
                    }
                }

                Section("Appearance") {
                    Toggle("Reduce Animations", isOn: $reduceAnimations)
                    NavigationLink("Theme") {
                        ThemePreviewView()
                    }
                }

                Section("Capabilities") {
                    permissionRow(icon: "calendar", name: "Calendar", key: "calendar")
                    permissionRow(icon: "person.crop.circle", name: "Contacts", key: "contacts")
                    permissionRow(icon: "checklist", name: "Reminders", key: "reminders")
                    permissionRow(icon: "bell", name: "Notifications", key: "notifications")
                    permissionRow(icon: "mic", name: "Microphone", key: "microphone")
                    permissionRow(icon: "waveform", name: "Speech Recognition", key: "speech")
                    capabilityRow(icon: "message", name: "Messages")
                    capabilityRow(icon: "gearshape", name: "System Info")
                    capabilityRow(icon: "globe", name: "Web Search")
                    capabilityRow(icon: "flashlight.on.fill", name: "Flashlight")
                    capabilityRow(icon: "doc.on.clipboard", name: "Clipboard")
                    capabilityRow(icon: "equal.circle", name: "Calculator")
                    capabilityRow(icon: "app", name: "App Launcher")
                }

                Section("Privacy") {
                    Label("All processing happens on-device", systemImage: "lock.shield")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Label("No data leaves your iPhone", systemImage: "iphone")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if engine.cloud.config.isEnabled {
                        Label("Cloud mode is active — data is sent to API provider", systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                }

                Section("Data") {
                    Button("Delete All Chats", role: .destructive) {
                        engine.chatStore?.deleteAllChats()
                        engine.messages.removeAll()
                        if let store = engine.chatStore {
                            let chat = store.createNewChat()
                            engine.newChat(chat)
                        }
                    }
                }

                if developerMode {
                    Section("Developer") {
                        NavigationLink("Developer Settings") {
                            DeveloperSettingsView()
                        }
                    }
                }

                Section {
                    HStack {
                        Text("Model")
                        Spacer()
                        Text(engine.llm.currentModelName)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Inference")
                        Spacer()
                        Text(engine.cloud.config.isEnabled ? "Cloud" : "On-Device (MLX)")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("About")
                        .onTapGesture {
                            aboutTapCount += 1
                            if aboutTapCount >= 5 {
                                developerMode.toggle()
                                aboutTapCount = 0
                            }
                        }
                }

                Section {
                    Toggle("Developer Mode", isOn: $developerMode)
                }
            }
            .onAppear { refreshPermissions() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showModelPicker) {
                ModelPickerView()
            }
            .sheet(isPresented: $showCloudSettings) {
                CloudSettingsView()
            }
        }
    }

    private func capabilityRow(icon: String, name: String) -> some View {
        Label(name, systemImage: icon)
            .font(.subheadline)
    }

    private func permissionRow(icon: String, name: String, key: String) -> some View {
        let granted = permissionStatuses[key] ?? false
        return Button {
            if !granted {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
        } label: {
            HStack {
                Label(name, systemImage: icon)
                    .font(.subheadline)
                Spacer()
                Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(granted ? .green : .orange)
                    .font(.subheadline)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func refreshPermissions() {
        // Calendar
        let calStatus = EKEventStore.authorizationStatus(for: .event)
        permissionStatuses["calendar"] = calStatus == .fullAccess || calStatus == .authorized

        // Contacts
        let cnStatus = CNContactStore.authorizationStatus(for: .contacts)
        permissionStatuses["contacts"] = cnStatus == .authorized

        // Reminders
        let remStatus = EKEventStore.authorizationStatus(for: .reminder)
        permissionStatuses["reminders"] = remStatus == .fullAccess || remStatus == .authorized

        // Microphone
        permissionStatuses["microphone"] = AVAudioApplication.shared.recordPermission == .granted

        // Speech
        permissionStatuses["speech"] = SFSpeechRecognizer.authorizationStatus() == .authorized

        // Notifications
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            await MainActor.run {
                permissionStatuses["notifications"] = settings.authorizationStatus == .authorized
            }
        }
    }

    private var statusText: String {
        switch engine.llm.state {
        case .idle: return "Not loaded"
        case .downloading(let p): return "Downloading \(Int(p * 100))%"
        case .loading: return "Loading..."
        case .ready: return "Ready"
        case .generating: return "Generating..."
        case .error(let e): return "Error: \(e)"
        }
    }
}
