import AppIntents

struct AskClawIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Claw"
    static var description: IntentDescription = "Ask Claw a question or give it a task."
    static var openAppWhenRun = true

    @Parameter(title: "Question")
    var question: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: "Claw received: \(question)")
    }
}

struct ShowBatteryIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Battery"
    static var description: IntentDescription = "Check device battery status."

    func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: "Use Claw to check battery status.")
    }
}

struct ShowEventsIntent: AppIntent {
    static var title: LocalizedStringResource = "Show Today's Events"
    static var description: IntentDescription = "List today's calendar events."
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        return .result(dialog: "Opening Claw to show today's events.")
    }
}

struct ClawShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AskClawIntent(),
            phrases: [
                "Ask \(.applicationName) a question",
                "Talk to \(.applicationName)"
            ],
            shortTitle: "Ask Claw",
            systemImageName: "cpu"
        )
        AppShortcut(
            intent: ShowEventsIntent(),
            phrases: [
                "Show today's events in \(.applicationName)"
            ],
            shortTitle: "Today's Events",
            systemImageName: "calendar"
        )
    }
}
