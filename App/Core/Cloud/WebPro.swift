import Foundation
import Observation
import Security

/// Pro bought on whatsanalyze.com, used in the app: "Already Pro on the
/// web?". Web → app only, with no account:
///
/// 1. the subscriber types their email; the website mails a 6-digit code if
///    that email has an active subscription (`requestAppUnlockCode`; the
///    answer is the same either way);
/// 2. the code gets an entitlement token (`verifyAppUnlockCode`): signed by
///    the website, expiring in at most a week;
/// 3. the token is kept in the keychain and refreshed at launch and when the
///    app comes back (`refreshAppEntitlement`), which checks the
///    subscription again. A cancelled one ends Pro here at the next refresh,
///    and at once for the cloud AI, which checks it on every call.
///
/// `Store` counts it as Pro (`Store.webPro`), like App Store Pro.
@MainActor
@Observable
final class WebPro {
    struct Entitlement: Codable, Equatable {
        var token: String
        var email: String
        var expiresAt: Date
        /// When this token was issued or refreshed, for refreshing daily.
        var refreshedAt: Date
    }

    private(set) var entitlement: Entitlement?

    /// Pro from the website, right now.
    var isActive: Bool { (entitlement?.expiresAt ?? .distantPast) > .now }
    var email: String? { entitlement?.email }

    init() {
        entitlement = Keychain.load()
    }

    /// Step 1. Throws only for a malformed address, too many requests or no
    /// connection: whether a code was sent is not said.
    func requestCode(email: String, language: String) async throws {
        _ = try await CloudFunctions.call(
            "requestAppUnlockCode",
            ["email": email.trimmingCharacters(in: .whitespacesAndNewlines), "language": language],
            timeout: 30
        )
    }

    /// Step 2: the code from the email. Throws `invalid_code`,
    /// `not_subscribed`, `too_many_requests` or `offline`.
    func verify(email: String, code: String) async throws {
        let result = try await CloudFunctions.call(
            "verifyAppUnlockCode",
            ["email": email.trimmingCharacters(in: .whitespacesAndNewlines), "code": code],
            timeout: 30
        )
        try keep(result)
    }

    /// Step 3, at launch and when the app comes back: at most daily, and
    /// whenever the token has run out. Signs out when the website says the
    /// subscription has ended; keeps the token when offline.
    func refresh(force: Bool = false) async {
        guard let entitlement else { return }
        let due = force || !isActive || entitlement.refreshedAt.addingTimeInterval(20 * 60 * 60) < .now
        guard due else { return }
        do {
            let result = try await CloudFunctions.call("refreshAppEntitlement", ["token": entitlement.token], timeout: 30)
            try keep(result)
        } catch let failure as CloudFunctions.Failure {
            if ["not_subscribed", "invalid_token", "entitlement_expired"].contains(failure.code) {
                signOut()
            }
        } catch {}
    }

    /// Stops using the website's Pro on this iPhone. Nothing changes on the website.
    func signOut() {
        entitlement = nil
        Keychain.delete()
    }

    private func keep(_ result: Any) throws {
        guard let result = result as? [String: Any],
              let token = result["token"] as? String,
              let email = result["email"] as? String,
              let expires = (result["expiresAt"] as? String).flatMap(Self.parseDate) else {
            throw CloudFunctions.Failure(code: "analysis_failed")
        }
        let kept = Entitlement(token: token, email: email, expiresAt: expires, refreshedAt: .now)
        entitlement = kept
        Keychain.save(kept)
    }

    nonisolated static func parseDate(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string) ?? ISO8601DateFormatter().date(from: string)
    }

    /// The token in the keychain: this device only, not in backups to other
    /// devices, readable after the first unlock (the app may refresh it in
    /// the background).
    private enum Keychain {
        static var query: [String: Any] {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.whatsanalyze.web-pro",
                kSecAttrAccount as String: "entitlement",
            ]
        }

        static func load() -> Entitlement? {
            var item: CFTypeRef?
            var search = query
            search[kSecReturnData as String] = true
            guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess,
                  let data = item as? Data else { return nil }
            return try? JSONDecoder().decode(Entitlement.self, from: data)
        }

        static func save(_ entitlement: Entitlement) {
            guard let data = try? JSONEncoder().encode(entitlement) else { return }
            delete()
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(add as CFDictionary, nil)
        }

        static func delete() {
            SecItemDelete(query as CFDictionary)
        }
    }
}
