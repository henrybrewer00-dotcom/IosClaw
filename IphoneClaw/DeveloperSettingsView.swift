import SwiftUI
import UserNotifications
import MLX

struct DeveloperSettingsView: View {
    @Environment(ClawEngine.self) private var engine
    @AppStorage("soul_md_override") private var soulMD = ""
    @AppStorage("show_response_stats") private var showResponseStats = false
    @AppStorage("show_raw_tool_output") private var showRawToolOutput = false
    @AppStorage("agent_spawning_enabled") private var agentSpawning = false
    @AppStorage("message_reading_enabled") private var messageReading = false
    @State private var pendingNotifications: [UNNotificationRequest] = []
    @State private var showAgentWarning = false
    @State private var cronBody = ""
    @State private var cronInterval = "5"
    @State private var cronRepeating = false

    var body: some View {
        List {
            Section("Generation") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Temperature")
                        Spacer()
                        Text(String(format: "%.2f", engine.temperature))
                            .foregroundStyle(.secondary)
                            .font(.caption.monospacedDigit())
                    }
                    Slider(value: Binding(
                        get: { engine.temperature },
                        set: { engine.temperature = $0 }
                    ), in: 0...1.5, step: 0.05)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Context Window")
                        Spacer()
                        Text("\(engine.contextWindowSize) messages")
                            .foregroundStyle(.secondary)
                            .font(.caption.monospacedDigit())
                    }
                    Slider(value: Binding(
                        get: { Double(engine.contextWindowSize) },
                        set: { engine.contextWindowSize = Int($0) }
                    ), in: 1...30, step: 1)
                }
            }

            Section("Display") {
                Toggle("Show Response Stats", isOn: $showResponseStats)
                Toggle("Show Raw Tool Output", isOn: $showRawToolOutput)
            }

            Section("Experimental") {
                Toggle("Agent Spawning", isOn: $agentSpawning)
                    .onChange(of: agentSpawning) {
                        if agentSpawning { showAgentWarning = true }
                    }
                Toggle("Message Reading", isOn: $messageReading)
            }

            Section("Soul.md (System Prompt Override)") {
                TextEditor(text: $soulMD)
                    .frame(minHeight: 120)
                    .font(.system(.caption, design: .monospaced))

                if !soulMD.isEmpty {
                    Button("Reset to Default", role: .destructive) {
                        soulMD = ""
                    }
                }
            }

            Section("Pending Notifications") {
                if pendingNotifications.isEmpty {
                    Text("None")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(pendingNotifications, id: \.identifier) { req in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(req.content.body)
                                    .font(.subheadline)
                                if let trigger = req.trigger as? UNTimeIntervalNotificationTrigger {
                                    Text("In \(Int(trigger.timeInterval / 60)) min")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button("Cancel") {
                                UNUserNotificationCenter.current()
                                    .removePendingNotificationRequests(withIdentifiers: [req.identifier])
                                refreshNotifications()
                            }
                            .font(.caption)
                            .foregroundStyle(.red)
                        }
                    }
                }

                Button("Refresh") {
                    refreshNotifications()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Create Notification")
                        .font(.subheadline.bold())
                    TextField("Notification body", text: $cronBody)
                        .textFieldStyle(.roundedBorder)
                        .font(.subheadline)
                    HStack {
                        Text("In")
                        TextField("min", text: $cronInterval)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 50)
                            .keyboardType(.numberPad)
                        Text("minutes")
                        Toggle("Repeat", isOn: $cronRepeating)
                            .labelsHidden()
                        Text("Repeat")
                            .font(.caption)
                    }
                    .font(.subheadline)

                    Button("Schedule") {
                        scheduleTestNotification()
                    }
                    .disabled(cronBody.isEmpty)
                }
            }

            Section("Debug Stats") {
                if let stats = engine.llm.lastStats {
                    statRow("Tokens Generated", value: "\(stats.tokensGenerated)")
                    statRow("Tokens/sec", value: String(format: "%.1f", stats.tokensPerSecond))
                    statRow("Prompt Tokens", value: "\(stats.promptTokens)")
                    statRow("Generate Time", value: String(format: "%.1fs", stats.generateTime))
                } else {
                    Text("No generation stats yet")
                        .foregroundStyle(.secondary)
                }

                statRow("Current Model", value: engine.llm.currentModelName)
                statRow("GPU Memory", value: "\(engine.gpuMemoryUsedMB) MB")
                statRow("Temperature", value: String(format: "%.2f", engine.temperature))
                statRow("Context Window", value: "\(engine.contextWindowSize)")
            }

            Section("Export Chat") {
                ShareLink(
                    item: ChatExporter.exportAsText(messages: engine.messages),
                    subject: Text("Claw Chat Export"),
                    message: Text("Chat exported from Claw")
                ) {
                    Label("Export as Text", systemImage: "doc.text")
                }

                ShareLink(
                    item: ChatExporter.exportAsJSON(messages: engine.messages),
                    subject: Text("Claw Chat Export"),
                    message: Text("Chat exported from Claw")
                ) {
                    Label("Export as JSON", systemImage: "curlybraces")
                }
            }

            Section("Danger Zone") {
                Button("Clear GPU Cache", role: .destructive) {
                    MLX.GPU.clearCache()
                }

                Button("Reset All Developer Settings", role: .destructive) {
                    soulMD = ""
                    showResponseStats = false
                    showRawToolOutput = false
                    engine.temperature = 0.6
                    engine.contextWindowSize = 10
                }
            }
        }
        .navigationTitle("Developer")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            refreshNotifications()
        }
        .alert("Agent Spawning", isPresented: $showAgentWarning) {
            Button("I Understand") { }
            Button("Disable", role: .cancel) { agentSpawning = false }
        } message: {
            Text("This is very experimental, no guarantee to work, and is very demanding for your phone.")
        }
    }

    private func statRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .font(.caption.monospacedDigit())
        }
    }

    private func refreshNotifications() {
        Task {
            let center = UNUserNotificationCenter.current()
            pendingNotifications = await center.pendingNotificationRequests()
        }
    }

    private func scheduleTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Claw"
        content.body = cronBody
        content.sound = .default

        let interval = max(1, (Double(cronInterval) ?? 5)) * 60
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: cronRepeating)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request) { _ in
            Task { @MainActor in
                cronBody = ""
                refreshNotifications()
            }
        }
    }
}
