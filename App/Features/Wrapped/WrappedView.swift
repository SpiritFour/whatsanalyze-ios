import ChatKit
import SwiftUI
import UIKit

/// The Wrapped story: the web app's own story (WebEmbed, `wrapped.html`)
/// full screen, so it looks and plays exactly as on whatsanalyze.com. The
/// app decides who may watch it: three different chats free, then Pro.
/// Before a free story is used, it says so and waits to be asked.
struct WrappedView: View {
    let loaded: ChatLibrary.LoadedChat
    /// The last slide's AI button ("their year", `ask` is `year`): the story
    /// closes and this opens the app's AI screen. Without it, the button
    /// links to the website.
    var onAsk: ((_ ask: String?) -> Void)?

    @Environment(ChatLibrary.self) private var library
    @Environment(Store.self) private var store
    @Environment(WebPro.self) private var webPro
    @Environment(\.dismiss) private var dismiss
    @State private var unlocked = false
    @State private var showingPaywall = false

    private var fingerprint: String? { loaded.saved.fingerprint }
    /// Watching costs nothing: Pro, or this chat was unwrapped before.
    private var isFree: Bool {
        store.access.isPro || fingerprint.map { store.access.wrappedChats.contains($0) } == true
    }
    private var mayWatch: Bool { store.access.allows(.wrapped(chatFingerprint: fingerprint)) }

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
                        "isSample": loaded.isSample,
                        "memory": library.memory(loaded.saved.id).map { $0 as Any } ?? NSNull(),
                        "pro": store.access.isPro,
                    ],
                    // "Unwrap another chat" and the like leave the story.
                    messages: ["close", "memory", "unlock"] + (onAsk == nil ? [] : ["ai"]),
                    background: UIColor(hex: "#0d1418"),
                    scrolls: false,
                    onMessage: { name, body, _ in
                        switch name {
                        case "close": dismiss()
                        case "unlock": showingPaywall = true
                        case "memory":
                            if let json = body as? String { library.saveMemory(json, for: loaded.saved.id) }
                        case "ai":
                            onAsk?((body as? [String: Any])?["ask"] as? String)
                            dismiss()
                        default: break
                        }
                    },
                    update: (key: AnyHashable(store.access.isPro), request: ["pro": store.access.isPro]),
                    // The AI cards, the picture and the story's link.
                    replyHandlers: ["cloud": CloudAI(store: store, webPro: webPro)]
                )
                .ignoresSafeArea()
            } else if mayWatch {
                start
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
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        // Also when Pro is confirmed after the story opened (StoreKit answers
        // after launch) or bought from the paywall: no free story is used.
        .onChange(of: isFree, initial: true) { _, free in
            if free {
                showingPaywall = false
                unlocked = true
            }
        }
        .sheet(isPresented: $showingPaywall) {
            NavigationStack { PaywallView(reason: "Unwrap as many chats as you like", source: "wrapped") }
                .preferredColorScheme(.light)
        }
        .screen("wrapped")
    }

    /// Plays it, counting it against the free stories if it is not free.
    private func play() {
        store.markWrapped(chatFingerprint: fingerprint)
        unlocked = true
    }

    /// A free story is about to be used: say so first.
    private var start: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("🎁").font(.system(size: 72))
            Text("Unwrap “\(loaded.saved.title)”")
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text("This uses 1 of your \(store.access.freeWrappedLeft) free Wrapped stories. Watching it again later stays free.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.inkInvertMuted)
            Button("Unwrap it", action: play)
                .buttonStyle(AccentPillButtonStyle())
                .padding(.top, 8)
            Button("Unlimited stories with Pro") { showingPaywall = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentLight)
            Spacer()
        }
        .foregroundStyle(Theme.inkInvert)
        .padding(32)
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
