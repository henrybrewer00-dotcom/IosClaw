import Foundation

enum ChatExporter {
    static func exportAsText(messages: [ChatMessage]) -> String {
        messages.map { msg in
            let role = msg.role == .user ? "You" : "Claw"
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            var line = "[\(formatter.string(from: msg.timestamp))] \(role): \(msg.content)"
            if let thinking = msg.thinking, !thinking.isEmpty {
                line += "\n  (thinking: \(thinking))"
            }
            return line
        }.joined(separator: "\n\n")
    }

    static func exportAsJSON(messages: [ChatMessage]) -> String {
        let items = messages.map { msg -> [String: Any] in
            var dict: [String: Any] = [
                "role": msg.role.rawValue,
                "content": msg.content,
                "timestamp": ISO8601DateFormatter().string(from: msg.timestamp)
            ]
            if let thinking = msg.thinking {
                dict["thinking"] = thinking
            }
            return dict
        }

        guard let data = try? JSONSerialization.data(withJSONObject: items, options: .prettyPrinted),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }
}
