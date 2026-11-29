import Foundation

/// WhatsApp's own markers, in the six languages the web app speaks. Ported
/// from `utils/systemMessages.js` and `utils/wrapped/patterns.js`.
public enum Patterns {
    /// Left-to-right marks iOS puts around generated text, trimmed.
    public static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{200E}", with: "")
            .replacingOccurrences(of: "\u{200F}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = [.caseInsensitive]) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    static let encryptionNotice = [
        "end-to-end encrypted",
        "ende-zu-ende-verschlüsselt",
        "cifrados de extremo a extremo",
        "chiffrés de bout en bout",
        "(?:criptografad|encriptad)[ao]s (?:de )?ponta a ponta",
        "crittografati end-to-end",
    ].map { regex($0) }

    static let media = regex(
        #"<attached: [^>]+>|<[^>]*(omitted|weggelassen|ausgeschlossen|omesso|omessi|omitido|omitida|omis|omise|oculto|oculta|ocultado|ocultada)[^>]*>|^\S+(?: \S+)? (omitted|weggelassen|omitido|omitida|omis|omise|omesso|omessa|ocultado|ocultada)$|\((file attached|datei angehängt|archivo adjunto|fichier joint|file allegato|arquivo anexado|ficheiro anexado)\)"#)

    static let deleted = regex(
        #"^(this message was deleted|you deleted this message|diese nachricht wurde gelöscht|du hast diese nachricht gelöscht|se eliminó este mensaje|eliminaste este mensaje|este mensaje fue eliminado|ce message a été supprimé|vous avez supprimé ce message|tu as supprimé ce message|questo messaggio è stato eliminato|hai eliminato questo messaggio|esta mensagem foi apagada|você apagou esta mensagem|apagou esta mensagem|mensagem apagada)\.?$"#)

    static let editedMark = regex(
        #"\s*<[^<>]*(edited|bearbeitet|editó|editado|editada|modifié|modificato|modificado)[^<>]*>\s*$"#)

    static let laugh = regex(
        #"\b(a?(?:ha){2,}h?|(?:he){2,}|(?:hi){2,}|(?:ja){2,}|k{3,}|(?:rs){2,}|lo+l|lmao|rofl|xd+)\b|[😂🤣💀]"#)

    public static func isEncryptionNotice(_ text: String) -> Bool {
        let normalized = clean(text)
        return encryptionNotice.contains { test($0, normalized) }
    }

    public static func isMedia(_ message: ChatMessage) -> Bool {
        message.attachment != nil || test(media, clean(message.message))
    }

    public static func isDeleted(_ text: String) -> Bool { test(deleted, clean(text)) }

    public static func withoutEditMark(_ text: String) -> String {
        let cleaned = clean(text)
        return editedMark.stringByReplacingMatches(
            in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned), withTemplate: ""
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func isLaugh(_ text: String) -> Bool { test(laugh, text) }

    static func test(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}

extension Character {
    /// An emoji as people mean it: pictographs and anything drawn as emoji by
    /// default, but not the bare digits and "#" Unicode also flags as emoji.
    public var isEmoji: Bool {
        guard let first = unicodeScalars.first else { return false }
        if first.properties.isEmojiPresentation { return true }
        return first.properties.isEmoji && (unicodeScalars.count > 1 || first.value > 0x238C)
    }
}

extension String {
    /// Emoji as whole grapheme clusters: a family or a flag counts once,
    /// where the web app's regex counts its parts.
    public var emojis: [String] { filter(\.isEmoji).map(String.init) }
}
