import ChatKit
import Foundation
import Observation
import StoreKit

/// Product identifiers, as created in App Store Connect.
enum ProductID {
    /// Pro, auto-renewing. Mirrors the web's €9.99/month with the first month
    /// at €4.99 (configure that as an introductory offer).
    static let proMonthly = "com.whatsanalyze.pro.monthly"
    static let proYearly = "com.whatsanalyze.pro.yearly"
    /// The full PDF of one chat, bought once (€7.99 on the web). A consumable:
    /// each purchase unlocks the chat it was started from.
    static let chatPDF = "com.whatsanalyze.pdf.chat"

    static let subscriptions = [proMonthly, proYearly]
    static let all = subscriptions + [chatPDF]
}

/// StoreKit 2: what is for sale and what the user owns, turned into the
/// `AccessState` the rest of the app asks.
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
    }

    /// Note which chat is being paid for before StoreKit takes over; an
    /// interrupted purchase can come back later through `Transaction.updates`.
    func willPurchaseChat(fingerprint: String?) {
        defaults.set(fingerprint, forKey: Key.pendingChat)
    }

    /// Called by `.onInAppPurchaseCompletion` and by the updates listener.
    func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == ProductID.chatPDF, transaction.revocationDate == nil,
           let fingerprint = defaults.string(forKey: Key.pendingChat) {
            access.unlockedChats.insert(fingerprint)
            defaults.set(Array(access.unlockedChats), forKey: Key.unlockedChats)
            defaults.removeObject(forKey: Key.pendingChat)
        }
        await transaction.finish()
        await refreshEntitlements()
    }

    // MARK: Free allowances

    /// Counts a chat against the free Wrapped limit; reopening it stays free.
    func markWrapped(chatFingerprint: String?) {
        guard !access.isPro, let chatFingerprint else { return }
        access.wrappedChats.insert(chatFingerprint)
        defaults.set(Array(access.wrappedChats), forKey: Key.wrappedChats)
    }
}
