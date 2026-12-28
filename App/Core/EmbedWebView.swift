import SwiftUI
import UIKit
import WebKit

/// One of the bundled web pages (`analytics.html`, `wrapped.html`) on screen,
/// showing one chat. The page posts `ready` once its code runs; the view then
/// calls `window.<object>.show(request)`. If the web content process dies (the
/// system reclaims its memory, a very large chat), the page is loaded and
/// shown again instead of staying blank.
///
/// A page that changes with the app's state (the PDF preview) gets
/// `window.<object>.update(request)` once shown and whenever `update`'s key
/// changes.
struct EmbedWebView: UIViewRepresentable {
    /// The page in the bundled `WebEmbed` folder.
    let page: String
    /// The page's global with a `show(request)` function.
    let object: String
    let request: [String: Any]
    /// Messages the page posts besides `ready`; they go to `onMessage`.
    var messages: [String] = []
    var background: UIColor
    var scrolls = true
    var onMessage: @MainActor (_ name: String, _ body: Any, _ webView: WKWebView) -> Void = { _, _, _ in }
    /// `show` threw: better an empty page than a spinner that never ends.
    var onFailure: @MainActor () -> Void = {}
    /// Sent to `window.<object>.update(request)` whenever `key` changes.
    var update: (key: AnyHashable, request: [String: Any])?
    /// Besides `share` (ShareBridge), which every page has.
    /// Messages the page awaits an answer to (`postMessage` returns a promise).
    var replyHandlers: [String: any WKScriptMessageHandlerWithReply] = [:]

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        guard let root = WebEmbed.bundleRoot else { return WKWebView() }
        let configuration = WebEmbed.configuration(root: root, handler: context.coordinator, messages: ["ready"] + messages)
        for (name, handler) in replyHandlers.merging([ShareBridge.name: ShareBridge.shared], uniquingKeysWith: { mine, _ in mine }) {
            configuration.userContentController.addScriptMessageHandler(handler, contentWorld: .page, name: name)
        }
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        if !scrolls {
            webView.scrollView.contentInsetAdjustmentBehavior = .never
            webView.scrollView.isScrollEnabled = false
        }
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.webView = webView
        webView.load(URLRequest(url: WebEmbed.url(page)))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sendUpdate()
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        var parent: EmbedWebView
        weak var webView: WKWebView?
        private var isShown = false
        private var sentKey: AnyHashable?

        init(parent: EmbedWebView) {
            self.parent = parent
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "ready" {
                Task { await show() }
            } else if let webView {
                parent.onMessage(message.name, message.body, webView)
            }
        }

        private func show() async {
            guard let webView else { return }
            do {
                _ = try await webView.callAsyncJavaScript(
                    "return await window[object].show(request)",
                    arguments: ["object": parent.object, "request": parent.request],
                    contentWorld: .page
                )
                isShown = true
                sendUpdate()
            } catch {
                parent.onFailure()
            }
        }

        /// The latest `update`, once the page is shown, if not sent yet.
        func sendUpdate() {
            guard isShown, let webView, let update = parent.update, update.key != sentKey else { return }
            sentKey = update.key
            Task {
                _ = try? await webView.callAsyncJavaScript(
                    "return await window[object].update(request)",
                    arguments: ["object": parent.object, "request": update.request],
                    contentWorld: .page
                )
            }
        }

        /// The page posts `ready` again once reloaded, and is shown again.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            isShown = false
            sentKey = nil
            webView.reload()
        }

        /// The page never navigates away inside the app; website links open in Safari.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.scheme == WebEmbed.scheme { return .allow }
            if url.scheme?.hasPrefix("http") == true { await UIApplication.shared.open(url) }
            return .cancel
        }

        /// Links with target=_blank.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, url.scheme?.hasPrefix("http") == true {
                UIApplication.shared.open(url)
            }
            return nil
        }
    }
}
