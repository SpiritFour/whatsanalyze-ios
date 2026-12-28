import ChatKit
import SwiftUI
import UniformTypeIdentifiers

/// The start page: saved chats, or — before the first one — how to get a
/// chat out of WhatsApp and into the app.
struct LibraryView: View {
    @Environment(ChatLibrary.self) private var library
    @Environment(Store.self) private var store
    @State private var choosingFile = false
    @State private var showingHelp = false
    @State private var showingSettings = false

    /// WhatsApp's exports, and the other messengers' (JSON, Signal's JSON
    /// lines, KakaoTalk's CSV).
    private static let exportTypes: [UTType] = [.zip, .plainText, .json, .commaSeparatedText]
        + [UTType(filenameExtension: "jsonl")].compactMap { $0 }

    var body: some View {
        Group {
            if library.chats.isEmpty {
                // Full screen, edge to edge: the guide paints the dark surface
                // under the (transparent) navigation bar too.
                ExportGuide(onChooseFile: { choosingFile = true }, onSample: addSample)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
            } else {
                ChatList(onAdd: { choosingFile = true })
                    .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
            }
        }
        .navigationTitle(library.chats.isEmpty ? "" : "WhatsAnalyze")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: "gearshape") { showingSettings = true }
            }
            // A subscriber sees it at once; the chip opens the subscription.
            if store.access.isPro {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingSettings = true } label: { ProChip() }
                        .buttonStyle(.plain)
                        .accessibilityLabel("WhatsAnalyze Pro")
                }
            }
            if !library.chats.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Add chat", systemImage: "plus") {
                        Button("Choose exported file", systemImage: "folder") { choosingFile = true }
                        Button("Add the sample chat", systemImage: "text.bubble") { addSample() }
                        Divider()
                        Button("How to export from WhatsApp", systemImage: "questionmark.circle") { showingHelp = true }
                    }
                }
            }
        }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: Self.exportTypes) { result in
            if case .success(let url) = result {
                Task { await library.importFile(url) }
            }
        }
        .sheet(isPresented: $showingHelp) {
            NavigationStack {
                ExportGuide(
                    onChooseFile: { showingHelp = false; choosingFile = true },
                    onSample: { showingHelp = false; addSample() }
                )
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingHelp = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(onShowGuide: {
                showingSettings = false
                showingHelp = true
            })
            .preferredColorScheme(.light)
        }
        .screen("library")
    }

    private func addSample() {
        Task { await library.addSample() }
    }
}

/// The saved chats, last opened first, searchable by name and people.
private struct ChatList: View {
    var onAdd: () -> Void

    @Environment(ChatLibrary.self) private var library
    @State private var renaming: SavedChat?
    @State private var newTitle = ""
    @State private var deleting: SavedChat?
    @State private var query = ""

    private var shown: [SavedChat] { library.chats.filter { $0.matches(query) } }

    var body: some View {
        List {
            // As the website's "Your chats": back to the last one first.
            if query.isEmpty, library.chats.count > 1, let last = library.chats.first {
                Button { library.open(last.id) } label: { ContinueCard(chat: last) }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                ForEach(shown) { chat in
                    NavigationLink(value: chat.id) {
                        ChatRow(chat: chat)
                    }
                    .listRowBackground(Theme.surfaceWhite)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = chat }
                        Button("Rename", systemImage: "pencil") { startRenaming(chat) }
                            .tint(.orange)
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") { startRenaming(chat) }
                        Button("Delete", systemImage: "trash", role: .destructive) { deleting = chat }
                    }
                }
            } footer: {
                if query.isEmpty {
                    Label("Chats are stored only on this iPhone.", systemImage: "lock.fill")
                        .foregroundStyle(Theme.inkFaint)
                }
            }
            if query.isEmpty {
                Section {
                    Button(action: onAdd) { AddChatCard() }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                // Needs no chat: a message pasted in.
                Section {
                    NavigationLink {
                        AIView(loaded: nil, tool: ChatTool.whatToReply.rawValue)
                    } label: {
                        ToolRow(
                            title: ChatTool.whatToReply.title,
                            subtitle: LocalizedStringKey(String(localized: "Paste the message and get a reply you can send.", table: "Hub")),
                            systemImage: ChatTool.whatToReply.systemImage,
                            tint: ChatTool.whatToReply.tint
                        )
                    }
                    .listRowBackground(Theme.surfaceWhite)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surfaceLight.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .searchable(text: $query, prompt: "Chats and people")
        .overlay {
            if shown.isEmpty, !query.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .alert("Rename chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newTitle)
            Button("Save") {
                if let renaming { library.rename(renaming.id, to: newTitle) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete “\(deleting?.title ?? "")”?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete chat", role: .destructive) {
                if let deleting { library.delete(deleting.id) }
            }
        } message: {
            Text("It is removed from this iPhone. Your WhatsApp chat is not affected; you can export and add it again.")
        }
    }

    private func startRenaming(_ chat: SavedChat) {
        newTitle = chat.title
        renaming = chat
    }
}

private struct ChatRow: View {
    let chat: SavedChat

    var body: some View {
        HStack(spacing: 14) {
            ChatAvatar(title: chat.title, isGroup: chat.isGroup)
            VStack(alignment: .leading, spacing: 3) {
                Text(chat.title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(chat.summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(1)
                if let media = chat.mediaSummary {
                    Label(media, systemImage: "photo.on.rectangle")
                        .font(.caption)
                        .foregroundStyle(Theme.inkMuted)
                        .lineLimit(1)
                }
                if let details = chat.rangeAndSize {
                    Text(details)
                        .font(.caption)
                        .foregroundStyle(Theme.inkFaint)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// The website's dark "Where you left off" card.
private struct ContinueCard: View {
    let chat: SavedChat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Where you left off", tableName: "Hub")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .kerning(0.8)
                .foregroundStyle(Theme.accentLight)
            Text(chat.title)
                .font(.title3.bold())
                .lineLimit(2)
            Text(chat.summary)
                .font(.subheadline)
                .foregroundStyle(Theme.inkInvertMuted)
                .lineLimit(2)
            Text("Continue", tableName: "Hub")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(Theme.accent, in: .capsule)
                .padding(.top, 4)
        }
        .foregroundStyle(Theme.inkInvert)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Theme.surfaceDark, in: .rect(cornerRadius: Theme.radiusLarge))
        .contentShape(.rect(cornerRadius: Theme.radiusLarge))
    }
}

/// The website's dashed "Add a chat" card.
private struct AddChatCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "plus")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Theme.accentDark, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text("Add a chat", tableName: "Hub")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text("Choose exported file")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusLarge)
                .strokeBorder(Theme.ink.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        )
        // Inside the list row's own, rounder corners, which would cut it.
        .padding(8)
        .contentShape(.rect(cornerRadius: Theme.radiusLarge))
    }
}
