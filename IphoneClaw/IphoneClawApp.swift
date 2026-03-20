import SwiftUI
import SwiftData

@main
struct IphoneClawApp: App {
    @State private var engine = ClawEngine()
    @State private var themeManager = ThemeManager()
    @State private var onboardingComplete = UserDefaults.standard.bool(forKey: "onboarding_complete_v3")

    var body: some Scene {
        WindowGroup {
            if onboardingComplete {
                ContentView()
                    .environment(engine)
                    .environment(themeManager)
            } else {
                OnboardingView(isComplete: $onboardingComplete)
                    .environment(engine)
                    .environment(themeManager)
            }
        }
        .modelContainer(for: [PersistedChat.self, PersistedMessage.self])
    }
}
