import Foundation
import StoreKit
import WebKit

/// The website's cloud AI, for the AI screen's web code (`cloud`, which
/// replies; WebEmbed's `src/shims/cloudModel.ts`): its calls come here and go
/// on to the website's Cloud Functions with the Pro proof added, so the proof
/// never enters the web view.
///
/// What the page sends is the site's own request: the digest, anonymized on
/// the device by the site's `utils/ai/digest.js` (everyone becomes "Person
/// A", "Person B"…; phone numbers, emails, links and IBANs removed), the
/// language and the reader's question. Never the chat itself. This adds:
/// - `client: "ios"`, so the app's free previews are counted apart;
/// - App Store Pro: the subscription's StoreKit 2 signed transaction,
///   verified by the website with Apple's certificates;
/// - or Pro from the website: its entitlement token (`WebPro`).
/// Without either, the website gives its free preview.
@MainActor
final class CloudAI: NSObject, WKScriptMessageHandlerWithReply {
    private let store: Store
    private let webPro: WebPro

    init(store: Store, webPro: WebPro) {
        self.store = store
        self.webPro = webPro
    }

    private static let allowed: Set<String> = [
        "analyzeChatAi", "coachChatAi", "getAiAllowance",
        // A reading's picture, Wrapped's AI cards, and a picture as a link's preview.
        "createShareImage", "createWrappedSlides", "publishSharePicture",
    ]

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let body = message.body as? [String: Any],
              let name = body["name"] as? String,
              let data = body["data"] as? [String: Any] else { return (nil, "analysis_failed") }
        do {
            if name == "storeShare", let id = data["id"] as? String, let encrypted = data["data"] as? String {
                try await CloudFunctions.storeShare(id: id, encrypted: encrypted)
                return (true, nil)
            }
            guard Self.allowed.contains(name) else { return (nil, "analysis_failed") }
            return (try await call(name, data), nil)
        } catch let failure as CloudFunctions.Failure {
            return (nil, failure.code)
        } catch {
            return (nil, "analysis_failed")
        }
    }

    func call(_ name: String, _ request: [String: Any]) async throws -> Any {
        var data = request
        data["client"] = "ios"
        let timeout: TimeInterval = name == "analyzeChatAi" ? 300 : name.hasPrefix("create") ? 180 : 120
        let proof = await Self.proof(webPro: webPro)
        data.merge(proof) { _, new in new }
        do {
            return try await CloudFunctions.call(name, data, timeout: timeout)
        } catch let failure as CloudFunctions.Failure where failure.code == "entitlement_expired" {
            // The website's token ran out while the app was open: refresh, once.
            await webPro.refresh(force: true)
            data.merge(await Self.proof(webPro: webPro)) { _, new in new }
            return try await CloudFunctions.call(name, data, timeout: timeout)
        } catch let failure as CloudFunctions.Failure where failure.code == "not_subscribed" && !proof.isEmpty {
            // Pro ended (refunded, cancelled on the website): let the app know.
            await store.refreshEntitlements()
            await webPro.refresh(force: true)
            throw failure
        }
    }

    /// What proves Pro: App Store Pro first, else the website's token, else
    /// nothing (the free preview).
    static func proof(webPro: WebPro) async -> [String: Any] {
        if let jws = await appStoreProTransaction() { return ["appStoreTransaction": jws] }
        if webPro.isActive, let token = webPro.entitlement?.token { return ["appEntitlement": token] }
        return [:]
    }

    /// The signed transaction of the Pro subscription running longest, as
    /// StoreKit verified it on the device (the website verifies it again).
    static func appStoreProTransaction() async -> String? {
        var best: (expires: Date, jws: String)?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  ProductID.subscriptions.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            let expires = transaction.expirationDate ?? .distantFuture
            if best == nil || expires > best!.expires {
                best = (expires, result.jwsRepresentation)
            }
        }
        return best?.jws
    }
}
