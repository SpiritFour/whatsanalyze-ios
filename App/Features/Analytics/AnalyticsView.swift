import ChatKit
import SwiftUI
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
            AnalyticsWebView(text: loaded.text, onRendered: {
                withAnimation(.easeOut(duration: 0.2)) { rendered = true }
            })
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
}

/// The web view showing `analytics.html` for one chat.
private struct AnalyticsWebView: UIViewRepresentable {
    let text: String
    let onRendered: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        guard let root = WebEmbed.bundleRoot else { return WKWebView() }
        let configuration = WebEmbed.configuration(
            root: root, handler: context.coordinator, messages: ["ready", "rendered", "share"]
        )
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = UIColor(hex: "#f5f5f7")
        webView.scrollView.backgroundColor = UIColor(hex: "#f5f5f7")
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.webView = webView
        webView.load(URLRequest(url: URL(string: "\(WebEmbed.scheme)://app/analytics.html")!))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        let parent: AnalyticsWebView
        weak var webView: WKWebView?

        init(parent: AnalyticsWebView) {
            self.parent = parent
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "ready":
                Task { await show() }
            case "rendered":
                parent.onRendered()
            case "share":
                share(message.body)
            default:
                break
            }
        }

        private func show() async {
            let request: [String: Any] = [
                "text": parent.text,
                "locale": Locale.current.language.languageCode?.identifier ?? "en",
            ]
            do {
                _ = try await webView?.callAsyncJavaScript(
                    "return await window.WhatsAnalyzeAnalytics.show(request)",
                    arguments: ["request": request],
                    contentWorld: .page
                )
            } catch {
                // Better an empty page than a spinner that never ends.
                parent.onRendered()
            }
        }

        /// A card's image (made by the web's Share.vue) in the share sheet.
        private func share(_ body: Any) {
            guard let body = body as? [String: Any],
                  let base64 = body["data"] as? String,
                  let data = Data(base64Encoded: base64),
                  let webView else { return }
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

        /// The page never navigates away inside the app; website links open in Safari.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.scheme == WebEmbed.scheme { return .allow }
            if url.scheme?.hasPrefix("http") == true { await UIApplication.shared.open(url) }
            return .cancel
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, url.scheme?.hasPrefix("http") == true {
                UIApplication.shared.open(url)
            }
            return nil
        }
    }
}
