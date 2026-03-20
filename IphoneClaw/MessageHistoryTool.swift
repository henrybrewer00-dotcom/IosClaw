import Foundation
import SwiftData

struct MessageHistoryTool: IntegrationTool {
    let name = "History"
    var chatStoreProvider: () -> ChatStore?

    func canHandle(_ input: String) -> Bool {
        let lower = input.lowercased()
        return lower.contains("search") || lower.contains("recent") || lower.contains("history")
    }

    func execute(_ input: String) async throws -> String {
        guard let store = chatStoreProvider() else {
            return "Chat history is not available."
        }

        let lower = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        if lower.hasPrefix("recent") {
            let countStr = lower.replacingOccurrences(of: "recent", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let count = Int(countStr) ?? 10
            return getRecentMessages(store: store, count: count)
        }

        if lower.hasPrefix("search ") {
            let query = String(lower.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
            return searchMessages(store: store, query: query)
        }

        return getRecentMessages(store: store, count: 10)
    }

    private func getRecentMessages(store: ChatStore, count: Int) -> String {
        guard let chat = store.currentChat else { return "No active chat." }
        let messages = store.loadMessages(for: chat)
        let recent = messages.suffix(min(count, messages.count))

        if recent.isEmpty { return "No messages in current chat." }

        var output = "Recent \(recent.count) messages:\n"
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short

        for msg in recent {
            let role = msg.role == .user ? "You" : "Claw"
            let time = formatter.string(from: msg.timestamp)
            let preview = String(msg.content.prefix(100))
            output += "[\(time)] \(role): \(preview)\n"
        }
        return output
    }

    private func searchMessages(store: ChatStore, query: String) -> String {
        guard let chat = store.currentChat else { return "No active chat." }
        let allMessages = store.loadMessages(for: chat)
        let matches = allMessages.filter { $0.content.lowercased().contains(query.lowercased()) }

        if matches.isEmpty { return "No messages matching \"\(query)\"." }

        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short

        var output = "Found \(matches.count) messages matching \"\(query)\":\n"
        for msg in matches.suffix(10) {
            let role = msg.role == .user ? "You" : "Claw"
            let time = formatter.string(from: msg.timestamp)
            let preview = String(msg.content.prefix(100))
            output += "[\(time)] \(role): \(preview)\n"
        }
        return output
    }
}
