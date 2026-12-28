import SwiftUI

struct RootView: View {
    @Environment(ChatLibrary.self) private var library

    var body: some View {
        @Bindable var library = library
        NavigationStack(path: $library.path) {
            LibraryView()
                .navigationDestination(for: UUID.self) { id in
                    ChatDetailView(id: id)
                }
        }
        .tint(Theme.accent)
        // One look: the site's light pages. Wrapped and the export guide set
        // their own dark surfaces.
        .preferredColorScheme(.light)
        .overlay {
            if library.isImporting {
                ProgressView {
                    if let progress = library.importProgress, progress.total > 0 {
                        VStack(spacing: 4) {
                            Text("Adding photos, videos and voice messages…")
                            Text("\(progress.done) of \(progress.total)").monospacedDigit().foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.center)
                    } else {
                        Text("Adding chat…")
                    }
                }
                    .padding(24)
                    .background(.regularMaterial, in: .rect(cornerRadius: 20))
            }
        }
        .sheet(item: $library.choice) { choice in
            NavigationStack {
                List(choice.chats) { chat in
                    Button {
                        Task { await library.choose(chat, from: choice) }
                    } label: {
                        HStack {
                            Text(verbatim: chat.title).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(chat.messages, format: .number).foregroundStyle(Theme.inkMuted)
                        }
                    }
                }
                .navigationTitle(Text("Which chat?", tableName: "Hub"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { library.choice = nil } }
                }
            }
        }
        .alert("Couldn't add this chat", isPresented: Binding(
            get: { library.importError != nil },
            set: { if !$0 { library.importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(library.importError ?? "")
        }
    }
}
