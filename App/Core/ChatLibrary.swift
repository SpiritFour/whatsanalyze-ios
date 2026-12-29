import ChatKit
import Foundation
import Observation
import UIKit

/// The saved chats, what is open, and moving new exports in — from the file
/// picker, "Open in", or the share extension's inbox.
@MainActor
@Observable
final class ChatLibrary {
    /// A chat opened from the library: its entry and the export's text, which
    /// the web code (analysis, Wrapped, PDF) parses itself.
    struct LoadedChat: Sendable {
        let saved: SavedChat
        /// The export as WhatsApp wrote it.
        let text: String
        /// Its kept media (previews, voice messages); empty without.
        let media: [MediaItem]

        /// The built-in sample chat, whose AI readings the website made in advance.
        var isSample: Bool {
            #if DEBUG
            // The UI tests read it as a chat of one's own (CloudAITests).
            if UserDefaults.standard.bool(forKey: "SampleIsOwnChat") { return false }
            #endif
            return text == ChatLibrary.sampleText
        }

        /// The media as the web code gets it: where the files are served
        /// (WebEmbed's scheme, `/media/<id>/`) and what each one is.
        var webMedia: [String: Any] {
            [
                "base": "\(WebEmbed.scheme)://app/media/\(saved.id.uuidString)/",
                "items": media.compactMap { item -> [String: Any]? in
                    guard let file = item.file else { return nil }
                    var entry: [String: Any] = ["name": item.name, "kind": item.kind.rawValue, "file": file]
                    if let duration = item.duration { entry["duration"] = duration }
                    return entry
                },
            ]
        }
    }

    /// An export's media being made into previews: files done of total.
    struct ImportProgress: Equatable {
        var done: Int
        var total: Int
    }

    private(set) var chats: [SavedChat] = []
    /// The navigation stack: a chat id when one is open.
    var path: [UUID] = []
    var isImporting = false
    /// Set while an export's media is read.
    var importProgress: ImportProgress?
    var importError: String?
    private var isImportingInbox = false
    /// An export with several chats: which one to add (RootView asks).
    struct Choice: Identifiable {
        let id = UUID()
        let file: String
        let chats: [WebEmbed.OfferedChat]
    }
    var choice: Choice?

    private let store = AppGroup.library
    private let inbox = AppGroup.inbox
    /// The chat open last, so going back and forth doesn't read it again.
    /// Only one: a long export's text can be tens of megabytes.
    private var lastLoaded: LoadedChat?

    init() {
        chats = store.list()
        // Sizes for chats saved before they were kept.
        if chats.contains(where: { $0.storedBytes == nil }) {
            let store = store
            Task {
                try? await Task.detached(priority: .utility) { try store.backfillSizes() }.value
                refresh()
            }
        }
    }

    func chat(id: UUID) -> SavedChat? { chats.first { $0.id == id } }

    // MARK: Adding

    /// A .zip or .txt from the file picker or "Open in", media and all;
    /// opens it when saved.
    func importFile(_ url: URL) async {
        isImporting = true
        importProgress = nil
        let background = UIApplication.shared.beginBackgroundTask(withName: "Add chat")
        defer {
            isImporting = false
            importProgress = nil
            UIApplication.shared.endBackgroundTask(background)
        }
        let store = store
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let progress = progressReporter()
            let saved = try await Task.detached(priority: .userInitiated) {
                let saved = try store.add(fileAt: url)
                // The chat is saved either way; media it can't read stays out.
                return (try? await store.addMedia(from: url, to: saved, previewer: MediaPreviews(), progress: progress)) ?? saved
            }.value
            added([saved], source: "open_in")
            open(saved.id)
        } catch {
            // Not a WhatsApp export: another messenger's, perhaps.
            if error is ChatArchive.Failure || error is ChatLibraryStore.Failure, await importOther(url) { return }
            Telemetry.chatNotAdded(error)
            importError = Self.describe(error)
        }
    }

    /// Adds another messenger's export through the website's importer; false
    /// if it isn't one either.
    private func importOther(_ url: URL) async -> Bool {
        let folder = WebEmbed.importFolder, name = url.lastPathComponent
        do {
            try await Task.detached(priority: .userInitiated) {
                try? FileManager.default.removeItem(at: folder)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: url, to: folder.appendingPathComponent(name))
            }.value
            return try await add(imported: WebEmbed.shared.importChat(name), from: name)
        } catch {
            return false
        }
    }

    /// The chat picked from an export with several.
    func choose(_ chat: WebEmbed.OfferedChat, from choice: Choice) async {
        self.choice = nil
        isImporting = true
        defer { isImporting = false }
        do {
            _ = try await add(imported: WebEmbed.shared.importChat(choice.file, pick: chat.id), from: choice.file, title: chat.title)
        } catch {
            Telemetry.chatNotAdded(error)
            importError = Self.describe(error)
        }
    }

    private func add(imported: WebEmbed.Imported, from file: String, title: String? = nil) async throws -> Bool {
        switch imported {
        case .several(let chats):
            choice = Choice(file: file, chats: chats)
        case .chat(let text, let name):
            let store = store
            let title = title ?? name ?? (file as NSString).deletingPathExtension
            let saved = try await Task.detached(priority: .userInitiated) { try store.add(text: text, title: title) }.value
            added([saved], source: "open_in")
            open(saved.id)
        }
        return true
    }

    /// Picks up what the share extension saved while the app was away,
    /// media and all. One new chat opens right away; several are just listed.
    func importInbox() async {
        let store = store, inbox = inbox
        // Coming back to the app while it runs must not import twice.
        guard !isImportingInbox, !inbox.pending().isEmpty else { return }
        isImportingInbox = true
        isImporting = true
        importProgress = nil
        let background = UIApplication.shared.beginBackgroundTask(withName: "Add chat")
        defer {
            isImportingInbox = false
            isImporting = false
            importProgress = nil
            UIApplication.shared.endBackgroundTask(background)
        }
        let progress = progressReporter()
        let added = await Task.detached(priority: .userInitiated) {
            await store.importInbox(inbox, previewer: MediaPreviews(), progress: progress)
        }.value
        if !inbox.pending().isEmpty {
            importError = String(localized: "A shared chat couldn't be saved. Check that this iPhone has room left; the chat is added the next time you open the app.")
        }
        guard !added.isEmpty else { return }
        self.added(added, source: "share_extension")
        if added.count == 1 { open(added[0].id) }
    }

    /// Lists newly saved chats, and counts them as the site does.
    private func added(_ saved: [SavedChat], source: String) {
        let known = Set(chats.map(\.id))
        refresh()
        for chat in saved {
            Telemetry.chatAdded(chat, source: source, isNew: !known.contains(chat.id), savedChats: chats.count)
        }
    }

    /// Reports media progress on the main actor, from wherever it is made.
    private func progressReporter() -> @Sendable (Int, Int) -> Void {
        { [weak self] done, total in
            Task { @MainActor in self?.importProgress = ImportProgress(done: done, total: total) }
        }
    }

    nonisolated static let sampleText = Bundle.main.url(forResource: "sample-chat", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    func addSample() async {
        guard let text = Self.sampleText else { return }
        let store = store
        if let saved = try? await Task.detached(operation: { try store.add(text: text, title: String(localized: "Emma & Leo (sample)")) }).value {
            added([saved], source: "sample")
            open(saved.id)
        }
    }

    // MARK: Managing

    func delete(_ id: UUID) {
        try? store.delete(id)
        Telemetry.log("library_forgotten", ["scope": "chat", "chat_count": 1])
        if lastLoaded?.saved.id == id { lastLoaded = nil }
        path.removeAll { $0 == id }
        refresh()
    }

    func rename(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try? store.rename(id, to: trimmed)
        refresh()
    }

    // MARK: Opening

    func open(_ id: UUID) {
        path = [id]
    }

    /// Reads a saved chat's text off the main actor, and notes it as opened
    /// (the library lists the last opened first).
    func load(_ id: UUID) async throws -> LoadedChat {
        guard let saved = chat(id: id) else { throw ChatArchive.Failure.unreadableText }
        if lastLoaded?.saved.id != id { Telemetry.chatOpened(saved) }
        let store = store
        let text: String
        if let lastLoaded, lastLoaded.saved.id == id {
            text = lastLoaded.text
        } else {
            text = try await Task.detached(priority: .userInitiated) {
                try store.text(saved)
            }.value
        }
        try? await Task.detached(priority: .utility) { try store.markOpened(id) }.value
        refresh()
        let current = chat(id: id) ?? saved
        let media = current.media == nil ? [] : await Task.detached(priority: .userInitiated) { store.media(current) }.value
        let result = LoadedChat(saved: current, text: text, media: media)
        lastLoaded = result
        return result
    }

    // MARK: What a chat keeps

    /// What the chat keeps besides its messages (`ChatMemory`), as the web
    /// code's JSON.
    func memory(_ id: UUID) -> String? { store.reading(id) }

    func saveMemory(_ json: String, for id: UUID) {
        try? store.saveReading(json, for: id)
    }

    func updateMemory(_ id: UUID, _ change: (inout ChatMemory) -> Void) {
        var memory = ChatMemory(json: memory(id))
        change(&memory)
        saveMemory(memory.json, for: id)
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
