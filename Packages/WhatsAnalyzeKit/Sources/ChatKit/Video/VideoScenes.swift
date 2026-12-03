import Foundation

/// One scene of a chat video: the message it is about, and the caption the
/// on-device model wrote for it (nil when the model did not answer).
public struct VideoScene: Sendable, Hashable {
    /// Index into `Chat.messages`.
    public var index: Int
    public var caption: String?

    public init(index: Int, caption: String?) {
        self.index = index
        self.caption = caption
    }
}

/// Which messages of a chat make its video, and how the model is asked.
/// Pure logic: the app runs the model and renders the frames.
public enum VideoScenes {
    /// The most scenes a video has.
    public static let maxScenes = 6
    /// Candidates offered to the model: it has a small context window.
    public static let maxCandidates = 60
    /// Characters of each candidate the model reads.
    public static let candidateLength = 100

    /// Messages worth offering to the model: text people wrote, the longest
    /// first (a short "ok" makes a poor scene), kept in chat order.
    public static func candidates(in chat: Chat) -> [Int] {
        chat.messages.indices
            .filter { index in
                let message = chat.messages[index]
                return message.author != Chat.systemAuthor && message.attachment == nil && message.message.count >= 20
            }
            .sorted { chat.messages[$0].message.count > chat.messages[$1].message.count }
            .prefix(maxCandidates)
            .sorted()
    }

    /// The prompt: numbered candidates, and the JSON answer asked for.
    /// Returns the system instructions and the user message.
    public static func prompt(for chat: Chat, candidates: [Int]) -> (system: String, user: String) {
        let system = "You choose moments from a WhatsApp chat for a short video and write a caption for each. Answer only with JSON."
        let lines = candidates.enumerated().map { position, index in
            let message = chat.messages[index]
            let text = message.message.prefix(candidateLength)
            return "\(position): \(message.author ?? ""): \(text)"
        }
        let user = """
        Messages, each with its number:
        \(lines.joined(separator: "\n"))

        Pick up to \(maxScenes) messages that make the best short story: funny, touching or turning points. \
        For each, write a caption of at most 8 words in the language of the chat.
        Answer only with JSON in this form: {"scenes": [{"n": 3, "caption": "..."}]}
        """
        return (system, user)
    }

    /// The scenes of the model's answer, in chat order. The answer may carry
    /// words around the JSON; numbers out of range and repeats are dropped.
    /// Returns nothing when the answer has no usable scene.
    public static func parse(_ answer: String, chat: Chat, candidates: [Int]) -> [VideoScene] {
        guard let start = answer.firstIndex(of: "{"), let end = answer.lastIndex(of: "}"), start < end,
              let data = String(answer[start ... end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = object["scenes"] as? [[String: Any]] else { return [] }

        var seen = Set<Int>()
        var scenes: [VideoScene] = []
        for item in items {
            guard let number = (item["n"] as? NSNumber)?.intValue, candidates.indices.contains(number) else { continue }
            let index = candidates[number]
            guard seen.insert(index).inserted else { continue }
            let caption = (item["caption"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            scenes.append(VideoScene(index: index, caption: caption?.isEmpty == false ? caption : nil))
            if scenes.count == maxScenes { break }
        }
        return scenes.sorted { $0.index < $1.index }
    }

    /// The video when the model does not answer: messages spread evenly over
    /// the chat, without captions.
    public static func evenlySpaced(in chat: Chat, candidates: [Int]) -> [VideoScene] {
        let pool = candidates.isEmpty
            ? chat.messages.indices.filter { chat.messages[$0].author != Chat.systemAuthor }
            : candidates
        guard !pool.isEmpty else { return [] }
        let count = min(maxScenes, pool.count)
        return (0 ..< count).map { step in
            VideoScene(index: pool[step * pool.count / count], caption: nil)
        }
    }
}
