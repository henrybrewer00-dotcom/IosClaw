import SwiftUI

struct ChatListSidebar: View {
    @Environment(ClawEngine.self) private var engine

    var body: some View {
        Group {
            if let store = engine.chatStore {
                chatList(store: store)
            } else {
                ContentUnavailableView("Loading...", systemImage: "ellipsis")
            }
        }
        .navigationTitle("Chats")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard let store = engine.chatStore else { return }
                    let chat = store.createNewChat()
                    engine.newChat(chat)
                } label: {
                    Image(systemName: "square.and.pencil")
                }
            }
        }
    }

    private func chatList(store: ChatStore) -> some View {
        List(store.allChats, id: \.id, selection: Binding(
            get: { store.currentChat?.id },
            set: { newID in
                if let chat = store.allChats.first(where: { $0.id == newID }) {
                    store.selectChat(chat)
                    engine.loadChat(chat)
                }
            }
        )) { chat in
            VStack(alignment: .leading, spacing: 4) {
                Text(chat.title)
                    .font(.body)
                    .lineLimit(1)
                Text(chat.updatedAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    store.deleteChat(chat)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }
}
