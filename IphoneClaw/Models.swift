import Foundation
import SwiftData

@Model
final class PersistedChat {
    @Attribute(.unique) var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \PersistedMessage.chat)
    var messages: [PersistedMessage]

    init(title: String = "New Chat") {
        self.id = UUID()
        self.title = title
        self.createdAt = Date()
        self.updatedAt = Date()
        self.messages = []
    }
}

@Model
final class PersistedMessage {
    @Attribute(.unique) var id: UUID
    var role: String // "user" or "assistant"
    var content: String
    var thinking: String?
    var timestamp: Date
    var chat: PersistedChat?

    init(role: String, content: String, thinking: String? = nil, chat: PersistedChat) {
        self.id = UUID()
        self.role = role
        self.content = content
        self.thinking = thinking
        self.timestamp = Date()
        self.chat = chat
    }

    var toChatMessage: ChatMessage {
        ChatMessage(
            id: id,
            role: role == "user" ? .user : .assistant,
            content: content,
            thinking: thinking,
            timestamp: timestamp
        )
    }
}
