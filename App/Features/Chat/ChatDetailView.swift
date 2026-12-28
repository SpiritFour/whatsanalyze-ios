import ChatKit
import SwiftUI

/// A saved chat, as the website's results page has it: Statistics and AI
/// analysis as two tabs. Under Statistics, who and how much, what can be made
/// of the chat (Wrapped, a PDF, a reply, the tools), then its analysis, all
/// in one scroll.
struct ChatDetailView: View {
    let id: UUID

    private enum Tab { case statistics, ai }
    private enum Sheet: String, Identifiable {
        case whoAreYou, known
        var id: String { rawValue }
    }

    @Environment(ChatLibrary.self) private var library
    @Environment(Store.self) private var store
    @State private var loaded: ChatLibrary.LoadedChat?
    @State private var failure: String?
    @State private var tab = Tab.statistics
    @State private var sheet: Sheet?
    @State private var showingWrapped = false
    /// The AI screen, opened from the analysis or Wrapped with a question.
    @State private var aiQuestion: AIQuestion?
    /// Asked on Wrapped's last slide: opened once the story has closed.
    @State private var askAfterWrapped: AIQuestion?

    var body: some View {
        Group {
            if let failure {
                ContentUnavailableView("Couldn't open this chat", systemImage: "exclamationmark.bubble", description: Text(failure))
            } else {
                VStack(spacing: 0) {
                    Picker(selection: $tab) {
                        Text("Statistics", tableName: "Hub").tag(Tab.statistics)
                        Text("AI analysis", tableName: "Hub").tag(Tab.ai)
                    } label: {
                        EmptyView()
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .disabled(loaded == nil)

                    // Statistics stays where it is, scrolled and drawn, behind
                    // the AI tab.
                    ZStack {
                        statistics
                            .opacity(tab == .statistics ? 1 : 0)
                            .accessibilityHidden(tab != .statistics)
                        if tab == .ai, let loaded {
                            AIView(loaded: loaded, embedded: true)
                        }
                    }
                }
            }
        }
        .toolbar {
            if let chat = library.chat(id: id), tab == .statistics {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { sheet = .whoAreYou } label: {
                            Label { Text("Which one is you?", tableName: "Hub") } icon: { Image(systemName: "person.crop.circle") }
                        }
                        .disabled(chat.participants.isEmpty)
                        Button { sheet = .known } label: {
                            Label { Text("What we know so far", tableName: "Hub") } icon: { Image(systemName: "sparkles") }
                        }
                    } label: {
                        Label { Text("More", tableName: "Hub") } icon: { Image(systemName: "ellipsis") }
                    }
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            if let chat = library.chat(id: id) {
                switch sheet {
                case .whoAreYou: WhoAreYouView(chat: chat)
                case .known: KnownFactsView(chat: chat)
                }
            }
        }
        .background(Theme.surfaceLight.ignoresSafeArea())
        .navigationTitle(library.chat(id: id)?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
        .fullScreenCover(isPresented: $showingWrapped, onDismiss: {
            if let ask = askAfterWrapped {
                askAfterWrapped = nil
                aiQuestion = ask
            }
        }) {
            if let loaded {
                WrappedView(loaded: loaded) { ask in
                    askAfterWrapped = AIQuestion(ask: ask)
                }
            }
        }
        .navigationDestination(item: $aiQuestion) { question in
            if let loaded {
                AIView(loaded: loaded, ask: question.ask)
            }
        }
        .task(id: id) {
            // The task runs again whenever the screen reappears (back from
            // the AI screen, the PDF, the tools). The chat is open already:
            // loading it again would rebuild what is on screen.
            guard loaded?.saved.id != id else { return }
            do {
                let chat = try await library.load(id)
                loaded = chat
                // Asked once, when the chat is first opened.
                if library.memory(id) == nil, !chat.isSample, chat.saved.participants.count > 1 {
                    library.updateMemory(id) { _ in }
                    sheet = .whoAreYou
                }
            } catch {
                failure = error.localizedDescription
            }
        }
        .screen("chat")
    }

    private var statistics: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let saved = loaded?.saved ?? library.chat(id: id) {
                    ChatHeader(chat: saved)
                }
                actions
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if let loaded {
                AnalyticsView(loaded: loaded) { ask in
                    aiQuestion = AIQuestion(ask: ask)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 240)
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                showingWrapped = true
            } label: {
                WrappedCard(note: wrappedNote)
            }
            .buttonStyle(.plain)
            .disabled(loaded == nil)

            HStack(spacing: 10) {
                NavigationLink {
                    if let loaded { PDFToolView(loaded: loaded) }
                } label: {
                    ActionCard(title: "PDF", text: "Chat book or court transcript", systemImage: "doc.richtext", tint: Color(hex: "#34d399"))
                }
                NavigationLink {
                    if let loaded { AIView(loaded: loaded, tool: ChatTool.whatToReply.rawValue) }
                } label: {
                    ActionCard(title: LocalizedStringKey(String(localized: "Help me reply", table: "Hub")), text: ChatTool.whatToReply.subtitle, systemImage: ChatTool.whatToReply.systemImage, tint: ChatTool.whatToReply.tint)
                }
                NavigationLink {
                    if let loaded { ToolsView(loaded: loaded) }
                } label: {
                    ActionCard(title: "Tools", text: "Counters, heatmap, who texts first", systemImage: "square.grid.2x2", tint: Color(hex: "#38bdf8"))
                }
            }
            // All as tall as the tallest: a title can take two lines.
            .fixedSize(horizontal: false, vertical: true)
            .buttonStyle(.plain)
            .disabled(loaded == nil)

            NavigationLink {
                if let loaded { ChatVideoView(loaded: loaded) }
            } label: {
                VideoCard()
            }
            .buttonStyle(.plain)
            .disabled(loaded == nil)
        }
    }

    /// What watching it costs: nothing with Pro or for a chat already
    /// unwrapped, otherwise one of the free stories.
    private var wrappedNote: LocalizedStringKey {
        let fingerprint = loaded?.saved.fingerprint ?? library.chat(id: id)?.fingerprint
        let access = store.access
        if access.isPro { return "Your chat's story, slide by slide" }
        if let fingerprint, access.wrappedChats.contains(fingerprint) { return "Watch it again — free" }
        if access.freeWrappedLeft == 0 { return "Pro: your free stories are used" }
        return "\(access.freeWrappedLeft) of \(Feature.freeWrappedChats) free stories left"
    }
}

/// The AI screen opened for a question, as the website's AI page is linked
/// with `?ask=`: a ready-made question's id (`into`, `effort`, …), `year`
/// from Wrapped, or none. Each opening is its own, so the same question can
/// be asked again.
struct AIQuestion: Hashable, Identifiable {
    let id = UUID()
    let ask: String?
}

/// The chat's avatar, people, size and time span.
private struct ChatHeader: View {
    let chat: SavedChat

    var body: some View {
        HStack(spacing: 14) {
            ChatAvatar(title: chat.title, isGroup: chat.isGroup, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(chat.title)
                    .font(.title3.bold())
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(chat.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(2)
                if let media = chat.mediaSummary {
                    Text(media)
                        .font(.caption)
                        .foregroundStyle(Theme.inkMuted)
                        .lineLimit(2)
                }
                if let details = chat.rangeAndSize {
                    Text(details)
                        .font(.caption)
                        .foregroundStyle(Theme.inkFaint)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// The big card that plays the Wrapped story, in the story's dark look.
private struct WrappedCard: View {
    let note: LocalizedStringKey

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "gift.fill")
                .font(.title2)
                .foregroundStyle(Theme.accentLight)
                .frame(width: 48, height: 48)
                .background(.white.opacity(0.08), in: .rect(cornerRadius: Theme.radiusMedium))
            VStack(alignment: .leading, spacing: 3) {
                Text("Play your Wrapped")
                    .font(.headline)
                Text(note)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkInvertMuted)
            }
            Spacer(minLength: 0)
            Image(systemName: "play.circle.fill")
                .font(.title)
                .foregroundStyle(Theme.accentLight)
        }
        .foregroundStyle(Theme.inkInvert)
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: Theme.radiusXL)
                .fill(LinearGradient(colors: [Theme.surfaceDark, Theme.accentDark], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .contentShape(.rect(cornerRadius: Theme.radiusXL))
    }
}

/// The chat as a video: the moments the on-device AI picks, with captions.
private struct VideoCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "film")
                .font(.title2)
                .foregroundStyle(Color(hex: "#f472b6"))
                .frame(width: 48, height: 48)
                .background(Color(hex: "#f472b6").opacity(0.14), in: .rect(cornerRadius: Theme.radiusMedium))
            VStack(alignment: .leading, spacing: 3) {
                Text("Video of the chat")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text("The moments, captioned on this iPhone")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkFaint)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceWhite, in: .rect(cornerRadius: Theme.radiusLarge))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLarge).strokeBorder(Theme.border))
        .contentShape(.rect(cornerRadius: Theme.radiusLarge))
    }
}

/// A smaller card: PDF, Tools.
private struct ActionCard: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: systemImage)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.14), in: .rect(cornerRadius: Theme.radiusSmall))
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(text)
                .font(.caption2)
                .foregroundStyle(Theme.inkMuted)
                .lineLimit(3, reservesSpace: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.surfaceWhite, in: .rect(cornerRadius: Theme.radiusLarge))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLarge).strokeBorder(Theme.border))
        .contentShape(.rect(cornerRadius: Theme.radiusLarge))
    }
}
