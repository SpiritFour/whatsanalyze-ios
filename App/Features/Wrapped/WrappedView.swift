import ChatKit
import SwiftUI
import UIKit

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
                EmbedWebView(
                    page: "wrapped.html",
                    object: "WhatsAnalyzeWrapped",
                    request: [
                        "text": loaded.text,
                        "title": loaded.saved.title,
                        "locale": WebEmbed.locale,
                        "isSample": false,
                    ],
                    // "Unwrap another chat" and the like leave the story.
                    messages: ["close"],
                    background: UIColor(hex: "#0d1418"),
                    scrolls: false,
                    onMessage: { name, _, _ in
                        if name == "close" { dismiss() }
                    }
                )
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
        let fingerprint = loaded.saved.fingerprint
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
