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

    var body: some View {
        Group {
            if library.chats.isEmpty {
                // Full screen, edge to edge: the guide paints the dark surface
                // under the (transparent) navigation bar too.
                ExportGuide(onChooseFile: { choosingFile = true }, onSample: addSample)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
            } else {
                ChatList()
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
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.zip, .plainText]) { result in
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
    @Environment(ChatLibrary.self) private var library
    @State private var renaming: SavedChat?
    @State private var newTitle = ""
    @State private var deleting: SavedChat?
    @State private var query = ""

    private var shown: [SavedChat] { library.chats.filter { $0.matches(query) } }

    var body: some View {
        List {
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
