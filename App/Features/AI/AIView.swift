import ChatKit
import SwiftUI
import UIKit

/// The AI reading of a chat, on the device: the website's AI chat analysis
/// (WebEmbed, `ai.html`: its questions, its reading in parts, its report),
/// with Apple's on-device model (`OnDeviceModel`) doing the reading. Nothing
/// leaves the iPhone. The latest reading is kept with the chat.
struct AIView: View {
    let loaded: ChatLibrary.LoadedChat
    /// The question to start with, as the website's AI page takes `?ask=`
    /// (the analysis' AI chips and lenses, Wrapped's last slide): a
    /// ready-made question's id, or `year`. The latest reading is shown
    /// instead only if it answered that question.
    var ask: String? = nil

    @Environment(ChatLibrary.self) private var library
    @State private var model = OnDeviceModel()
    @State private var reading: String?
    @State private var loadedReading = false
    @State private var busy = false
    @State private var failure: String?
    @State private var resets = 0

    var body: some View {
        Group {
            switch OnDeviceModel.availability {
            case .available:
                if loadedReading { page } else { ProgressView() }
            case .notEnabled:
                unavailable("Turn on Apple Intelligence", "The reading uses Apple's on-device model. Turn on Apple Intelligence in Settings, then come back.", showSettings: true)
            case .notReady:
                unavailable("Apple Intelligence is getting ready", "The on-device model is still downloading. Try again in a little while.", showSettings: false)
            case .notEligible:
                unavailable("Not on this iPhone", "The AI reading needs an iPhone that runs Apple Intelligence (iPhone 15 Pro or newer).", showSettings: false)
            case .unavailable:
                unavailable("The on-device AI isn't available", "Apple's on-device model can't run right now. Try again later.", showSettings: false)
            }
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
        .task {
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
            ],
            messages: ["report", "busy", "failed", "stop"],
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
                default:
                    break
                }
            },
            update: (key: AnyHashable(resets), request: ["reset": resets]),
            replyHandlers: ["llm": model]
        )
        .ignoresSafeArea(edges: .bottom)
    }

    private func unavailable(_ title: LocalizedStringKey, _ text: LocalizedStringKey, showSettings: Bool) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: "apple.intelligence")
        } description: {
            Text(text)
        } actions: {
            if showSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { UIApplication.shared.open(url) }
            }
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
