import EventKit

struct CalendarIntegrationTool: IntegrationTool {
    let name = "Calendar"
    private let store = EKEventStore()

    func canHandle(_ input: String) -> Bool {
        let keywords = ["calendar", "event", "meeting", "schedule", "appointment"]
        let lower = input.lowercased()
        return keywords.contains { lower.contains($0) }
    }

    func execute(_ input: String) async throws -> String {
        let granted = try await requestAccess()
        guard granted else {
            return "Calendar access denied. Please enable it in Settings > Privacy > Calendars."
        }

        let lower = input.lowercased()

        if lower.contains("how many") || lower.contains("count") {
            return countEvents(for: lower)
        }

        if lower.contains("delete") || lower.contains("remove") || lower.contains("cancel") {
            return try deleteEvent(from: input)
        }

        if lower.contains("tomorrow") {
            return listEvents(for: .tomorrow)
        }

        if lower.contains("this week") || lower.contains("week") {
            return listEvents(for: .thisWeek)
        }

        if lower.contains("next week") {
            return listEvents(for: .nextWeek)
        }

        if lower.contains("today") || lower.contains("what") || lower.contains("list") || lower.contains("show") {
            return listEvents(for: .today)
        }

        if lower.contains("add") || lower.contains("create") || lower.contains("new") {
            return try await createEvent(from: input)
        }

        return listEvents(for: .today)
    }

    private func requestAccess() async throws -> Bool {
        if #available(iOS 17.0, *) {
            return try await store.requestFullAccessToEvents()
        } else {
            return try await store.requestAccess(to: .event)
        }
    }

    // MARK: - Date Ranges

    private enum DateRange {
        case today, tomorrow, thisWeek, nextWeek
    }

    private func dateRange(for range: DateRange) -> (Date, Date) {
        let cal = Calendar.current
        let now = Date()
        switch range {
        case .today:
            let start = cal.startOfDay(for: now)
            let end = cal.date(byAdding: .day, value: 1, to: start)!
            return (start, end)
        case .tomorrow:
            let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
            let start = cal.startOfDay(for: tomorrow)
            let end = cal.date(byAdding: .day, value: 1, to: start)!
            return (start, end)
        case .thisWeek:
            let start = cal.startOfDay(for: now)
            let end = cal.date(byAdding: .day, value: 7, to: start)!
            return (start, end)
        case .nextWeek:
            let start = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: now))!
            let end = cal.date(byAdding: .day, value: 7, to: start)!
            return (start, end)
        }
    }

    private func listEvents(for range: DateRange) -> String {
        let (start, end) = dateRange(for: range)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let events = store.events(matching: predicate)

        let label: String
        switch range {
        case .today: label = "today"
        case .tomorrow: label = "tomorrow"
        case .thisWeek: label = "this week"
        case .nextWeek: label = "next week"
        }

        if events.isEmpty {
            return "No events scheduled for \(label)."
        }

        let formatter = DateFormatter()
        formatter.timeStyle = .short
        if range == .thisWeek || range == .nextWeek {
            formatter.dateStyle = .short
        }

        let eventList = events.map { event in
            let time = formatter.string(from: event.startDate)
            return "- \(time): \(event.title ?? "Untitled")"
        }.joined(separator: "\n")

        return "Events for \(label) (\(events.count)):\n\(eventList)"
    }

    // MARK: - Count

    private func countEvents(for lower: String) -> String {
        let range: DateRange
        if lower.contains("tomorrow") {
            range = .tomorrow
        } else if lower.contains("week") {
            range = .thisWeek
        } else {
            range = .today
        }

        let (start, end) = dateRange(for: range)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let count = store.events(matching: predicate).count

        let label: String
        switch range {
        case .today: label = "today"
        case .tomorrow: label = "tomorrow"
        case .thisWeek: label = "this week"
        case .nextWeek: label = "next week"
        }

        return "You have \(count) event\(count == 1 ? "" : "s") \(label)."
    }

    // MARK: - Delete

    private func deleteEvent(from input: String) throws -> String {
        let query = extractTitle(from: input, stopWords: ["delete", "remove", "cancel", "event", "meeting", "calendar", "the", "my", "a", "an"])

        guard !query.isEmpty else {
            return "Please specify the event title to delete."
        }

        let startOfDay = Calendar.current.startOfDay(for: Date())
        let endOfRange = Calendar.current.date(byAdding: .month, value: 1, to: startOfDay)!
        let predicate = store.predicateForEvents(withStart: startOfDay, end: endOfRange, calendars: nil)
        let events = store.events(matching: predicate)

        let matches = events.filter { ($0.title ?? "").lowercased().contains(query.lowercased()) }

        guard let event = matches.first else {
            return "No event found matching '\(query)'."
        }

        try store.remove(event, span: .thisEvent)
        return "Deleted event: '\(event.title ?? "Untitled")'."
    }

    // MARK: - Create

    private func createEvent(from input: String) async throws -> String {
        let event = EKEvent(eventStore: store)
        event.title = extractTitle(from: input, stopWords: ["add", "create", "new", "event", "meeting", "calendar", "a", "an", "the", "to", "my"])
        if event.title?.isEmpty ?? true { event.title = "New Event" }
        event.startDate = Date().addingTimeInterval(3600)
        event.endDate = Date().addingTimeInterval(7200)
        event.calendar = store.defaultCalendarForNewEvents

        try store.save(event, span: .thisEvent)
        return "Created event '\(event.title ?? "")' for 1 hour from now."
    }

    private func extractTitle(from input: String, stopWords: [String]) -> String {
        let words = input.split(separator: " ").map(String.init)
        let filtered = words.filter { !stopWords.contains($0.lowercased()) }
        return filtered.joined(separator: " ")
    }
}
