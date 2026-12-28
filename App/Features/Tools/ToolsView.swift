import ChatKit
import SwiftUI
import UIKit

/// The website's tools (whatsanalyze.com/tools, `composables/useSiteNav.ts`)
/// for the open chat, in the website's groups and order. Each opens what the
/// app has for it:
/// - the counting tools and situation pages: the site's own tool page
///   (WebEmbed, `tools.html`), showing its results;
/// - the AI chat analysis: the AI screen (`AIView`);
/// - the PDF tools: the PDF screen (`PDFToolView`). Court evidence and proof
///   of a relationship are the same court transcript, as on the website,
///   where both pages offer it.
///
/// The website's AI situation tools (New Year's resolutions, same fight
/// again) open the AI screen with their question picked, as their pages do;
/// "What should I reply?" is the website's own page.
enum ChatTool: String, CaseIterable, Identifiable {
    case aiChatAnalyzer = "ai-chat-analyzer"
    case inactivity
    case messageCounter = "message-counter"
    case wordCounter = "word-counter"
    case chatHeatmap = "chat-heatmap"
    case chatPDF = "whatsapp-to-pdf"
    case courtEvidence = "court-evidence"
    case proofOfRelationship = "proof-of-relationship"
    case voiceMessages = "voice-message-transcription"
    case sameFightAgain = "same-fight-again"
    case alwaysTextingFirst = "always-texting-first"
    case losingInterest = "losing-interest"
    case whatToReply = "what-to-reply"
    case newYearResolutions = "new-year-resolutions"

    var id: String { rawValue }

    /// The website's groups of tools (`useToolsNav`).
    enum Group: CaseIterable {
        case situations, analysis, pdf

        var title: LocalizedStringKey {
            switch self {
            case .analysis: "Analysis"
            case .pdf: "PDF"
            case .situations: "Situations"
            }
        }
    }

    /// What opens: the site's tool page, or one of the app's own screens.
    enum Screen {
        case webPage
        case ai
        /// The AI screen as one of the website's AI tools opens it.
        case aiTool(ask: String?)
        case pdf(PDFToolView.Document)
        case voice
    }

    var group: Group {
        switch self {
        case .aiChatAnalyzer, .inactivity, .messageCounter, .wordCounter, .chatHeatmap: .analysis
        case .chatPDF, .courtEvidence, .proofOfRelationship, .voiceMessages: .pdf
        case .newYearResolutions, .alwaysTextingFirst, .losingInterest, .sameFightAgain, .whatToReply: .situations
        }
    }

    var screen: Screen {
        switch self {
        case .aiChatAnalyzer: .ai
        // As the website's pages link the AI page (`?ask=`).
        case .sameFightAgain: .aiTool(ask: "better")
        case .newYearResolutions: .aiTool(ask: "newyear")
        case .whatToReply: .aiTool(ask: nil)
        case .chatPDF: .pdf(.chatBook)
        case .courtEvidence, .proofOfRelationship: .pdf(.court)
        case .voiceMessages: .voice
        case .inactivity, .messageCounter, .wordCounter, .chatHeatmap, .alwaysTextingFirst, .losingInterest: .webPage
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .aiChatAnalyzer: "AI chat analysis"
        case .messageCounter: "Message counter"
        case .wordCounter: "Word counter"
        case .chatHeatmap: "Activity heatmap"
        case .inactivity: "Inactivity report"
        case .chatPDF: "Chat to PDF"
        case .courtEvidence: "Court evidence"
        case .proofOfRelationship: "Proof of relationship"
        case .voiceMessages: LocalizedStringKey(String(localized: "Voice messages as text", table: "Voice"))
        case .losingInterest: "Losing interest?"
        case .alwaysTextingFirst: "Always texting first?"
        case .sameFightAgain: LocalizedStringKey(String(localized: "Same fight again?", table: "CloudAI"))
        case .whatToReply: LocalizedStringKey(String(localized: "What should I reply?", table: "CloudAI"))
        case .newYearResolutions: LocalizedStringKey(String(localized: "New Year's resolutions", table: "Hub"))
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .aiChatAnalyzer: "Ask what you want to know about this chat"
        case .messageCounter: "Messages, lines and the busiest day"
        case .wordCounter: "Words, vocabulary and the most used ones"
        case .chatHeatmap: "When you write, hour by hour"
        case .inactivity: "Silences, reply times and who answers"
        case .chatPDF: "The chat as a book, in the look you choose"
        case .courtEvidence: "A verbatim transcript for a court or a lawyer"
        case .proofOfRelationship: "Your history together, for a visa or an authority"
        case .voiceMessages: LocalizedStringKey(String(localized: "Write out what was said under each one in your PDF. Transcribed on this device in English, Spanish, German and many more languages: nothing is uploaded.", table: "Voice"))
        case .losingInterest: "What the last weeks of the chat show"
        case .alwaysTextingFirst: "Who starts, and how fast each replies"
        case .sameFightAgain: LocalizedStringKey(String(localized: "Why it keeps happening, and what to try", table: "CloudAI"))
        case .whatToReply: LocalizedStringKey(String(localized: "A calmer, clearer reply, in your voice", table: "CloudAI"))
        case .newYearResolutions: LocalizedStringKey(String(localized: "A list of resolutions for each of you and for you together, from what your chat really shows.", table: "Hub"))
        }
    }

    var systemImage: String {
        switch self {
        case .aiChatAnalyzer: "apple.intelligence"
        case .messageCounter: "number"
        case .wordCounter: "textformat.abc"
        case .chatHeatmap: "clock"
        case .inactivity: "hourglass"
        case .chatPDF: "doc.richtext"
        case .courtEvidence: "building.columns"
        case .proofOfRelationship: "heart.text.square"
        case .voiceMessages: "waveform"
        case .losingInterest: "heart.slash"
        case .alwaysTextingFirst: "arrow.uturn.right"
        case .sameFightAgain: "repeat"
        case .whatToReply: "text.bubble"
        case .newYearResolutions: "party.popper"
        }
    }

    /// The website's colours for these tools (`composables/useSiteNav.ts`).
    var tint: Color {
        switch self {
        case .aiChatAnalyzer: Color(hex: "#a78bfa")
        case .messageCounter: Color(hex: "#fbbf24")
        case .wordCounter: Color(hex: "#c084fc")
        case .chatHeatmap: Color(hex: "#38bdf8")
        case .inactivity: Color(hex: "#21a68d")
        case .chatPDF: Color(hex: "#34d399")
        case .courtEvidence: Color(hex: "#818cf8")
        case .proofOfRelationship: Color(hex: "#fb7185")
        case .voiceMessages: Color(hex: "#21a68d")
        case .losingInterest: Color(hex: "#f472b6")
        case .alwaysTextingFirst: Color(hex: "#2dd4bf")
        case .sameFightAgain: Color(hex: "#fb923c")
        case .whatToReply: Color(hex: "#60a5fa")
        case .newYearResolutions: Color(hex: "#facc15")
        }
    }

    /// The tools on offer today, in the website's order: the New Year's one
    /// leads from 20 December to 15 January (`utils/ai/questions.js`).
    static func offered(on date: Date = .now) -> [ChatTool] {
        let parts = Calendar.current.dateComponents([.month, .day], from: date)
        let day = (parts.month ?? 1) * 100 + (parts.day ?? 1)
        let rest = allCases.filter { $0 != .newYearResolutions }
        return day >= 1220 || day <= 115 ? [.newYearResolutions] + rest : rest
    }
}

/// The list of tools for one chat.
struct ToolsView: View {
    let loaded: ChatLibrary.LoadedChat

    var body: some View {
        List {
            ForEach(ChatTool.Group.allCases, id: \.self) { group in
                Section {
                    // Voice messages: only where the export brought some.
                    ForEach(ChatTool.offered().filter { $0.group == group && ($0 != .voiceMessages || (loaded.saved.media?.voice ?? 0) > 0) }) { tool in
                        NavigationLink {
                            destination(tool)
                        } label: {
                            ToolRow(title: tool.title, subtitle: tool.subtitle, systemImage: tool.systemImage, tint: tool.tint)
                        }
                        .accessibilityIdentifier("tool-\(tool.rawValue)")
                        .listRowBackground(Theme.surfaceWhite)
                    }
                } header: {
                    Text(group.title)
                } footer: {
                    if group == ChatTool.Group.allCases.last {
                        Text("Everything is worked out on this iPhone. The AI tools can also use the anonymized cloud AI, only when you choose it.", tableName: "CloudAI")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surfaceLight.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .environment(\.colorScheme, .light)
        .navigationTitle("Tools")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
        .screen("tools")
    }

    @ViewBuilder
    private func destination(_ tool: ChatTool) -> some View {
        switch tool.screen {
        case .webPage: ToolView(tool: tool, loaded: loaded)
        case .ai: AIView(loaded: loaded)
        case .aiTool(let ask): AIView(loaded: loaded, ask: ask, tool: tool.rawValue)
        case .pdf(let document): PDFToolView(loaded: loaded, document: document)
        case .voice: VoiceView(loaded: loaded)
        }
    }
}

struct ToolRow: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.12), in: .rect(cornerRadius: Theme.radiusSmall))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .padding(.vertical, 2)
    }
}

/// One tool's results: the site's tool page for this chat.
struct ToolView: View {
    let tool: ChatTool
    let loaded: ChatLibrary.LoadedChat

    @State private var rendered = false

    var body: some View {
        ZStack {
            Theme.surfaceLight.ignoresSafeArea()
            EmbedWebView(
                page: "tools.html",
                object: "WhatsAnalyzeTools",
                request: ["tool": tool.rawValue, "text": loaded.text, "locale": WebEmbed.locale],
                messages: ["rendered"],
                background: UIColor(hex: "#f5f5f7"),
                onMessage: { name, _, _ in
                    if name == "rendered" { showPage() }
                },
                onFailure: showPage
            )
            .ignoresSafeArea(edges: .bottom)
            .opacity(rendered ? 1 : 0)

            if !rendered {
                ProgressView("Working it out…")
                    .tint(Theme.ink)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .environment(\.colorScheme, .light)
        .navigationTitle(tool.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
        .screen("tool_\(tool.rawValue)")
    }

    private func showPage() {
        withAnimation(.easeOut(duration: 0.2)) { rendered = true }
    }
}
