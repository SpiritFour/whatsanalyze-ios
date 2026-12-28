import ChatKit
import SwiftUI
import UIKit

/// The website's AI pages (WebEmbed, `ai.html`), verbatim: the AI chat
/// analysis with its questions, its report and its coach, or "What should I
/// reply?".
/// - The anonymized cloud AI, as on the website (`CloudAI`): the free
///   preview, or with Pro (App Store or website) the full reading and the
///   coach. Only the anonymized excerpts leave the iPhone, and the page
///   shows exactly what they are before anything is sent.
/// - Apple's on-device model (`OnDeviceModel`), the private option: nothing
///   leaves the iPhone. (A debug build can pick Private Cloud Compute in
///   Settings instead, and then says so here.)
/// What the readings found is kept with the chat (`ChatMemory`).
struct AIView: View {
    /// nil for "What should I reply?" without a chat: a pasted message.
    let loaded: ChatLibrary.LoadedChat?
    /// The question to start with, as the website's AI page takes `?ask=`:
    /// a ready-made question's id, or `year`. Its latest reading is shown,
    /// if there is one.
    var ask: String? = nil
    /// The website's tool this was opened as: "what-to-reply" is a page of
    /// its own.
    var tool: String? = nil
    /// Shown as a tab of the chat's screen, which has its own title.
    var embedded = false

    @Environment(ChatLibrary.self) private var library
    @Environment(Store.self) private var store
    @Environment(WebPro.self) private var webPro
    @Environment(\.dismiss) private var dismiss
    @State private var cloud: CloudAI?
    @State private var showingPaywall = false
    @State private var model = OnDeviceModel()
    @State private var memory: String?
    @State private var busy = false
    @State private var resets = 0

    private static let replyTool = "what-to-reply"

    var body: some View {
        Group {
            if embedded {
                content
            } else {
                content
                    .navigationTitle(tool == Self.replyTool ? ChatTool.whatToReply.title : "AI reading")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
            }
        }
        .toolbar {
            if tool != Self.replyTool, !busy, ChatMemory(json: memory).hasReadings {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New reading", systemImage: "arrow.counterclockwise") { resets += 1 }
                }
            }
        }
        .screen(tool == Self.replyTool ? "tool_what-to-reply" : "ai")
    }

    private var content: some View {
        Group {
            // The cloud AI runs on any iPhone; the page says when Apple's
            // model can't (onDevice).
            if let cloud { page(cloud) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .background(Theme.surfaceLight.ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .safeAreaInset(edge: .top) {
            if AIModelChoice.current.leavesDevice {
                // Debug builds only (AIModelChoice.current).
                Label("Debug: reading with Private Cloud Compute. Excerpts leave this iPhone.", systemImage: "cloud")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if busy {
                Label("Keep WhatsAnalyze open — switching apps pauses the AI.", systemImage: "iphone")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
        }
        .onChange(of: busy) { _, busy in
            // A phone that locks pauses the model mid-reading.
            UIApplication.shared.isIdleTimerDisabled = busy
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        // "Unlock the full report" and the like: the app's own paywall.
        .sheet(isPresented: $showingPaywall) {
            NavigationStack {
                PaywallView(reason: LocalizedStringKey(String(localized: "The full AI reading and the coach, with WhatsAnalyze Pro", table: "CloudAI")))
            }
        }
        .task {
            guard cloud == nil else { return }
            memory = loaded.flatMap { library.memory($0.saved.id) }
            cloud = CloudAI(store: store, webPro: webPro)
        }
    }

    private func page(_ cloud: CloudAI) -> some View {
        EmbedWebView(
            page: "ai.html",
            object: "WhatsAnalyzeAI",
            request: [
                "text": loaded?.text ?? "",
                "title": loaded?.saved.title ?? "",
                "locale": WebEmbed.locale,
                "memory": memory.map { $0 as Any } ?? NSNull(),
                "ask": ask.map { $0 as Any } ?? NSNull(),
                "tool": tool.map { $0 as Any } ?? NSNull(),
                "pro": store.access.isPro,
                "onDevice": Self.onDeviceState,
                "sample": loaded?.isSample ?? false,
            ],
            messages: ["memory", "busy", "stop", "unlock", "close"],
            background: UIColor(hex: "#f5f5f7"),
            onMessage: { name, body, _ in
                switch name {
                case "memory":
                    if let json = body as? String, let loaded {
                        memory = json
                        library.saveMemory(json, for: loaded.saved.id)
                    }
                case "busy":
                    busy = (body as? Bool) ?? false
                case "unlock":
                    showingPaywall = true
                case "close":
                    // "Choose another chat": the library.
                    if loaded == nil { dismiss() } else { library.path = [] }
                default:
                    break
                }
            },
            // A new reading, or Pro bought or unlocked while it is open.
            update: (key: AnyHashable([resets, store.access.isPro ? 1 : 0]), request: ["reset": resets, "pro": store.access.isPro]),
            replyHandlers: ["llm": model, "cloud": cloud]
        )
        .ignoresSafeArea(edges: .bottom)
    }

    /// Can Apple's on-device model run, for the page's on-device card.
    private static var onDeviceState: String {
        switch OnDeviceModel.availability {
        case .available: "available"
        case .notEnabled: "notEnabled"
        case .notReady: "notReady"
        case .notEligible: "notEligible"
        case .unavailable: "unavailable"
        }
    }
}
