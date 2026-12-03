import ChatKit
import SwiftUI
import UIKit

/// The AI reading of a chat: the website's AI chat analysis (WebEmbed,
/// `ai.html`: its questions, its two ways to run, its report and coach).
/// - The anonymized cloud AI, as on the website (`CloudAI`): the free
///   preview, or with Pro (App Store or website) the full reading and the
///   coach. Only the anonymized excerpts leave the iPhone, and the page
///   shows exactly what they are before anything is sent.
/// - Apple's on-device model (`OnDeviceModel`), the private option: nothing
///   leaves the iPhone. (A debug build can pick Private Cloud Compute in
///   Settings instead, and then says so here.)
/// The latest reading is kept with the chat.
struct AIView: View {
    let loaded: ChatLibrary.LoadedChat
    /// The question to start with, as the website's AI page takes `?ask=`
    /// (the analysis' AI chips and lenses, Wrapped's last slide): a
    /// ready-made question's id, or `year`. The latest reading is shown
    /// instead only if it answered that question.
    var ask: String? = nil
    /// The website's AI tool this was opened as: "what-to-reply" (the coach
    /// opens on reply help) or "same-fight-again".
    var tool: String? = nil

    @Environment(ChatLibrary.self) private var library
    @Environment(Store.self) private var store
    @Environment(WebPro.self) private var webPro
    @State private var cloud: CloudAI?
    @State private var showingPaywall = false
    @State private var model = OnDeviceModel()
    @State private var reading: String?
    @State private var loadedReading = false
    @State private var busy = false
    @State private var failure: String?
    @State private var resets = 0

    var body: some View {
        Group {
            // The cloud AI runs on any iPhone; the page says when Apple's
            // model can't (onDevice).
            if loadedReading { page } else { ProgressView() }
        }
        .background(Theme.surfaceLight.ignoresSafeArea())
        .navigationTitle("AI reading")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
        .toolbar {
            if reading != nil, !busy {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New reading", systemImage: "arrow.counterclockwise") {
                        reading = nil
                        resets += 1
                    }
                }
            }
        }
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
        .alert("The reading didn't finish", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failure ?? "")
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
            cloud = CloudAI(store: store, webPro: webPro)
            let saved = library.reading(loaded.saved.id)
            reading = ask == nil || Self.askedPreset(saved) == ask ? saved : nil
            loadedReading = true
        }
        .screen("ai")
    }

    private var page: some View {
        EmbedWebView(
            page: "ai.html",
            object: "WhatsAnalyzeAI",
            request: [
                "text": loaded.text,
                "locale": WebEmbed.locale,
                "report": reading.map { $0 as Any } ?? NSNull(),
                "ask": ask.map { $0 as Any } ?? NSNull(),
                "tool": tool.map { $0 as Any } ?? NSNull(),
                "pro": store.access.isPro,
                "onDevice": Self.onDeviceState,
            ],
            messages: ["report", "busy", "failed", "stop", "unlock"],
            background: UIColor(hex: "#f5f5f7"),
            onMessage: { name, body, _ in
                switch name {
                case "report":
                    if let json = body as? String {
                        reading = json
                        library.saveReading(json, for: loaded.saved.id)
                    }
                case "busy":
                    busy = (body as? Bool) ?? false
                case "failed":
                    failure = Self.explain(body as? [String: Any])
                case "unlock":
                    showingPaywall = true
                default:
                    break
                }
            },
            // A new reading, or Pro bought or unlocked while it is open.
            update: (key: AnyHashable([resets, store.access.isPro ? 1 : 0]), request: ["reset": resets, "pro": store.access.isPro]),
            replyHandlers: cloud.map { ["llm": model, "cloud": $0] } ?? ["llm": model]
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

    /// The ready-made question a kept reading answered (`asked.preset`).
    private static func askedPreset(_ reading: String?) -> String? {
        guard let data = reading?.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (json["asked"] as? [String: Any])?["preset"] as? String
    }

    /// What went wrong, in the app's words (the site's speak of its cloud AI).
    private static func explain(_ failure: [String: Any]?) -> String {
        let key = failure?["key"] as? String ?? "local"
        let message = failure?["message"] as? String ?? ""
        if key == "no_messages" { return String(localized: "There are no text messages to read in this chat.") }
        if key == "local_invalid" {
            return String(localized: "The on-device AI got confused by this chat. Try again; a question of your own sometimes helps.")
        }
        if message.contains("guardrail") {
            return String(localized: "Apple's on-device model declined to read this chat, which can happen with sensitive topics. Try again, or ask a different question.")
        }
        if message.contains("unsupported language") {
            return String(localized: "Apple's on-device model doesn't read this chat's language yet.")
        }
        return String(localized: "The on-device AI couldn't finish. Try again.")
    }
}
