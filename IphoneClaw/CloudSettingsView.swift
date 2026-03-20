import SwiftUI

struct CloudSettingsView: View {
    @Environment(ClawEngine.self) private var engine
    @State private var apiKeyInput = ""
    @State private var testResult: Bool?
    @State private var isTesting = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    @Bindable var cloud = engine.cloud
                    Toggle("Enable Cloud API", isOn: $cloud.config.isEnabled)
                }

                if engine.cloud.config.isEnabled {
                    Section("Provider") {
                        Picker("Provider", selection: Binding(
                            get: { engine.cloud.config.providerType },
                            set: { newType in
                                engine.cloud.config.providerType = newType
                                engine.cloud.config.baseURL = newType.defaultBaseURL
                                engine.cloud.config.modelName = newType.defaultModelName
                                apiKeyInput = engine.cloud.apiKey
                            }
                        )) {
                            ForEach(CloudProviderType.allCases) { provider in
                                Text(provider.rawValue).tag(provider)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Section("API Key") {
                        SecureField("Enter API Key", text: $apiKeyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: apiKeyInput) {
                                engine.cloud.apiKey = apiKeyInput
                            }
                    }

                    Section("Model") {
                        TextField("Model Name", text: Binding(
                            get: { engine.cloud.config.modelName },
                            set: { engine.cloud.config.modelName = $0 }
                        ))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    }

                    if engine.cloud.config.providerType == .custom {
                        Section("Base URL") {
                            TextField("https://api.example.com/v1", text: Binding(
                                get: { engine.cloud.config.baseURL },
                                set: { engine.cloud.config.baseURL = $0 }
                            ))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        }
                    }

                    Section {
                        Button {
                            testConnection()
                        } label: {
                            HStack {
                                Text("Test Connection")
                                Spacer()
                                if isTesting {
                                    ProgressView()
                                        .controlSize(.small)
                                } else if let result = testResult {
                                    Image(systemName: result ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        .foregroundColor(result ? .green : .red)
                                }
                            }
                        }
                        .disabled(apiKeyInput.isEmpty || isTesting)

                        if let error = engine.cloud.lastError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }

                    Section {
                        Label {
                            Text("Cloud mode sends messages to the selected API provider. Your data will leave the device.")
                                .font(.caption)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                                .foregroundColor(.orange)
                        }
                    }
                }
            }
            .navigationTitle("Cloud API")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                apiKeyInput = engine.cloud.apiKey
            }
        }
    }

    private func testConnection() {
        isTesting = true
        testResult = nil
        Task {
            let result = await engine.cloud.testConnection()
            isTesting = false
            testResult = result
        }
    }
}
