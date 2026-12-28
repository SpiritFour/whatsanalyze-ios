import ChatKit
import StoreKit
import SwiftUI

/// Pro, and — when opened from a chat's PDF — the one-time unlock of that chat.
///
/// StoreKit's own `SubscriptionStoreView` does the buying, the intro-offer
/// eligibility, Restore and the policy links; `ProPlanPicker` only draws the
/// plans: yearly first, with its price per month and what it saves, then
/// monthly with its first-month offer.
struct PaywallView: View {
    /// The chat a one-time purchase would unlock; nil offers Pro only.
    var chatFingerprint: String?
    var reason: LocalizedStringKey = "Unlock everything WhatsAnalyze can do"
    /// Where it was opened from, for analytics.
    var source = "other"

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Under the store view, not over it: as an inset these covered its
        // Subscribe button.
        VStack(spacing: 0) {
            storeView
            // "Already Pro on the web?" sits outside the store view: while
            // StoreKit loads, or when it can't (offline, another region), the
            // store view shows only a spinner or an error, and the link must
            // still be there.
            AlreadyProOnWebLink()
            if chatFingerprint != nil { chatOffer }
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

    /// Opened from a chat's PDF: that chat alone, paid once (€7.99).
    private var chatOffer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This chat only. No account, no subscription.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ProductView(id: ProductID.chatPDF) {
                Image(systemName: "doc.text")
                    .foregroundStyle(.brand)
            }
            .productViewStyle(.compact)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var storeView: some View {
        SubscriptionStoreView(productIDs: ProductID.paywallOrder) {
            VStack(spacing: chatFingerprint == nil ? 12 : 8) {
                // The one-chat offer takes its room.
                if chatFingerprint == nil {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.brand)
                }
                Text("WhatsAnalyze Pro")
                    .font(chatFingerprint == nil ? .largeTitle.bold() : .title.bold())
                Text(reason)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
                // Wrap rather than cut a long line short (French, Spanish…).
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
            // StoreKit gives its content the storefront's locale (en_US in
            // the US store, whatever the app's language), and SwiftUI text
            // is looked up in that locale: keep the app's language instead.
            .environment(\.locale, .autoupdatingCurrent)
        }
        .subscriptionStoreControlStyle(ProPlanPicker())
        .storeButton(.visible, for: .restorePurchases)
        // One way out: the toolbar's Close, not StoreKit's own ✕ as well.
        .storeButton(.hidden, for: .cancellation)
        .storeButton(.visible, for: .policies)
        .subscriptionStorePolicyDestination(url: PolicyLinks.terms, for: .termsOfService)
        .subscriptionStorePolicyDestination(url: PolicyLinks.privacy, for: .privacyPolicy)
        .tint(Theme.accent)
    }
}

/// The links App Review asks for under a subscription: Apple's standard terms
/// of use (the app has no EULA of its own) and the privacy policy, which is
/// part of the site's imprint page.
enum PolicyLinks {
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://whatsanalyze.com/impressum")!
}

/// The Pro plans as cards, one selected, and a Subscribe button that says
/// what the selected plan costs and that it renews. Every number comes from
/// the products (`PlanPricing`), so another storefront shows its own prices,
/// per-month price and saving.
///
/// Drawn here rather than with StoreKit's `SubscriptionPicker`, which puts
/// each option in a grey box and names its button after the plan. Buying,
/// the offer and its eligibility stay StoreKit's: the button calls the
/// option's `subscribe()`, and `activeOffer` is only set while the user can
/// still get the intro price.
struct ProPlanPicker: SubscriptionStoreControlStyle {
    func makeBody(configuration: Configuration) -> some View {
        // In the app's language, not the storefront's (see the marketing
        // content above).
        PlanList(configuration: configuration)
            .environment(\.locale, .autoupdatingCurrent)
    }
}

private struct PlanList: View {
    typealias Option = SubscriptionStoreControlStyleConfiguration.Option

    let configuration: SubscriptionStoreControlStyleConfiguration
    /// The plan picked; the first (yearly) until the user picks another.
    @State private var selectedID: Product.ID?

    private var selected: Option? {
        configuration.options.first { $0.id == selectedID } ?? configuration.options.first
    }

    var body: some View {
        let monthly = configuration.allOptions.first { $0.monthsPerPeriod == 1 }
        VStack(spacing: 12) {
            ForEach(configuration.options) { option in
                Button {
                    selectedID = option.id
                } label: {
                    PlanCard(
                        product: option.subscription,
                        offer: option.activeOffer,
                        isSelected: option.id == selected?.id,
                        monthly: monthly
                    )
                }
                .buttonStyle(.plain)
            }
            if let selected {
                Button {
                    selected.subscribe()
                } label: {
                    VStack(spacing: 3) {
                        Text("Subscribe")
                        Text(Self.terms(of: selected))
                            .font(.caption.weight(.medium))
                            .opacity(0.9)
                    }
                    .multilineTextAlignment(.center)
                }
                .buttonStyle(AccentPillButtonStyle())
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, 20)
        .sensoryFeedback(.selection, trigger: selectedID)
    }

    /// "First month €4.99, then €9.99/month. Renews until cancelled." or
    /// "€59.99/year. Renews until cancelled.": what the button commits to.
    static func terms(of option: Option) -> String {
        let price = option.subscription.billedPriceText
        if let offer = option.activeOffer, offer.type == .introductory {
            return String(localized: "\(offer.summary), then \(price). Renews until cancelled.")
        }
        return String(localized: "\(price). Renews until cancelled.")
    }
}

/// One plan: "Yearly · €59.99/year · €5/month · Save 50%" or
/// "Monthly · €9.99/month · First month €4.99".
private struct PlanCard: View {
    let product: Product
    /// The offer StoreKit would apply: the intro offer while the user is
    /// eligible, else nil.
    let offer: Product.SubscriptionOffer?
    let isSelected: Bool
    /// The monthly plan, which the yearly one's saving is measured against.
    let monthly: Product?

    private var name: String {
        switch product.monthsPerPeriod {
        case 12: String(localized: "Yearly")
        case 1: String(localized: "Monthly")
        default: product.displayName
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Theme.accent : Theme.inkFaint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .font(.headline)
                    Spacer(minLength: 8)
                    Text(product.billedPriceText)
                        .font(.headline)
                        .monospacedDigit()
                }
                detail
                    .font(.subheadline)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(16)
        .background(Theme.surfaceWhite, in: .rect(cornerRadius: Theme.radiusLarge))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusLarge)
                .strokeBorder(isSelected ? Theme.accent : Theme.border, lineWidth: isSelected ? 2 : 1)
        )
        .contentShape(.rect(cornerRadius: Theme.radiusLarge))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Under the name: the yearly plan's price per month and saving, or the
    /// monthly plan's introductory offer.
    @ViewBuilder private var detail: some View {
        let saving = monthly.flatMap { product.savingPercent(comparedTo: $0) }
        if let perMonth = product.pricePerMonthText {
            if let saving {
                Text("\(String(localized: "\(perMonth)/month")) · \(Text("Save \(saving.formatted(.percent))").foregroundStyle(Theme.accentDark).bold())")
                    .foregroundStyle(Theme.inkMuted)
            } else {
                Text("\(perMonth)/month")
                    .foregroundStyle(Theme.inkMuted)
            }
        } else if let offer, offer.type == .introductory {
            Text(offer.summary)
                .foregroundStyle(Theme.accentDark)
                .bold()
        }
    }
}
