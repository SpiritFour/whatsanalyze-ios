import Foundation

/// What a chat keeps besides its messages: the AI readings and what they
/// found, the coach conversations, pictures, and who the reader is. The web
/// code owns the document (WebEmbed's `src/shims/library.ts`), so it is read
/// and changed here as JSON, and everything unknown is left as it was.
public struct ChatMemory {
    /// One thing a reading found, sent along with later cloud readings.
    public struct Fact: Hashable, Identifiable, Sendable {
        public let id: String
        public let text: String
    }

    private var document: [String: Any]

    /// nil or something unreadable starts empty.
    public init(json: String?) {
        let object = json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) }
        document = object as? [String: Any] ?? [:]
    }

    public var json: String {
        guard let data = try? JSONSerialization.data(withJSONObject: document) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The reader's name in the chat, once they said.
    public var me: String? {
        get { document["me"] as? String }
        set { document["me"] = newValue }
    }

    /// What was said in the voice messages, by file name (`VoiceTranscriber`).
    public var transcripts: [String: String] {
        get { document["transcripts"] as? [String: String] ?? [:] }
        set { document["transcripts"] = newValue }
    }

    public var hasReadings: Bool { !(document["readings"] as? [Any] ?? []).isEmpty }

    /// "What we know so far", newest first.
    public var facts: [Fact] {
        rawFacts.compactMap { fact in
            guard let id = fact["id"] as? String, let text = fact["text"] as? String else { return nil }
            return Fact(id: id, text: text)
        }
    }

    /// Gone for good: its reading stays listed as gone through, so the web
    /// code doesn't take it from there again.
    public mutating func removeFact(_ id: String) {
        rawFacts = rawFacts.filter { $0["id"] as? String != id }
    }

    /// Rewords a fact (emptied: removes it), marked as the reader's wording.
    public mutating func editFact(_ id: String, to text: String) {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return removeFact(id) }
        rawFacts = rawFacts.map { fact in
            guard fact["id"] as? String == id else { return fact }
            return fact.merging(["text": String(line.prefix(200)), "edited": true]) { _, new in new }
        }
    }

    private var rawFacts: [[String: Any]] {
        get { (document["known"] as? [String: Any])?["facts"] as? [[String: Any]] ?? [] }
        set {
            var known = document["known"] as? [String: Any] ?? ["seen": [String]()]
            known["facts"] = newValue
            document["known"] = known
        }
    }
}
