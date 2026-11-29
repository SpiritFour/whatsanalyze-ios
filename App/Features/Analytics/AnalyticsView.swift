import ChatKit
import SwiftUI
import UIKit
import WebKit

/// The analysis of a chat: the web app's own results page (WebEmbed,
/// `analytics.html`, the cards of `components/charts/Results.vue`), so the
/// charts, highlights and clouds look exactly as on whatsanalyze.com. The
/// app's navigation and bottom bars stay native around it.
struct AnalyticsView: View {
    let loaded: ChatLibrary.LoadedChat

    @State private var rendered = false

    var body: some View {
        ZStack {
            Theme.surfaceLight.ignoresSafeArea()
            EmbedWebView(
                page: "analytics.html",
                object: "WhatsAnalyzeAnalytics",
                request: ["text": loaded.text, "locale": WebEmbed.locale],
                messages: ["rendered", "share"],
                background: UIColor(hex: "#f5f5f7"),
                onMessage: { name, body, webView in
                    switch name {
                    case "rendered": showPage()
                    case "share": Self.share(body, from: webView)
                    default: break
                    }
                },
                onFailure: showPage
            )
            .ignoresSafeArea(edges: .bottom)
            .opacity(rendered ? 1 : 0)

            if !rendered {
                ProgressView("Preparing your analysis…")
                    .tint(Theme.ink)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .environment(\.colorScheme, .light)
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
