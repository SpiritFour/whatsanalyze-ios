import ChatKit
import SwiftUI
import UniformTypeIdentifiers

/// The start page: saved chats, or — before the first one — how to get a
/// chat out of WhatsApp and into the app.
struct LibraryView: View {
    @Environment(ChatLibrary.self) private var library
    @State private var choosingFile = false
    @State private var showingHelp = false
    @State private var showingPaywall = false

    var body: some View {
        Group {
            if library.chats.isEmpty {
                // Full screen, edge to edge: the guide paints the dark surface
                // under the (transparent) navigation bar too.
                ExportGuide(onChooseFile: { choosingFile = true }, onSample: addSample)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
            } else {
                // The site's light section: ink on #f5f5f7, white cards. Light
                // whatever the phone's appearance, or the system's white text
                // ends up on the light surface.
                ChatList()
                    .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
                    .toolbarColorScheme(.light, for: .navigationBar)
                    .environment(\.colorScheme, .light)
            }
        }
        .navigationTitle(library.chats.isEmpty ? "" : "WhatsAnalyze")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Pro", systemImage: "sparkles") { showingPaywall = true }
            }
            if !library.chats.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("How to add a chat", systemImage: "questionmark.circle") { showingHelp = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Add chat", systemImage: "plus") {
                        Button("Choose exported file", systemImage: "folder") { choosingFile = true }
                        Button("Add the sample chat", systemImage: "text.bubble") { addSample() }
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
        .sheet(isPresented: $showingPaywall) {
            NavigationStack { PaywallView() }
        }
    }

    private func addSample() {
        Task { await library.addSample() }
    }
}

/// The saved chats, newest first.
private struct ChatList: View {
    @Environment(ChatLibrary.self) private var library
    @State private var renaming: SavedChat?
    @State private var newTitle = ""

    var body: some View {
        List {
            Section {
                ForEach(library.chats) { chat in
                    NavigationLink(value: chat.id) {
                        ChatRow(chat: chat)
                    }
                    .listRowBackground(Theme.surfaceWhite)
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { library.delete(chat.id) }
                        Button("Rename", systemImage: "pencil") {
                            newTitle = chat.title
                            renaming = chat
                        }
                        .tint(.orange)
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") {
                            newTitle = chat.title
                            renaming = chat
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) { library.delete(chat.id) }
                    }
                }
            } footer: {
                Label("Chats are stored only on this iPhone.", systemImage: "lock.fill")
                    .foregroundStyle(Theme.inkFaint)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surfaceLight.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .alert("Rename chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newTitle)
            Button("Save") {
                if let renaming { library.rename(renaming.id, to: newTitle) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct ChatRow: View {
    let chat: SavedChat

    var body: some View {
        HStack(spacing: 14) {
            Avatar(title: chat.title, isGroup: chat.participants.count > 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(chat.title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(1)
                if let range {
                    Text(range)
                        .font(.caption)
                        .foregroundStyle(Theme.inkFaint)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var summary: String {
        let people = chat.participants.count > 2
            ? String(localized: "\(chat.participants.count) people")
            : chat.participants.joined(separator: " & ")
        return String(localized: "\(chat.messageCount) messages · \(people)")
    }

    private var range: String? {
        guard let first = chat.firstDate, let last = chat.lastDate else { return nil }
        return "\(first.formatted(.dateTime.month(.abbreviated).year())) – \(last.formatted(.dateTime.month(.abbreviated).year()))"
    }
}

private struct Avatar: View {
    let title: String
    let isGroup: Bool

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: ChatPalette.color(for: title.unicodeScalars.reduce(0) { $0 &+ Int($1.value) })).gradient)
            if isGroup {
                Image(systemName: "person.3.fill").font(.footnote).foregroundStyle(.white)
            } else {
                Text(initial).font(.headline).foregroundStyle(.white)
            }
        }
        .frame(width: 44, height: 44)
    }

    private var initial: String {
        title.first(where: { $0.isLetter || $0.isNumber }).map { String($0).uppercased() } ?? "#"
    }
}
