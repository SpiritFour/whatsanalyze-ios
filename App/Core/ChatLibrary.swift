import ChatKit
import Foundation
import Observation

/// The saved chats, what is open, and moving new exports in — from the file
/// picker, "Open in", or the share extension's inbox.
@MainActor
@Observable
final class ChatLibrary {
    /// A chat opened from the library, with everything computed from it.
    struct LoadedChat: Sendable {
        let saved: SavedChat
        /// The export as WhatsApp wrote it, for the web code (PDF).
        let text: String
        let chat: Chat
        let analysis: ChatAnalysis
        let highlights: Highlights?
    }

    private(set) var chats: [SavedChat] = []
    /// The navigation stack: a chat id when one is open.
    var path: [UUID] = []
    var isImporting = false
    var importError: String?

    private let store = AppGroup.library
    private let inbox = AppGroup.inbox
    private var loaded: [UUID: LoadedChat] = [:]

    init() {
        chats = store.list()
    }

    func chat(id: UUID) -> SavedChat? { chats.first { $0.id == id } }

    // MARK: Adding

    /// A .zip or .txt from the file picker or "Open in"; opens it when saved.
    func importFile(_ url: URL) async {
        isImporting = true
        defer { isImporting = false }
        let store = store
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let saved = try await Task.detached(priority: .userInitiated) {
                try store.add(fileAt: url)
            }.value
            refresh()
            open(saved.id)
        } catch {
            importError = Self.describe(error)
        }
    }

    /// Picks up what the share extension saved while the app was away.
    /// One new chat opens right away; several are just listed.
    func importInbox() async {
        let store = store, inbox = inbox
        let added = await Task.detached(priority: .userInitiated) {
            store.importInbox(inbox)
        }.value
        guard !added.isEmpty else { return }
        refresh()
        if added.count == 1 { open(added[0].id) }
    }

    func addSample() async {
        guard let url = Bundle.main.url(forResource: "sample-chat", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let store = store
        if let saved = try? await Task.detached(operation: { try store.add(text: text, title: String(localized: "Emma & Leo (sample)")) }).value {
            refresh()
            open(saved.id)
        }
    }

    // MARK: Managing

    func delete(_ id: UUID) {
        try? store.delete(id)
        loaded[id] = nil
        path.removeAll { $0 == id }
        refresh()
    }

    func rename(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try? store.rename(id, to: trimmed)
        loaded[id] = nil
        refresh()
    }

    // MARK: Opening

    func open(_ id: UUID) {
        path = [id]
    }

    /// Parses and analyses a saved chat off the main actor; kept in memory
    /// while the app runs.
    func load(_ id: UUID) async throws -> LoadedChat {
        if let cached = loaded[id] { return cached }
        guard let saved = chat(id: id) else { throw ChatArchive.Failure.unreadableText }
        let store = store
        let result = try await Task.detached(priority: .userInitiated) {
            let text = try store.text(saved)
            let chat = Chat.parse(text, title: saved.title)
            return LoadedChat(saved: saved, text: text, chat: chat, analysis: ChatAnalysis(chat: chat), highlights: Highlights.compute(chat: chat))
        }.value
        loaded[id] = result
        return result
    }

    private func refresh() {
        chats = store.list()
    }

    nonisolated private static func describe(_ error: Error) -> String {
        switch error {
        case ChatArchive.Failure.unsupportedFile: String(localized: "Pick the .zip or .txt file WhatsApp exported.")
        case ChatArchive.Failure.noChatInArchive: String(localized: "This archive holds no WhatsApp chat.")
        case ChatArchive.Failure.unreadableText, ChatLibraryStore.Failure.noMessages:
            String(localized: "No messages found. Is this a WhatsApp export?")
        default: error.localizedDescription
        }
    }
}
