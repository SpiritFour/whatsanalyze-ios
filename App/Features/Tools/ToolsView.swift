import ChatKit
import SwiftUI
import UIKit

/// The website's tools that work on the device (whatsanalyze.com/tools), for
/// the open chat. Each is the site's own tool page (WebEmbed, `tools.html`),
/// showing its results; the AI tools are left out, as they need the
/// website's backend.
enum ChatTool: String, CaseIterable, Identifiable {
    case messageCounter = "message-counter"
    case wordCounter = "word-counter"
    case chatHeatmap = "chat-heatmap"
    case inactivity
    case losingInterest = "losing-interest"
    case alwaysTextingFirst = "always-texting-first"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .messageCounter: "Message counter"
        case .wordCounter: "Word counter"
        case .chatHeatmap: "Activity heatmap"
        case .inactivity: "Inactivity report"
        case .losingInterest: "Losing interest?"
        case .alwaysTextingFirst: "Always texting first?"
        }
    }

    var subtitle: LocalizedStringKey {
        switch self {
        case .messageCounter: "Messages, lines and the busiest day"
        case .wordCounter: "Words, vocabulary and the most used ones"
        case .chatHeatmap: "When you write, hour by hour"
        case .inactivity: "Silences, reply times and who answers"
        case .losingInterest: "What the last weeks of the chat show"
        case .alwaysTextingFirst: "Who starts, and how fast each replies"
        }
    }

    var systemImage: String {
        switch self {
        case .messageCounter: "number"
        case .wordCounter: "textformat.abc"
        case .chatHeatmap: "clock"
        case .inactivity: "hourglass"
        case .losingInterest: "heart.slash"
        case .alwaysTextingFirst: "arrow.uturn.right"
        }
    }

    /// The website's colours for these tools (`composables/useSiteNav.ts`).
    var tint: Color {
        switch self {
        case .messageCounter: Color(hex: "#fbbf24")
        case .wordCounter: Color(hex: "#c084fc")
        case .chatHeatmap: Color(hex: "#38bdf8")
        case .inactivity: Color(hex: "#21a68d")
        case .losingInterest: Color(hex: "#f472b6")
        case .alwaysTextingFirst: Color(hex: "#2dd4bf")
        }
    }
}

/// The list of tools for one chat.
struct ToolsView: View {
    let loaded: ChatLibrary.LoadedChat

    var body: some View {
        List {
            Section {
                ForEach(ChatTool.allCases) { tool in
                    NavigationLink {
                        ToolView(tool: tool, loaded: loaded)
                    } label: {
                        ToolRow(title: tool.title, subtitle: tool.subtitle, systemImage: tool.systemImage, tint: tool.tint)
                    }
                    .listRowBackground(Theme.surfaceWhite)
                }
            } header: {
                Text("Analyse")
            }

            Section {
                NavigationLink {
                    CourtPDFView(loaded: loaded)
                } label: {
                    ToolRow(
                        title: "Court transcript PDF",
                        subtitle: "Evidence or proof of a relationship: a verbatim, fingerprinted transcript",
                        systemImage: "building.columns",
                        tint: Color(hex: "#818cf8")
                    )
                }
                .listRowBackground(Theme.surfaceWhite)
            } header: {
                Text("Documents")
            } footer: {
                Text("Everything is worked out on this iPhone; the chat never leaves it.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surfaceLight.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .environment(\.colorScheme, .light)
        .navigationTitle("Tools")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
    }
}

private struct ToolRow: View {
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
    }

    private func showPage() {
        withAnimation(.easeOut(duration: 0.2)) { rendered = true }
    }
}
