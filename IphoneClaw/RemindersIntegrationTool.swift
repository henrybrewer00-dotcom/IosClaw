import EventKit

struct RemindersIntegrationTool: IntegrationTool {
    let name = "Reminders"
    private let store = EKEventStore()

    func canHandle(_ input: String) -> Bool {
        let keywords = ["reminder", "remind", "todo", "to-do", "task"]
        let lower = input.lowercased()
        return keywords.contains { lower.contains($0) }
    }

    func execute(_ input: String) async throws -> String {
        let granted = try await requestAccess()
        guard granted else {
            return "Reminders access denied. Please enable it in Settings > Privacy > Reminders."
        }

        let lower = input.lowercased()

        // Count reminders
        if lower.contains("how many") || lower.contains("count") {
            return try await countReminders()
        }

        // Complete a reminder
        if lower.contains("complete") || lower.contains("done") || lower.contains("finish") || lower.contains("mark") {
            return try await completeReminder(from: input)
        }

        // Delete a reminder
        if lower.contains("delete") || lower.contains("remove") {
            return try await deleteReminder(from: input)
        }

        // List reminders
        if lower.contains("list") || lower.contains("show") || lower.contains("what") {
            return try await listReminders()
        }

        // Create reminder
        if lower.contains("add") || lower.contains("create") || lower.contains("new") || lower.contains("remind me") {
            return try createReminder(from: input)
        }

        return try await listReminders()
    }

    private func requestAccess() async throws -> Bool {
        if #available(iOS 17.0, *) {
            return try await store.requestFullAccessToReminders()
        } else {
            return try await store.requestAccess(to: .reminder)
        }
    }

    // MARK: - List

    private func listReminders() async throws -> String {
        let reminders = try await fetchIncompleteReminders()

        if reminders.isEmpty {
            return "No pending reminders."
        }

        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short

        let list = reminders.prefix(10).map { reminder in
            var text = "- \(reminder.title ?? "Untitled")"
            if let dueDate = reminder.dueDateComponents?.date {
                text += " (due: \(formatter.string(from: dueDate)))"
            }
            return text
        }.joined(separator: "\n")

        return "Pending reminders (\(reminders.count)):\n\(list)"
    }

    // MARK: - Count

    private func countReminders() async throws -> String {
        let reminders = try await fetchIncompleteReminders()
        return "You have \(reminders.count) incomplete reminder\(reminders.count == 1 ? "" : "s")."
    }

    // MARK: - Complete

    private func completeReminder(from input: String) async throws -> String {
        let title = extractTitle(from: input, stopWords: ["complete", "done", "finish", "mark", "as", "reminder", "task", "the", "my", "a"])
        guard !title.isEmpty else {
            return "Please specify which reminder to complete."
        }

        let reminders = try await fetchIncompleteReminders()
        guard let match = reminders.first(where: { ($0.title ?? "").lowercased().contains(title.lowercased()) }) else {
            return "No reminder found matching '\(title)'."
        }

        match.isCompleted = true
        try store.save(match, commit: true)
        return "Completed reminder: '\(match.title ?? "")'."
    }

    // MARK: - Delete

    private func deleteReminder(from input: String) async throws -> String {
        let title = extractTitle(from: input, stopWords: ["delete", "remove", "reminder", "task", "the", "my", "a"])
        guard !title.isEmpty else {
            return "Please specify which reminder to delete."
        }

        let reminders = try await fetchIncompleteReminders()
        guard let match = reminders.first(where: { ($0.title ?? "").lowercased().contains(title.lowercased()) }) else {
            return "No reminder found matching '\(title)'."
        }

        try store.remove(match, commit: true)
        return "Deleted reminder: '\(match.title ?? "")'."
    }

    // MARK: - Create

    private func createReminder(from input: String) throws -> String {
        let reminder = EKReminder(eventStore: store)
        reminder.title = extractTitle(from: input, stopWords: ["add", "create", "new", "reminder", "remind", "me", "to", "a", "an", "the", "please"])
        if reminder.title?.isEmpty ?? true { reminder.title = "New Reminder" }
        reminder.calendar = store.defaultCalendarForNewReminders()

        var dueDate = DateComponents()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        dueDate = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: tomorrow)
        reminder.dueDateComponents = dueDate

        try store.save(reminder, commit: true)
        return "Created reminder: '\(reminder.title ?? "")' due tomorrow."
    }

    // MARK: - Helpers

    private func fetchIncompleteReminders() async throws -> [EKReminder] {
        let calendars = store.calendars(for: .reminder)
        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: nil,
            ending: nil,
            calendars: calendars
        )

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[EKReminder], Error>) in
            store.fetchReminders(matching: predicate) { result in
                continuation.resume(returning: result ?? [])
            }
        }
    }

    private func extractTitle(from input: String, stopWords: [String]) -> String {
        let words = input.split(separator: " ").map(String.init)
        let filtered = words.filter { !stopWords.contains($0.lowercased()) }
        return filtered.joined(separator: " ")
    }
}
