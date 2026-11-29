import Foundation

/// Word normalisation and noise filtering shared by the analyzer and Wrapped.
/// Ports `utils/stopwords.js` and `isNoiseWord` in `utils/transformChatData.js`.
public enum Words {
    /// English and German from the `stopwords-*` packages plus the web app's
    /// hand-kept lists; regenerate with `scripts/generate-stopwords.mjs`.
    public static let stopwords: Set<String> = {
        guard let url = Bundle.module.url(forResource: "stopwords", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(text.split(separator: "\n").map(String.init))
    }()

    static let ignored: Set<String> = [
        "", "ich", "du", "wir", "aber", "audio", "bild", "image", "message", "missed", "voice",
        "call", "location", "deleted", "omitted", "omitted>", "ausgeschlossen>", "weggelassen",
        "edited>", "_", "_weggelassen>", "_ommited>", "_omesso>", "_omitted", "_weggelassen", "_attached",
    ]

    /// Lowercased, with punctuation trimmed off both ends. Letters, digits,
    /// emoji and WhatsApp's `<…>` / `_` markers are kept.
    public static func normalize(_ word: some StringProtocol) -> String {
        let lower = word.lowercased()
        func kept(_ c: Character) -> Bool {
            c.isLetter || c.isNumber || c.isEmoji || c == "<" || c == ">" || c == "_"
        }
        guard let start = lower.firstIndex(where: kept), let end = lower.lastIndex(where: kept) else { return "" }
        return String(lower[start...end])
    }

    public static func isStopword(_ word: String) -> Bool { stopwords.contains(normalize(word)) }

    public static func isLink(_ word: String) -> Bool {
        let lower = word.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.") || lower.contains("://")
    }

    public static func isNoise(_ word: String) -> Bool {
        let lower = word.lowercased()
        return lower.hasPrefix("<")
            || isLink(lower)
            || (lower.count <= 1 && !(lower.first?.isEmoji ?? false))
            || ignored.contains(lower)
            || stopwords.contains(lower)
    }
}
