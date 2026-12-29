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
    /// The export's media kept with it (previews, voice messages); nil
    /// for a chat added without media.
    public var media: MediaCounts?
    /// What the chat takes on this iPhone: its text and its media.
    public var storedBytes: Int64?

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
    /// Never held across a suspension point: media is made outside it.
    private static let lock = StoreLock()

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        Self.lock.lock.lock()
        defer { Self.lock.lock.unlock() }
        return try body()
    }

    private var indexURL: URL { directory.appendingPathComponent("index.json") }
    /// Each chat's media: `media/<id>/`, with `manifest.json`.
    public var mediaRoot: URL { directory.appendingPathComponent("media", isDirectory: true) }
    public func mediaFolder(_ id: UUID) -> URL { mediaRoot.appendingPathComponent(id.uuidString, isDirectory: true) }
    private var chatsURL: URL { directory.appendingPathComponent("chats", isDirectory: true) }
    private func readingURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("readings", isDirectory: true).appendingPathComponent("\(id.uuidString).json")
    }
    private func textURL(_ id: UUID) -> URL { chatsURL.appendingPathComponent("\(id.uuidString).txt") }

    /// Most recently opened or added first; empty when the index can't be read.
    public func list() -> [SavedChat] {
        (try? stored()) ?? []
    }

    /// The same, for whatever writes the index back: throws when there is one
    /// but it can't be read. Taken for empty, the next write would replace
    /// every saved chat's entry with the new one alone.
    private func stored() throws -> [SavedChat] {
        guard FileManager.default.fileExists(atPath: indexURL.path) else { return [] }
        return try Self.decoder.decode([SavedChat].self, from: Data(contentsOf: indexURL))
            .sorted { $0.recentAt > $1.recentAt }
    }

    /// Notes that a chat was opened, for the library's order.
    public func markOpened(_ id: UUID, now: Date = .now) throws {
        try locked {
            var chats = try stored()
            guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
            chats[index].openedAt = now
            try write(chats)
        }
    }

    /// Saves an export's text. The same export added twice is kept once:
    /// the existing entry is returned and moved to the top. A newer export of
    /// a saved chat updates it, so its readings and unlocks stay with it.
    @discardableResult
    public func add(text: String, title: String, now: Date = .now) throws -> SavedChat {
        try locked {
            let chat = Chat.parse(text, title: title)
            let messages = chat.participantMessages
            guard !messages.isEmpty else { throw Failure.noMessages }

            var chats = try stored()
            if let fingerprint = chat.fingerprint, let index = chats.firstIndex(where: { $0.fingerprint == fingerprint }) {
                chats[index].addedAt = now
                try write(chats)
                return chats[index]
            }

            // Starts with the same message and goes at least as far as the
            // saved one. (An export WhatsApp cut to its newest messages starts
            // later, and becomes a chat of its own.)
            if let index = chats.firstIndex(where: { isContinued($0, by: chat) }) {
                let data = Data(text.utf8)
                let old = textSize(chats[index].id)
                try data.write(to: textURL(chats[index].id), options: .atomic)
                chats[index].addedAt = now
                chats[index].messageCount = messages.count
                chats[index].participants = chat.participants
                chats[index].lastDate = messages.last?.date
                chats[index].storedBytes = (chats[index].storedBytes ?? old) - old + Int64(data.count)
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
            let data = Data(text.utf8)
            try data.write(to: textURL(saved.id), options: .atomic)
            var stored = saved
            stored.storedBytes = Int64(data.count)
            chats.append(stored)
            try write(chats)
            return stored
        }
    }

    private func isContinued(_ saved: SavedChat, by chat: Chat) -> Bool {
        let messages = chat.participantMessages
        guard saved.firstDate == messages.first?.date, let end = saved.lastDate, let last = messages.last, last.date >= end,
              messages.count >= saved.messageCount, Set(saved.participants).isSubset(of: chat.participants),
              let before = try? self.chat(saved).participantMessages.first, let first = messages.first else { return false }
        return before.author == first.author && before.message == first.message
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
            var chats = try stored()
            guard let index = chats.firstIndex(where: { $0.id == id }) else { return }
            chats[index].title = title
            try write(chats)
        }
    }

    public func delete(_ id: UUID) throws {
        try locked {
            try write(stored().filter { $0.id != id })
            try? FileManager.default.removeItem(at: textURL(id))
            try? FileManager.default.removeItem(at: mediaFolder(id))
            try? FileManager.default.removeItem(at: readingURL(id))
        }
    }

    // MARK: AI reading

    /// The chat's latest AI reading (the web's report, as JSON), if any.
    public func reading(_ id: UUID) -> String? {
        (try? Data(contentsOf: readingURL(id))).map { String(decoding: $0, as: UTF8.self) }
    }

    /// Keeps a reading, replacing the one before.
    public func saveReading(_ json: String, for id: UUID) throws {
        let url = readingURL(id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url, options: .atomic)
    }

    // MARK: Media

    /// Keeps the media of a .zip export with a saved chat: previews made by
    /// `previewer` (slow for a big export, so outside the lock, into a
    /// staging folder), then swapped in. Does nothing for an export without
    /// media, or a chat that already has its media.
    @discardableResult
    public func addMedia(
        from url: URL,
        to saved: SavedChat,
        previewer: MediaPreviewer,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> SavedChat {
        guard saved.media == nil, MediaFiles.hasMedia(url) else { return saved }
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: mediaRoot, withIntermediateDirectories: true)
        let staging = mediaRoot.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: staging) }
        let items = try await MediaFiles.extract(from: url, into: staging, previewer: previewer, progress: progress)
        try Self.encoder.encode(items).write(to: staging.appendingPathComponent("manifest.json"), options: .atomic)

        return try locked {
            var chats = try stored()
            // Deleted meanwhile: nothing to keep it for.
            guard let index = chats.firstIndex(where: { $0.id == saved.id }) else { return saved }
            let folder = mediaFolder(saved.id)
            try? fileManager.removeItem(at: folder)
            try fileManager.moveItem(at: staging, to: folder)
            chats[index].media = MediaCounts(items)
            chats[index].storedBytes = MediaFiles.size(of: folder) + textSize(saved.id)
            try write(chats)
            return chats[index]
        }
    }

    /// The chat's media list; empty without media.
    public func media(_ saved: SavedChat) -> [MediaItem] {
        guard let data = try? Data(contentsOf: mediaFolder(saved.id).appendingPathComponent("manifest.json")) else { return [] }
        return (try? Self.decoder.decode([MediaItem].self, from: data)) ?? []
    }

    /// Fills in the size of chats saved before sizes were kept.
    public func backfillSizes() throws {
        try locked {
            var chats = try stored()
            var changed = false
            for index in chats.indices where chats[index].storedBytes == nil {
                chats[index].storedBytes = textSize(chats[index].id) + MediaFiles.size(of: mediaFolder(chats[index].id))
                changed = true
            }
            if changed { try write(chats) }
        }
    }

    private func textSize(_ id: UUID) -> Int64 {
        let size = (try? textURL(id).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return Int64(size)
    }

    /// Moves everything the share extension left in the inbox into the
    /// library, media too. Files that are not chats are dropped, not retried
    /// forever; one that couldn't be saved (no room left, say) stays in the
    /// inbox for the next time. `progress(done, total)` counts the media of
    /// the export at hand.
    public func importInbox(
        _ inbox: ChatInbox,
        previewer: MediaPreviewer = PlainMediaPreviewer(),
        now: Date = .now,
        progress: (@Sendable (Int, Int) -> Void)? = nil
    ) async -> [SavedChat] {
        var added: [SavedChat] = []
        for item in inbox.pending() {
            do {
                var saved = try add(fileAt: item.file, now: now)
                if let withMedia = try? await addMedia(from: item.file, to: saved, previewer: previewer, progress: progress) {
                    saved = withMedia
                }
                added.append(saved)
            } catch where !(error is Failure || error is ChatArchive.Failure) {
                continue
            } catch {
                // Not a chat.
            }
            inbox.remove(item)
        }
        return added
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
        let base = staging.appendingPathComponent(name.isEmpty ? "WhatsApp Chat" : name)
        // An export with media is kept whole, for the app to make previews
        // of: a copy-on-write clone on the same volume, so nothing is read
        // here. Without room for it, the chat's text alone.
        if MediaFiles.hasMedia(url), (try? fileManager.copyItem(at: url, to: base.appendingPathExtension("zip"))) != nil {
            // kept
        } else {
            try Data(text.utf8).write(to: base.appendingPathExtension("txt"))
        }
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
