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
        }
    }

}

/// Ties a one-time purchase to its chat inside StoreKit. The chat's
/// fingerprint travels as the transaction's `appAccountToken`, so the unlock
/// can be read back from the purchase history after a reinstall or on another
/// device, and an interrupted purchase still knows which chat it was for.
///
/// The token is a UUID (version 8, RFC 9562) whose first 12 bytes mark it as
/// one of these and whose last 4 hold the fingerprint's 32-bit value.
public enum ChatUnlockToken {
    /// Bytes 6 and 8 carry the version and variant bits.
    private static let marker: [UInt8] = [0x57, 0x41, 0x50, 0x44, 0x46, 0x2D, 0x80, 0x01, 0x80, 0x63, 0x68, 0x74]

    public static func token(for fingerprint: String) -> UUID? {
        guard let value = UInt32(fingerprint, radix: 36) else { return nil }
        let b = marker + [UInt8(value >> 24), UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF)]
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    public static func fingerprint(from token: UUID) -> String? {
        let bytes = withUnsafeBytes(of: token.uuid) { Array($0) }
        guard Array(bytes.prefix(12)) == marker else { return nil }
        let value = bytes[12...].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return String(value, radix: 36)
    }
}
