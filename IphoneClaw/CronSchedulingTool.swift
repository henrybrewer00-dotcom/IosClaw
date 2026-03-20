import Foundation
import UserNotifications

struct CronSchedulingTool: IntegrationTool {
    let name = "Scheduling"

    func canHandle(_ input: String) -> Bool {
        let keywords = ["schedule", "cron", "timer", "alarm", "notify", "notification", "every", "repeat"]
        let lower = input.lowercased()
        return keywords.contains { lower.contains($0) }
    }

    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()

        // List pending notifications
        if lower.contains("list") || lower.contains("show") || lower.contains("pending") || lower.contains("what") {
            return await listPending()
        }

        // Cancel notification
        if lower.contains("cancel") || lower.contains("remove") || lower.contains("delete") || lower.contains("stop") {
            return await cancelNotification(from: input)
        }

        // Schedule notification
        if lower.contains("schedule") || lower.contains("notify") || lower.contains("notification") ||
           lower.contains("remind") || lower.contains("alarm") || lower.contains("timer") {
            return try await scheduleNotification(from: input)
        }

        return "I can schedule notifications. Try 'notify me in 5 minutes to check email' or 'list pending notifications'."
    }

    // MARK: - List Pending

    private func listPending() async -> String {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()

        if pending.isEmpty {
            return "No pending notifications."
        }

        let list = pending.map { req in
            var text = "- \(req.content.body)"
            if let trigger = req.trigger as? UNTimeIntervalNotificationTrigger {
                let minutes = Int(trigger.timeInterval / 60)
                text += " (in ~\(minutes) min, repeats: \(trigger.repeats))"
            } else if let trigger = req.trigger as? UNCalendarNotificationTrigger {
                if let next = trigger.nextTriggerDate() {
                    let formatter = DateFormatter()
                    formatter.timeStyle = .short
                    text += " (at \(formatter.string(from: next)), repeats: \(trigger.repeats))"
                }
            }
            return text
        }.joined(separator: "\n")

        return "Pending notifications (\(pending.count)):\n\(list)"
    }

    // MARK: - Cancel

    private func cancelNotification(from input: String) async -> String {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()

        let keyword = extractBody(from: input, stopWords: ["cancel", "remove", "delete", "stop", "notification", "notifications", "the", "my", "a"])

        if keyword.isEmpty || keyword.lowercased() == "all" {
            center.removeAllPendingNotificationRequests()
            return "Cancelled all \(pending.count) pending notification(s)."
        }

        let matches = pending.filter { $0.content.body.lowercased().contains(keyword.lowercased()) }
        if matches.isEmpty {
            return "No pending notification found matching '\(keyword)'."
        }

        center.removePendingNotificationRequests(withIdentifiers: matches.map(\.identifier))
        return "Cancelled \(matches.count) notification(s) matching '\(keyword)'."
    }

    // MARK: - Schedule

    private func scheduleNotification(from input: String) async throws -> String {
        let center = UNUserNotificationCenter.current()
        let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])

        guard granted else {
            return "Notification permission denied. Please enable it in Settings > Notifications."
        }

        let content = UNMutableNotificationContent()
        content.title = "Claw Reminder"
        content.sound = .default

        let lower = input.lowercased()
        let isRepeating = lower.contains("every") || lower.contains("repeat") || lower.contains("recurring")

        // Parse time
        let trigger: UNNotificationTrigger

        if let minutes = parseMinutes(from: lower) {
            content.body = extractBody(from: input, stopWords: ["schedule", "notify", "notification", "me", "a", "an", "the", "in", "at", "to", "about", "for", "minutes", "minute", "min", "hours", "hour", "hr", String(minutes)])
            if content.body.isEmpty { content.body = "Scheduled reminder" }

            if isRepeating && minutes >= 60 {
                // Repeating requires calendar trigger with at least 60s
                let date = Date().addingTimeInterval(TimeInterval(minutes * 60))
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            } else {
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false)
            }

            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
            try await center.add(request)

            let timeLabel = minutes >= 60 ? "\(minutes / 60) hour\(minutes >= 120 ? "s" : "")" : "\(minutes) minute\(minutes == 1 ? "" : "s")"
            return "Scheduled notification in \(timeLabel): '\(content.body)'\(isRepeating ? " (repeating)" : "")"

        } else if let (hour, minute) = parseTimeOfDay(from: lower) {
            content.body = extractBody(from: input, stopWords: ["schedule", "notify", "notification", "me", "a", "an", "the", "in", "at", "to", "about", "for", "pm", "am", "o'clock"])
            if content.body.isEmpty { content.body = "Scheduled reminder" }

            var components = DateComponents()
            components.hour = hour
            components.minute = minute
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: isRepeating)

            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
            try await center.add(request)

            let formatter = DateFormatter()
            formatter.timeStyle = .short
            let tempCal = Calendar.current
            let date = tempCal.date(from: components) ?? Date()
            return "Scheduled notification at \(formatter.string(from: date)): '\(content.body)'\(isRepeating ? " (repeating daily)" : "")"

        } else {
            // Default: 30 minutes
            content.body = extractBody(from: input, stopWords: ["schedule", "notify", "notification", "me", "a", "an", "the", "in", "at", "to", "about", "for"])
            if content.body.isEmpty { content.body = "Scheduled reminder" }

            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1800, repeats: false)
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
            try await center.add(request)
            return "Scheduled notification in 30 minutes: '\(content.body)'"
        }
    }

    // MARK: - Time Parsing

    private func parseMinutes(from lower: String) -> Int? {
        // "in X minutes/hours"
        let minutePattern = "in\\s+(\\d+)\\s*(?:minute|min|m\\b)"
        if let regex = try? NSRegularExpression(pattern: minutePattern),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let range = Range(match.range(at: 1), in: lower),
           let value = Int(lower[range]) {
            return value
        }

        let hourPattern = "in\\s+(\\d+)\\s*(?:hour|hr|h\\b)"
        if let regex = try? NSRegularExpression(pattern: hourPattern),
           let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
           let range = Range(match.range(at: 1), in: lower),
           let value = Int(lower[range]) {
            return value * 60
        }

        return nil
    }

    private func parseTimeOfDay(from lower: String) -> (Int, Int)? {
        // "at Xpm", "at X:XX am"
        let pattern = "at\\s+(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm)?"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let hourRange = Range(match.range(at: 1), in: lower),
              var hour = Int(lower[hourRange]) else { return nil }

        var minute = 0
        if match.range(at: 2).location != NSNotFound,
           let minRange = Range(match.range(at: 2), in: lower),
           let m = Int(lower[minRange]) {
            minute = m
        }

        if match.range(at: 3).location != NSNotFound,
           let periodRange = Range(match.range(at: 3), in: lower) {
            let period = String(lower[periodRange])
            if period == "pm" && hour < 12 { hour += 12 }
            if period == "am" && hour == 12 { hour = 0 }
        }

        return (hour, minute)
    }

    private func extractBody(from input: String, stopWords: [String]) -> String {
        let words = input.split(separator: " ").map(String.init)
        let filtered = words.filter { word in
            !stopWords.contains(word.lowercased()) &&
            !word.allSatisfy({ $0.isNumber })
        }
        return filtered.joined(separator: " ")
    }
}
