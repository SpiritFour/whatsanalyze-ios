import ChatKit
import Foundation
import Observation
import StoreKit

/// Product identifiers, as created in App Store Connect. The prices live
/// there (and in `WhatsAnalyze.storekit` for the simulator), never in code:
/// the paywall works out per-month prices and savings from the products.
enum ProductID {
    /// Pro, auto-renewing. Mirrors the web's €9.99/month with the first month
    /// at €4.99 (an introductory offer: pay as you go, one month).
    static let proMonthly = "com.whatsanalyze.pro.month"
    /// Pro for a year, €59.99: shown as "€5/month · Save 50%".
    static let proYearly = "com.whatsanalyze.pro.yearly"
    /// The full PDF of one chat, bought once (€7.99 on the web). A consumable:
    /// each purchase unlocks the chat it was started from.
    static let chatPDF = "com.whatsanalyze.pdf.chat"

    static let subscriptions = [proMonthly, proYearly]
    /// The paywall's order: the yearly plan, the better deal, first.
    static let paywallOrder = [proYearly, proMonthly]
    static let all = subscriptions + [chatPDF]
}

/// The active Pro subscription, for Settings.
struct ProSubscription: Equatable {
    var productID: String
    /// When the current period ends.
    var expirationDate: Date?
    /// False once cancelled: Pro then ends at `expirationDate`. Nil when unknown.
    var willAutoRenew: Bool?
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
    private(set) var subscription: ProSubscription?
    /// Pro bought on whatsanalyze.com and unlocked here by email code
    /// (`WebPro`): Pro in the app as App Store Pro is.
    var webPro = false {
        didSet { if webPro != oldValue { updatePro() } }
    }
    private var appStorePro = false
    private var listener: Task<Void, Never>?

    private let defaults = UserDefaults.standard
    private enum Key {
        static let unlockedChats = "store.unlockedChats"
        static let pendingChat = "store.pendingChatFingerprint"
        /// In the keychain, so a reinstall doesn't hand out new free stories.
        static let wrappedChats = "com.whatsanalyze.wrapped-chats"
        static let isPro = "store.isPro"
    }

    init() {
        // The last known Pro status, so a subscriber sees no free limits or
        // offers while StoreKit is still being asked (`start`).
        access.isPro = defaults.bool(forKey: Key.isPro)
        access.unlockedChats = Set(defaults.stringArray(forKey: Key.unlockedChats) ?? [])
        access.wrappedChats = Keychain.load(Key.wrappedChats) ?? []
    }

    func start() async {
        if listener == nil {
            listener = Task { [weak self] in
                for await update in Transaction.updates {
                    await self?.handle(update)
                }
            }
        }
        await refresh()
    }

    /// Products (if they didn't load before) and entitlements: at launch and
    /// whenever the app comes back, so a subscription that renewed, ended or
    /// was refunded meanwhile shows.
    func refresh() async {
        if products.isEmpty { await loadProducts() }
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

    /// The plan's name: the product's, or a fallback before products load.
    func planName(for productID: String) -> String {
        if let product = products.first(where: { $0.id == productID }) { return product.displayName }
        return productID == ProductID.proYearly ? String(localized: "Yearly") : String(localized: "Monthly")
    }

    // MARK: Entitlements

    func refreshEntitlements() async {
        // The subscription running longest, if more than one is active.
        var active: Transaction?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  ProductID.subscriptions.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if let current = active, (current.expirationDate ?? .distantFuture) >= (transaction.expirationDate ?? .distantFuture) {
                continue
            }
            active = transaction
        }
        if let active {
            var willAutoRenew: Bool?
            if let status = await active.subscriptionStatus, case .verified(let renewal) = status.renewalInfo {
                willAutoRenew = renewal.willAutoRenew
            }
            subscription = ProSubscription(productID: active.productID, expirationDate: active.expirationDate, willAutoRenew: willAutoRenew)
        } else {
            subscription = nil
        }
        appStorePro = active != nil
        updatePro()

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

    /// Called by `.onInAppPurchaseCompletion` and by the updates listener;
    /// `purchased` when it was just bought here (renewals and other devices'
    /// purchases come through the listener and aren't counted again).
    func handle(_ result: VerificationResult<Transaction>, purchased: Bool = false) async {
        guard case .verified(let transaction) = result else { return }
        if purchased { Telemetry.purchased(transaction) }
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

    private func updatePro() {
        access.isPro = appStorePro || webPro
        defaults.set(access.isPro, forKey: Key.isPro)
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
        Keychain.save(access.wrappedChats, Key.wrappedChats)
    }
}
