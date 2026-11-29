import Foundation

/// What the user has paid for, independent of StoreKit so the rules can be
/// tested. The app's `Store` fills it from verified transactions.
public struct AccessState: Sendable, Hashable, Codable {
    /// An active Pro subscription (or a lifetime unlock, if one is sold).
    public var isPro: Bool
    /// Chats unlocked by a single purchase each, by `Chat.fingerprint`.
    public var unlockedChats: Set<String>
    /// Chats already unwrapped for free, by `Chat.fingerprint`. Reopening one
    /// of them is always free; a new one counts against `freeWrappedChats`.
    public var wrappedChats: Set<String>

    public init(isPro: Bool = false, unlockedChats: Set<String> = [], wrappedChats: Set<String> = []) {
        self.isPro = isPro
        self.unlockedChats = unlockedChats
        self.wrappedChats = wrappedChats
    }

    /// Free Wrapped stories left, for the paywall's wording.
    public var freeWrappedLeft: Int { max(0, Feature.freeWrappedChats - wrappedChats.count) }
}

/// Every gated thing in the app, and who gets it. Mirrors the web app:
/// - analytics are free, as on whatsanalyze.com;
/// - the chat PDF is free for its first 100 messages in the free looks; the
///   full PDF and the Pro looks come with Pro or a one-time purchase that
///   unlocks that one chat (`unlocksChat` on the web);
/// - Wrapped is free for 3 different chats in total, unlimited with Pro. (The
///   web had one a day, `uploadAccessStore`; the app uses an overall limit.)
public enum Feature: Sendable, Hashable {
    case analytics
    case fullPDF(chatFingerprint: String?)
    case proPDFDesign(chatFingerprint: String?)
    case wrapped(chatFingerprint: String?)
    /// Coming with the next phases; Pro only.
    case analyticsInPDF, groupComparison

    /// Different chats Wrapped unwraps without Pro.
    public static let freeWrappedChats = 3
}

extension AccessState {
    public func allows(_ feature: Feature) -> Bool {
        if isPro { return true }
        switch feature {
        case .analytics:
            return true
        case .fullPDF(let fingerprint), .proPDFDesign(let fingerprint):
            guard let fingerprint else { return false }
            return unlockedChats.contains(fingerprint)
        case .wrapped(let fingerprint):
            if let fingerprint, wrappedChats.contains(fingerprint) { return true }
            return wrappedChats.count < Feature.freeWrappedChats
        case .analyticsInPDF, .groupComparison:
            return false
        }
    }

}
