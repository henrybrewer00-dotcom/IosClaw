import SwiftUI
import EventKit
import Contacts
import UserNotifications
import Speech
import AVFoundation

struct OnboardingView: View {
    @Environment(ClawEngine.self) private var engine
    @Binding var isComplete: Bool
    @State private var currentStep = 0
    @State private var modelDownloadStarted = false
    @State private var isTransitioning = false

    private let steps: [OnboardingStep] = [
        OnboardingStep(
            icon: "cpu",
            title: "Welcome to Claw",
            description: "Your private AI assistant that runs entirely on your device. No data leaves your phone.",
            buttonLabel: "Get Started",
            permission: .none
        ),
        OnboardingStep(
            icon: "calendar",
            title: "Calendar Access",
            description: "Let Claw read and create calendar events to help manage your schedule.",
            buttonLabel: "Allow Calendar",
            permission: .calendar
        ),
        OnboardingStep(
            icon: "person.crop.circle",
            title: "Contacts Access",
            description: "Search your contacts by name, phone number, or email right from chat.",
            buttonLabel: "Allow Contacts",
            permission: .contacts
        ),
        OnboardingStep(
            icon: "checklist",
            title: "Reminders Access",
            description: "View and create reminders to stay on top of your tasks.",
            buttonLabel: "Allow Reminders",
            permission: .reminders
        ),
        OnboardingStep(
            icon: "bell",
            title: "Notifications",
            description: "Receive scheduled notifications and alerts from Claw.",
            buttonLabel: "Allow Notifications",
            permission: .notifications
        ),
        OnboardingStep(
            icon: "mic",
            title: "Voice Input",
            description: "Use your voice to talk to Claw. Speech recognition runs on-device for privacy.",
            buttonLabel: "Allow Microphone",
            permission: .microphone
        ),
        OnboardingStep(
            icon: "arrow.down.circle",
            title: "Download AI Model",
            description: "LFM2.5 Thinking (~700 MB) will be downloaded to run privately on your device.",
            buttonLabel: "Download Model",
            permission: .modelDownload
        ),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ForEach(0..<steps.count, id: \.self) { index in
                    Circle()
                        .fill(index <= currentStep ? Color.accentColor : Color(.systemGray4))
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.top, 20)

            Spacer()

            let step = steps[currentStep]

            Image(systemName: step.icon)
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
                .padding(.bottom, 24)

            Text(step.title)
                .font(.title.bold())
                .padding(.bottom, 8)

            Text(step.description)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)

            if step.permission == .modelDownload && modelDownloadStarted {
                modelProgressView
                    .padding(.top, 24)
            }

            Spacer()

            if step.permission == .modelDownload && modelDownloadStarted {
                if engine.llm.state == .ready {
                    finishButton
                } else if case .error = engine.llm.state {
                    finishButton
                }
            } else {
                Button {
                    handleStep(step)
                } label: {
                    Text(step.buttonLabel)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(isTransitioning ? Color.gray : Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(isTransitioning)
                .padding(.horizontal, 24)
            }

            if step.permission != .none {
                Button("Skip") {
                    guard !isTransitioning else { return }
                    if step.permission == .modelDownload {
                        completeOnboarding()
                    } else {
                        advanceStep()
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
                .disabled(isTransitioning)
            }

            Spacer()
                .frame(height: 40)
        }
        .animation(.easeInOut(duration: 0.3), value: currentStep)
    }

    private var modelProgressView: some View {
        VStack(spacing: 12) {
            switch engine.llm.state {
            case .downloading(let progress):
                ProgressView(value: progress)
                    .padding(.horizontal, 40)
                Text("Downloading... \(Int(progress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .loading:
                ProgressView()
                Text("Loading model...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .ready:
                Image(systemName: "checkmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(.green)
                Text("Model ready!")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .error(let msg):
                Image(systemName: "exclamationmark.triangle")
                    .font(.title)
                    .foregroundStyle(.orange)
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Button("Retry") {
                    Task { await engine.llm.loadModel() }
                }
                .padding(.top, 4)
            default:
                ProgressView()
            }
        }
    }

    private var finishButton: some View {
        Button {
            completeOnboarding()
        } label: {
            Text("Start Using Claw")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.green)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .padding(.horizontal, 24)
    }

    private func handleStep(_ step: OnboardingStep) {
        guard !isTransitioning else { return }
        isTransitioning = true

        switch step.permission {
        case .none:
            advanceStep()
        case .calendar:
            Task {
                let store = EKEventStore()
                _ = try? await store.requestFullAccessToEvents()
                advanceStep()
            }
        case .contacts:
            Task {
                let store = CNContactStore()
                _ = try? await store.requestAccess(for: .contacts)
                advanceStep()
            }
        case .reminders:
            Task {
                let store = EKEventStore()
                _ = try? await store.requestFullAccessToReminders()
                advanceStep()
            }
        case .notifications:
            Task {
                let center = UNUserNotificationCenter.current()
                _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
                advanceStep()
            }
        case .microphone:
            Task {
                SFSpeechRecognizer.requestAuthorization { _ in }
                _ = await AVAudioApplication.requestRecordPermission()
                await MainActor.run { advanceStep() }
            }
        case .modelDownload:
            isTransitioning = false
            modelDownloadStarted = true
            Task { await engine.llm.loadModel() }
        }
    }

    private func advanceStep() {
        guard currentStep < steps.count - 1 else {
            completeOnboarding()
            return
        }
        currentStep += 1
        isTransitioning = false
    }

    private func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "onboarding_complete_v3")
        withAnimation {
            isComplete = true
        }
    }
}

struct OnboardingStep {
    let icon: String
    let title: String
    let description: String
    let buttonLabel: String
    let permission: Permission

    enum Permission {
        case none
        case calendar
        case contacts
        case reminders
        case notifications
        case microphone
        case modelDownload
    }
}
