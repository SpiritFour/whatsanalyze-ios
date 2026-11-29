import ChatKit
import Foundation
import Observation
import StoreKit

/// Product identifiers, as created in App Store Connect.
enum ProductID {
    /// Pro, auto-renewing. Mirrors the web's €9.99/month with the first month
    /// at €4.99 (configure that as an introductory offer).
    static let proMonthly = "com.whatsanalyze.pro.month"
    static let proYearly = "com.whatsanalyze.pro.yearly"
    /// The full PDF of one chat, bought once (€7.99 on the web). A consumable:
    /// each purchase unlocks the chat it was started from.
    static let chatPDF = "com.whatsanalyze.pdf.chat"

    static let subscriptions = [proMonthly, proYearly]
    static let all = subscriptions + [chatPDF]
}

/// StoreKit 2: what is for sale and what the user owns, turned into the
/// `AccessState` the rest of the app asks.
///
/// A chat unlock carries its chat in the transaction (`ChatUnlockToken` as
/// the `appAccountToken`). Consumables stay in the purchase history
/// (`SKIncludeConsumableInAppPurchaseHistory` in Info.plist), so unlocks are
/// read back from it after a reinstall or on another device; UserDefaults only
/// keeps them at hand.
@MainActor
@Observable
final class Store {
    private(set) var products: [Product] = []
    private(set) var access = AccessState()
    private var listener: Task<Void, Never>?

    private let defaults = UserDefaults.standard
    private enum Key {
        static let unlockedChats = "store.unlockedChats"
        static let pendingChat = "store.pendingChatFingerprint"
        static let wrappedChats = "access.wrappedChats"
    }

    init() {
        access.unlockedChats = Set(defaults.stringArray(forKey: Key.unlockedChats) ?? [])
        access.wrappedChats = Set(defaults.stringArray(forKey: Key.wrappedChats) ?? [])
    }

    func start() async {
        if listener == nil {
            listener = Task { [weak self] in
                for await update in Transaction.updates {
                    await self?.handle(update)
                }
            }
        }
        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        do {
            products = try await Product.products(for: ProductID.all)
        } catch {
            products = []
        }
    }

    var chatPDFProduct: Product? { products.first { $0.id == ProductID.chatPDF } }

    // MARK: Entitlements

    func refreshEntitlements() async {
        var isPro = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if ProductID.subscriptions.contains(transaction.productID), transaction.revocationDate == nil {
                isPro = true
            }
        }
        access.isPro = isPro

        // Chat unlocks from the purchase history. A chat whose only purchases
        // were refunded is locked again.
        var granted: Set<String> = []
        var refunded: Set<String> = []
        for await result in Transaction.all {
            guard case .verified(let transaction) = result, transaction.productID == ProductID.chatPDF,
                  let fingerprint = transaction.appAccountToken.flatMap(ChatUnlockToken.fingerprint(from:)) else { continue }
            if transaction.revocationDate == nil {
                granted.insert(fingerprint)
            } else {
                refunded.insert(fingerprint)
            }
        }
        saveUnlocked(access.unlockedChats.union(granted).subtracting(refunded.subtracting(granted)))
    }

    /// The purchase options for a product bought from a chat: a chat unlock
    /// names its chat.
    nonisolated static func purchaseOptions(for product: Product, chatFingerprint: String?) -> Set<Product.PurchaseOption> {
        guard product.id == ProductID.chatPDF, let chatFingerprint,
              let token = ChatUnlockToken.token(for: chatFingerprint) else { return [] }
        return [.appAccountToken(token)]
    }

    /// Notes which chat is being paid for before StoreKit takes over: the
    /// fallback for a transaction that comes back without its token.
    func willPurchaseChat(fingerprint: String?) {
        defaults.set(fingerprint, forKey: Key.pendingChat)
    }

    /// Called by `.onInAppPurchaseCompletion` and by the updates listener.
    func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == ProductID.chatPDF {
            let pending = defaults.string(forKey: Key.pendingChat)
            let fromToken = transaction.appAccountToken.flatMap(ChatUnlockToken.fingerprint(from:))
            // Which chat this pays for is unknown: leave it unfinished, so
            // StoreKit hands it over again instead of it being lost.
            guard let fingerprint = fromToken ?? pending else { return }
            if transaction.revocationDate == nil {
                var unlocked = access.unlockedChats
                unlocked.insert(fingerprint)
                saveUnlocked(unlocked)
            }
            if fromToken == nil || fromToken == pending {
                defaults.removeObject(forKey: Key.pendingChat)
            }
        }
        await transaction.finish()
        await refreshEntitlements()
    }

    private func saveUnlocked(_ unlocked: Set<String>) {
        guard unlocked != access.unlockedChats else { return }
        access.unlockedChats = unlocked
        defaults.set(Array(unlocked), forKey: Key.unlockedChats)
    }

    // MARK: Free allowances

    /// Counts a chat against the free Wrapped limit; reopening it stays free.
    func markWrapped(chatFingerprint: String?) {
        guard !access.isPro, let chatFingerprint else { return }
        access.wrappedChats.insert(chatFingerprint)
        defaults.set(Array(access.wrappedChats), forKey: Key.wrappedChats)
    }
}
