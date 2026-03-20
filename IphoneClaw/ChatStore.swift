import Foundation
import Observation
import SwiftData

@Observable
final class ChatStore {
    var allChats: [PersistedChat] = []
    var currentChat: PersistedChat?

    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        fetchChats()
    }

    func fetchChats() {
        let descriptor = FetchDescriptor<PersistedChat>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        allChats = (try? modelContext.fetch(descriptor)) ?? []
    }

    func createNewChat() -> PersistedChat {
        let chat = PersistedChat()
        modelContext.insert(chat)
        try? modelContext.save()
        fetchChats()
        currentChat = chat
        return chat
    }

    func deleteChat(_ chat: PersistedChat) {
        if currentChat?.id == chat.id {
            currentChat = nil
        }
        modelContext.delete(chat)
        try? modelContext.save()
        fetchChats()
    }

    func deleteAllChats() {
        for chat in allChats {
            modelContext.delete(chat)
        }
        currentChat = nil
        try? modelContext.save()
        fetchChats()
    }

    func addMessage(role: String, content: String, thinking: String? = nil, to chat: PersistedChat) {
        let message = PersistedMessage(role: role, content: content, thinking: thinking, chat: chat)
        modelContext.insert(message)
        chat.updatedAt = Date()

        // Auto-title from first user message
        if role == "user" && chat.title == "New Chat" {
            let prefix = String(content.prefix(40))
            chat.title = content.count > 40 ? prefix + "..." : prefix
        }

        try? modelContext.save()
        fetchChats()
    }

    func loadMessages(for chat: PersistedChat) -> [ChatMessage] {
        let chatID = chat.id
        var descriptor = FetchDescriptor<PersistedMessage>(
            predicate: #Predicate { $0.chat?.id == chatID },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        descriptor.fetchLimit = 200
        let persisted = (try? modelContext.fetch(descriptor)) ?? []
        return persisted.map { $0.toChatMessage }
    }

    func selectChat(_ chat: PersistedChat) {
        currentChat = chat
    }
}
