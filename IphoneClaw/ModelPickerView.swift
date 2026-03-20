import SwiftUI

struct ModelPickerView: View {
    @Environment(ClawEngine.self) private var engine
    @State private var customModelID = ""
    @State private var showCustomField = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Preset Models") {
                    ForEach(ModelPreset.allPresets) { preset in
                        presetRow(preset)
                    }
                }

                Section("Custom Model") {
                    Toggle("Use Custom HuggingFace ID", isOn: $showCustomField)

                    if showCustomField {
                        TextField("mlx-community/ModelName-4bit", text: $customModelID)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button("Load Custom Model") {
                            guard !customModelID.isEmpty else { return }
                            Task {
                                await engine.llm.switchModel(to: customModelID)
                                dismiss()
                            }
                        }
                        .disabled(customModelID.isEmpty)
                    }
                }

                if case .downloading(let progress) = engine.llm.state {
                    Section("Download Progress") {
                        VStack(spacing: 8) {
                            ProgressView(value: progress)
                            Text("Downloading... \(Int(progress * 100))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Label {
                        Text("3B+ models require ~4 GB RAM. Performance may vary on older devices.")
                            .font(.caption)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundColor(.orange)
                    }
                }
            }
            .navigationTitle("Models")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func presetRow(_ preset: ModelPreset) -> some View {
        Button {
            Task {
                await engine.llm.switchModel(to: preset.id)
                dismiss()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.displayName)
                        .foregroundStyle(.primary)
                    HStack(spacing: 8) {
                        Text(preset.sizeLabel)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(preset.sizeCategory.rawValue)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(colorForCategory(preset.sizeCategory).opacity(0.15))
                            .foregroundStyle(colorForCategory(preset.sizeCategory))
                            .clipShape(Capsule())
                    }
                }

                Spacer()

                if engine.llm.currentModelID == preset.id {
                    Image(systemName: "checkmark")
                        .foregroundColor(.accentColor)
                }
            }
        }
    }

    private func colorForCategory(_ cat: ModelPreset.SizeCategory) -> Color {
        switch cat {
        case .small: return .green
        case .medium: return .blue
        case .large: return .orange
        }
    }
}
