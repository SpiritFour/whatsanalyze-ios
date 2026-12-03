import ChatKit
import FirebaseAnalytics
import FirebaseCore
import Foundation
import StoreKit
import SwiftUI
import WebKit

/// Usage analytics: Firebase Analytics into whatsanalyze.com's GA4 property,
/// as the app's own data stream next to the website's.
///
/// The event names and parameters are the website's
/// (`WebEmbed/web/composables/useAnalytics.ts`): the web views send theirs
/// through `WebBridge`, and what only the app does is logged here under the
/// name the site uses for the same thing. Kinds and counts only — never a
/// chat's name, its people or a word of what it says.
///
/// `FirebaseAnalyticsCore`: no advertising identifier, so no tracking prompt.
///
/// Debug builds report to the dev Firebase project, Release builds to the
/// live one (project.yml copies the matching `Config/Firebase` plist). A
/// Release build sends only from the App Store: TestFlight installs, the
/// same binary, stay out of the live numbers. Launched with
/// `-FIRDebugEnabled`, a Debug build's events show in GA4's DebugView.
@MainActor
enum Telemetry {
    private static var isConfigured = false
    private static let enabledKey = "analytics.enabled"
    /// Whether this install came from the App Store; until StoreKit says
    /// otherwise, assumed (so an App Store install's `first_open` counts).
    private static let storeInstallKey = "analytics.storeInstall"

    static func start() {
        guard !isConfigured, Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { return }
        FirebaseApp.configure()
        isConfigured = true
        applyCollection()
        #if !DEBUG
        Task { await checkInstall() }
        #endif
    }

    /// The switch in Settings; on unless turned off.
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            applyCollection()
        }
    }

    private static func applyCollection() {
        guard isConfigured else { return }
        #if DEBUG
        let storeInstall = true
        #else
        let storeInstall = UserDefaults.standard.object(forKey: storeInstallKey) as? Bool ?? true
        #endif
        Analytics.setAnalyticsCollectionEnabled(isEnabled && storeInstall)
    }

    /// TestFlight installs are StoreKit's sandbox, Xcode's its own.
    private static func checkInstall() async {
        guard let result = try? await AppTransaction.shared else { return }
        let transaction = switch result {
        case .verified(let transaction), .unverified(let transaction, _): transaction
        }
        UserDefaults.standard.set(transaction.environment == .production, forKey: storeInstallKey)
        applyCollection()
    }

    static func log(_ name: String, _ parameters: [String: Any] = [:]) {
        guard isConfigured else { return }
        Analytics.logEvent(name, parameters: parameters.isEmpty ? nil : parameters)
    }

    static func screen(_ name: String) {
        log(AnalyticsEventScreenView, [AnalyticsParameterScreenName: name, AnalyticsParameterScreenClass: name])
    }

    /// A purchase made in the app; GA4 files it as `in_app_purchase`.
    static func purchased(_ transaction: StoreKit.Transaction) {
        guard isConfigured else { return }
        Analytics.logTransaction(transaction)
    }

    // MARK: The site's events, from the app

    static func chatAdded(_ chat: SavedChat, source: String, isNew: Bool, savedChats: Int) {
        log("file_parsed_success", [
            "message_count": chat.messageCount,
            "participant_count": chat.participants.count,
        ])
        log("library_saved", [
            "source": source,
            "chat_type": chat.participants.count > 2 ? "group" : "pair",
            "is_new": String(isNew),
            "saved_chats": savedChats,
        ])
    }

    static func chatNotAdded(_ error: Error) {
        // Only the parser's own cases: other errors can carry the file's name.
        let code: String = switch error {
        case let failure as ChatArchive.Failure: "\(failure)"
        case let failure as ChatLibraryStore.Failure: "\(failure)"
        default: "other"
        }
        log("file_parsed_error", ["error_code": code])
    }

    static func chatOpened(_ chat: SavedChat) {
        let days = chat.openedAt.map { Calendar.current.dateComponents([.day], from: $0, to: .now).day ?? 0 }
        log("library_opened", ["source": "library", "days_since_opened": days ?? -1])
    }

    static func paywallViewed(_ source: String) {
        log("paywall_viewed", ["source": source])
    }

    /// A buy button tapped: GA4's checkout step before `in_app_purchase`.
    static func checkoutStarted(_ product: Product) {
        log(AnalyticsEventBeginCheckout, [
            "checkout_type": product.type == .autoRenewable ? "subscription" : "one_time",
            AnalyticsParameterCurrency: product.priceFormatStyle.currencyCode,
            AnalyticsParameterValue: NSDecimalNumber(decimal: product.price).doubleValue,
            AnalyticsParameterItems: [[
                AnalyticsParameterItemID: product.id,
                AnalyticsParameterItemName: product.displayName,
                AnalyticsParameterPrice: NSDecimalNumber(decimal: product.price).doubleValue,
                AnalyticsParameterQuantity: 1,
            ]],
        ])
    }

    // MARK: Web views

    /// The `analytics` message of the bundled pages: the site's
    /// `trackEvent`, whose `window.gtag` posts `{ name, params }` here.
    final class WebBridge: NSObject, WKScriptMessageHandler {
        static let shared = WebBridge()
        static let name = "analytics"

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let name = body["name"] as? String else { return }
            Telemetry.log(name, body["params"] as? [String: Any] ?? [:])
        }
    }
}

extension View {
    /// Logs a `screen_view` each time this screen shows.
    func screen(_ name: String) -> some View {
        onAppear { Telemetry.screen(name) }
    }
}
