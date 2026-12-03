import ChatKit
import SwiftUI
import UIKit
import WebKit

/// The analysis of a chat: the web app's own results page (WebEmbed,
/// `analytics.html`, the cards of `components/charts/Results.vue`), so the
/// charts, highlights and clouds look exactly as on whatsanalyze.com.
///
/// It sits in the chat screen's own scroll, under the header and actions:
/// the page does not scroll itself, it reports its height and is that tall.
///
/// The page's AI card and its "Look closer" lenses link to the website's AI
/// analysis; in the app they open the AI screen with their question picked
/// (`onAsk`, given the question's id as the site's `?ask=` names it).
struct AnalyticsView: View {
    let loaded: ChatLibrary.LoadedChat
    var onAsk: (_ ask: String?) -> Void = { _ in }

    @State private var rendered = false
    @State private var height: CGFloat = 0

    var body: some View {
        EmbedWebView(
            page: "analytics.html",
            object: "WhatsAnalyzeAnalytics",
            request: ["text": loaded.text, "locale": WebEmbed.locale],
            messages: ["rendered", "share", "height", "ai"],
            background: UIColor(hex: "#f5f5f7"),
            scrolls: false,
            onMessage: { name, body, webView in
                switch name {
                case "rendered": showPage()
                case "height":
                    if let value = (body as? NSNumber)?.doubleValue, value > 0 { height = value }
                case "share": Self.share(body, from: webView)
                case "ai": onAsk((body as? [String: Any])?["ask"] as? String)
                default: break
                }
            },
            onFailure: showPage
        )
        .frame(height: rendered && height > 0 ? height : 480)
        .opacity(rendered ? 1 : 0)
        .overlay(alignment: .top) {
            if !rendered {
                ProgressView("Preparing your analysis…")
                    .tint(Theme.ink)
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.top, 80)
            }
        }
        .environment(\.colorScheme, .light)
        .screen("analytics")
    }

    private func showPage() {
        withAnimation(.easeOut(duration: 0.2)) { rendered = true }
    }

    /// A card's image (made by the web's Share.vue) in the share sheet.
    @MainActor
    private static func share(_ body: Any, from webView: WKWebView) {
        guard let body = body as? [String: Any],
              let base64 = body["data"] as? String,
              let data = Data(base64Encoded: base64) else { return }
        let name = (body["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "whatsanalyze.png"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            name.replacingOccurrences(of: "/", with: "-")
        )
        guard (try? data.write(to: url, options: .atomic)) != nil else { return }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = webView
        sheet.popoverPresentationController?.sourceRect = CGRect(
            x: webView.bounds.midX, y: webView.bounds.midY, width: 1, height: 1
        )
        var presenter = webView.window?.rootViewController
        while let next = presenter?.presentedViewController { presenter = next }
        presenter?.present(sheet, animated: true)
    }
}
