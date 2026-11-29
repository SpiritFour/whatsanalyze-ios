import ChatKit
import SwiftUI
import WebKit

/// The Wrapped story: the web app's own story (WebEmbed, `wrapped.html`)
/// full screen, so it looks and plays exactly as on whatsanalyze.com. The
/// app decides who may watch it: three different chats free, then Pro.
struct WrappedView: View {
    let loaded: ChatLibrary.LoadedChat

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var unlocked = false
    @State private var showingPaywall = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.surfaceDark.ignoresSafeArea()

            if unlocked {
                WrappedWebView(text: loaded.text, title: loaded.saved.title, onClose: { dismiss() })
                    .ignoresSafeArea()
            } else {
                gate
            }

            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.black.opacity(0.35), in: .circle)
                .padding(.trailing, 16)
                .padding(.top, 22)
        }
        .onAppear(perform: checkAccess)
        .sheet(isPresented: $showingPaywall, onDismiss: checkAccess) {
            NavigationStack { PaywallView(reason: "Unwrap as many chats as you like") }
        }
    }

    /// Three different chats for free, then Pro (`Feature.freeWrappedChats`).
    private func checkAccess() {
        guard !unlocked else { return }
        let fingerprint = loaded.chat.fingerprint
        if store.access.allows(.wrapped(chatFingerprint: fingerprint)) {
            store.markWrapped(chatFingerprint: fingerprint)
            unlocked = true
        }
    }

    private var gate: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("🎁").font(.system(size: 72))
            Text("You've unwrapped your \(Feature.freeWrappedChats) free chats")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text("Those stay free to replay. Get Pro to unwrap every other chat.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.inkInvertMuted)
            Button("Get Pro") { showingPaywall = true }
                .buttonStyle(AccentPillButtonStyle())
                .padding(.top, 8)
            Spacer()
        }
        .foregroundStyle(Theme.inkInvert)
        .padding(32)
    }
}

/// The web view playing `wrapped.html` for one chat.
private struct WrappedWebView: UIViewRepresentable {
    let text: String
    let title: String
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        guard let root = WebEmbed.bundleRoot else { return WKWebView() }
        let configuration = WebEmbed.configuration(root: root, handler: context.coordinator, messages: ["ready", "close"])
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = UIColor(hex: "#0d1418")
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.isScrollEnabled = false
        webView.uiDelegate = context.coordinator
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView
        webView.load(URLRequest(url: URL(string: "\(WebEmbed.scheme)://app/wrapped.html")!))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate {
        let parent: WrappedWebView
        weak var webView: WKWebView?

        init(parent: WrappedWebView) {
            self.parent = parent
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            switch message.name {
            case "ready":
                Task { await show() }
            case "close":
                parent.onClose()
            default:
                break
            }
        }

        private func show() async {
            let request: [String: Any] = [
                "text": parent.text,
                "title": parent.title,
                "locale": Locale.current.language.languageCode?.identifier ?? "en",
                "isSample": false,
            ]
            _ = try? await webView?.callAsyncJavaScript(
                "return await window.WhatsAnalyzeWrapped.show(request)",
                arguments: ["request": request],
                contentWorld: .page
            )
        }

        /// Links to the website (target=_blank) open in Safari.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url, url.scheme?.hasPrefix("http") == true {
                UIApplication.shared.open(url)
            }
            return nil
        }

        /// The story never navigates away inside the app.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .cancel }
            if url.scheme == WebEmbed.scheme { return .allow }
            if url.scheme?.hasPrefix("http") == true { await UIApplication.shared.open(url) }
            return .cancel
        }
    }
}
