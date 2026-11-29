import Foundation

/// A parsed export: every message, with WhatsApp's notices told apart.
public struct Chat: Sendable, Hashable, Codable {
    public static let systemAuthor = "System"

    /// Every line, notices relabelled to `systemAuthor` as the web app does
    /// right after parsing (`markSystemMessages`).
    public var messages: [ChatMessage]
    public var title: String

    public init(messages: [ChatMessage], title: String) {
        self.messages = messages.map { message in
            var message = message
            if message.author == nil || Patterns.isEncryptionNotice(message.message) {
                message.author = Chat.systemAuthor
            }
            return message
        }
        self.title = title
    }

    public static func parse(_ text: String, title: String) -> Chat {
        Chat(messages: WhatsAppParser.parse(text), title: title)
    }

    public static func load(from url: URL) throws -> Chat {
        parse(try ChatArchive.readText(from: url), title: title(fromFileName: url))
    }

    /// "WhatsApp Chat - Anna.zip" → "Anna"; the export names the chat.
    public static func title(fromFileName url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        for prefix in ["WhatsApp Chat - ", "WhatsApp Chat with ", "WhatsApp-Chat mit ", "Chat de WhatsApp con ", "Discussion WhatsApp avec ", "Chat WhatsApp con ", "Conversa do WhatsApp com "] where name.hasPrefix(prefix) {
            return String(name.dropFirst(prefix.count))
        }
        return name.isEmpty ? "WhatsApp Chat" : name
    }

    /// What people wrote: no notices.
    public var participantMessages: [ChatMessage] {
        messages.filter { $0.author != Chat.systemAuthor }
    }

    /// Everyone who wrote, most messages first.
    public var participants: [String] {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for message in participantMessages {
            guard let author = message.author else { continue }
            if counts[author] == nil { order.append(author) }
            counts[author, default: 0] += 1
        }
        return order.sorted { counts[$0]! > counts[$1]! }
    }

    /// Identifies the chat a one-time purchase was made for: re-importing the
    /// same export gives the same value. Port of `utils/chatFingerprint.ts`
    /// (djb2 over the same seed), so it matches the web's value for messages
    /// whose text is plain BMP.
    public var fingerprint: String? {
        let list = participantMessages
        guard let first = list.first, let last = list.last else { return nil }
        let authors = Set(list.compactMap(\.author)).sorted().joined(separator: "|")
        let seed = [
            String(list.count),
            String(Int64(first.date.timeIntervalSince1970 * 1000)),
            String(Int64(last.date.timeIntervalSince1970 * 1000)),
            first.message,
            last.message,
            authors,
        ].joined(separator: " ")
        var hash: Int32 = 5381
        for unit in seed.utf16 {
            hash = (hash &* 33) ^ Int32(unit)
        }
        return String(UInt32(bitPattern: hash), radix: 36)
    }
}
