import ChatKit
import StoreKit
import SwiftUI

/// Pro, and — when opened from a chat's PDF — the one-time unlock of that chat.
struct PaywallView: View {
    /// The chat a one-time purchase would unlock; nil offers Pro only.
    var chatFingerprint: String?
    var reason: LocalizedStringKey = "Unlock everything WhatsAnalyze can do"
    /// Where it was opened from, for analytics.
    var source = "other"

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: ProductID.subscriptions) {
            VStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.brand)
                Text("WhatsAnalyze Pro")
                    .font(.largeTitle.bold())
                Text(reason)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Label("Full chat PDFs, every design", systemImage: "doc.richtext")
                    Label("Unlimited Wrapped stories", systemImage: "play.rectangle.on.rectangle")
                    Label("Pro looks, fonts, covers and book layout", systemImage: "paintpalette")
                    Label {
                        Text("The full AI reading and the coach", tableName: "CloudAI")
                    } icon: {
                        Image(systemName: "sparkles")
                    }
                }
                .font(.callout)
            }
            .padding()
        }
        .subscriptionStoreButtonLabel(.multiline)
        .storeButton(.visible, for: .restorePurchases)
        // "Already Pro on the web?" sits outside the store view: while
        // StoreKit loads, or when it can't (offline, another region), the
        // store view shows only a spinner or an error, and the link must
        // still be there.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AlreadyProOnWebLink()
        }
        .safeAreaInset(edge: .bottom) {
            if chatFingerprint != nil {
                ProductView(id: ProductID.chatPDF) {
                    Image(systemName: "doc.text")
                        .foregroundStyle(.brand)
                }
                .productViewStyle(.compact)
                .padding()
                .background(.bar)
            }
        }
        // A chat unlock carries its chat, so it is restored with the purchase.
        .inAppPurchaseOptions { product in
            Store.purchaseOptions(for: product, chatFingerprint: chatFingerprint)
        }
        .onInAppPurchaseStart { product in
            Telemetry.checkoutStarted(product)
            if product.id == ProductID.chatPDF {
                store.willPurchaseChat(fingerprint: chatFingerprint)
            }
        }
        .onInAppPurchaseCompletion { _, result in
            if case .success(.success(let verification)) = result {
                await store.handle(verification, purchased: true)
                dismiss()
            }
        }
        // Pro arrived another way (restored, or bought on another device).
        .onChange(of: store.access.isPro) { _, isPro in
            if isPro { dismiss() }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .screen("paywall")
        .onAppear { Telemetry.paywallViewed(source) }
    }
}
