import Foundation

/// A chat kept on the device: what the library list shows without parsing.
public struct SavedChat: Sendable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var title: String
    public var addedAt: Date
    public var fingerprint: String?
    public var messageCount: Int
    public var participants: [String]
    public var firstDate: Date?
    public var lastDate: Date?
    /// When it was last opened; nil until it is. Optional, so an index
    /// written before this existed still reads.
    public var openedAt: Date?

    /// What the library sorts by: last opened, or added.
    public var recentAt: Date { max(openedAt ?? addedAt, addedAt) }

    /// Whether the chat's title or a participant contains `text`.
    public func matches(_ text: String) -> Bool {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return title.localizedCaseInsensitiveContains(query)
            || participants.contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// The saved chats on disk: `index.json` plus the chat text of each export
/// (`chats/<id>.txt`). Only the chat's own text is kept, never the media of an
/// export, so a library of many chats stays small.
///
/// One writer: the app. The share extension only drops files into the inbox
/// (`ChatInbox`), which the app moves in here. Changes to the index are made
/// one at a time (a file from "Open in" and the inbox can arrive together), so
/// none overwrites another's entry.
public struct ChatLibraryStore: Sendable {
    public enum Failure: Error, Equatable {
        case noMessages
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Serialises every read-modify-write of `index.json` in the process.
    /// Recursive: `importInbox` adds while holding it.
    private static let lock = StoreLock()

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        Self.lock.lock.lock()
        defer { Self.lock.lock.unlock() }
        return try body()
    }

    private var indexURL: URL { directory.appendingPathComponent("index.json") }
    private var chatsURL: URL { directory.appendingPathComponent("chats", isDirectory: true) }
    private func textURL(_ id: UUID) -> URL { chatsURL.appendingPathComponent("\(id.uuidString).txt") }

    /// Most recently opened or added first.
    public func list() -> [SavedChat] {
        guard let data = try? Data(contentsOf: indexURL),
              let chats = try? Self.decoder.decode([SavedChat].self, from: data) else { return [] }
        return chats.sorted { $0.recentAt > $1.recentAt }
    }

    /// Notes that a chat was opened, for the library's order.
    public func markOpened(_ id: UUID, now: Date = .now) throws {
        try locked {
            var chats = list()
            guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
            chats[index].openedAt = now
            try write(chats)
        }
    }

    /// Saves an export's text. The same export added twice is kept once:
    /// the existing entry is returned and moved to the top.
    @discardableResult
    public func add(text: String, title: String, now: Date = .now) throws -> SavedChat {
        try locked {
            let chat = Chat.parse(text, title: title)
            let messages = chat.participantMessages
            guard !messages.isEmpty else { throw Failure.noMessages }

            var chats = list()
            if let fingerprint = chat.fingerprint, let index = chats.firstIndex(where: { $0.fingerprint == fingerprint }) {
                chats[index].addedAt = now
                try write(chats)
                return chats[index]
            }

            let saved = SavedChat(
                id: UUID(),
                title: title,
                addedAt: now,
                fingerprint: chat.fingerprint,
                messageCount: messages.count,
                participants: chat.participants,
                firstDate: messages.first?.date,
                lastDate: messages.last?.date
            )
            try FileManager.default.createDirectory(at: chatsURL, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: textURL(saved.id), options: .atomic)
            chats.append(saved)
            try write(chats)
            return saved
        }
    }

    /// Reads an export file (.zip or .txt) and saves it.
    @discardableResult
    public func add(fileAt url: URL, now: Date = .now) throws -> SavedChat {
        try add(text: ChatArchive.readText(from: url), title: Chat.title(fromFileName: url), now: now)
    }

    /// The export's text, as WhatsApp wrote it.
    public func text(_ saved: SavedChat) throws -> String {
        String(decoding: try Data(contentsOf: textURL(saved.id)), as: UTF8.self)
    }

    public func chat(_ saved: SavedChat) throws -> Chat {
        Chat.parse(try text(saved), title: saved.title)
    }

    public func rename(_ id: UUID, to title: String) throws {
        try locked {
            var chats = list()
            guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
            chats[index].title = title
            try write(chats)
        }
    }

    public func delete(_ id: UUID) throws {
        try locked {
            try write(list().filter { $0.id != id })
            try? FileManager.default.removeItem(at: textURL(id))
        }
    }

    /// Moves everything the share extension left in the inbox into the
    /// library. Files that are not chats are dropped, not retried forever.
    public func importInbox(_ inbox: ChatInbox, now: Date = .now) -> [SavedChat] {
        locked {
            var added: [SavedChat] = []
            for item in inbox.pending() {
                if let saved = try? add(fileAt: item.file, now: now) { added.append(saved) }
                inbox.remove(item)
            }
            return added
        }
    }

    private func write(_ chats: [SavedChat]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.encoder.encode(chats).write(to: indexURL, options: .atomic)
    }

    // Dates as seconds since 2001, lossless (ISO 8601 drops the fraction).
    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()
}

private final class StoreLock: @unchecked Sendable {
    let lock = NSRecursiveLock()
}

/// Where the share extension hands exports to the app, in the App Group
/// container both can reach. Each item is a folder holding the chat's text
/// under the export's name; it appears in one atomic rename, so the app never
/// reads a half-written file.
public struct ChatInbox: Sendable {
    public struct Item: Sendable {
        public var folder: URL
        public var file: URL
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Takes the export the share sheet handed over (valid only during the
    /// call) and keeps just its chat text. Returns the chat's title.
    @discardableResult
    public func deposit(fileAt url: URL) throws -> String {
        let text = try ChatArchive.readText(from: url)
        // Cheap check that this is a WhatsApp export, without parsing it all.
        guard !WhatsAppParser.parse(String(text.prefix(4000))).isEmpty else { throw ChatArchive.Failure.unreadableText }

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let staging = directory.appendingPathComponent(".\(id)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        let name = url.deletingPathExtension().lastPathComponent
        try Data(text.utf8).write(to: staging.appendingPathComponent(name.isEmpty ? "WhatsApp Chat" : name).appendingPathExtension("txt"))
        try fileManager.moveItem(at: staging, to: directory.appendingPathComponent(id, isDirectory: true))
        return Chat.title(fromFileName: url)
    }

    public func pending() -> [Item] {
        let fileManager = FileManager.default
        let folders = (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        return folders.compactMap { folder in
            let files = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            return files.first.map { Item(folder: folder, file: $0) }
        }
    }

    public func remove(_ item: Item) {
        try? FileManager.default.removeItem(at: item.folder)
    }
}
