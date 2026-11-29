import Foundation

/// What the user has paid for, independent of StoreKit so the rules can be
/// tested. The app's `Store` fills it from verified transactions.
public struct AccessState: Sendable, Hashable, Codable {
    /// An active Pro subscription (or a lifetime unlock, if one is sold).
    public var isPro: Bool
    /// Chats unlocked by a single purchase each, by `Chat.fingerprint`.
    public var unlockedChats: Set<String>
    /// Local day (YYYY-MM-DD) the free Wrapped was last used.
    public var lastFreeWrappedDay: String?

    public init(isPro: Bool = false, unlockedChats: Set<String> = [], lastFreeWrappedDay: String? = nil) {
        self.isPro = isPro
        self.unlockedChats = unlockedChats
        self.lastFreeWrappedDay = lastFreeWrappedDay
    }
}

/// Every gated thing in the app, and who gets it. Mirrors the web app:
/// - analytics are free, as on whatsanalyze.com;
/// - the chat PDF is free for its first 100 messages in the free looks; the
///   full PDF and the Pro looks come with Pro or a one-time purchase that
///   unlocks that one chat (`unlocksChat` on the web);
/// - Wrapped is one new chat a day for free, unlimited with Pro
///   (`uploadAccessStore`; off on the web for now, see `wrappedPaywallEnabled`).
public enum Feature: Sendable, Hashable {
    case analytics
    case fullPDF(chatFingerprint: String?)
    case proPDFDesign(chatFingerprint: String?)
    case wrapped(today: String)
    /// Coming with the next phases; Pro only.
    case analyticsInPDF, groupComparison

    public static let wrappedPaywallEnabled = true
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
        case .wrapped(let today):
            return !Feature.wrappedPaywallEnabled || lastFreeWrappedDay != today
        case .analyticsInPDF, .groupComparison:
            return false
        }
    }

    public static func dayKey(_ date: Date = .now, calendar: Calendar = .current) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }
}
