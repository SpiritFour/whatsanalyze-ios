import ChatKit
import SwiftUI

/// A saved chat: its analytics, with the PDF tool and Wrapped one tap away
/// in the bottom bar.
struct ChatDetailView: View {
    let id: UUID

    @Environment(ChatLibrary.self) private var library
    @State private var loaded: ChatLibrary.LoadedChat?
    @State private var failure: String?
    @State private var showingWrapped = false

    var body: some View {
        content
            .navigationTitle(library.chat(id: id)?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let loaded {
                    ToolbarItem(placement: .bottomBar) {
                        NavigationLink {
                            PDFToolView(chat: loaded.chat, analysis: loaded.analysis)
                        } label: {
                            Label("PDF", systemImage: "doc.richtext")
                                .labelStyle(.titleAndIcon)
                        }
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button {
                            showingWrapped = true
                        } label: {
                            Label("Wrapped", systemImage: "sparkles")
                                .labelStyle(.titleAndIcon)
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(loaded.highlights == nil)
                    }
                }
            }
            .fullScreenCover(isPresented: $showingWrapped) {
                if let loaded, let highlights = loaded.highlights {
                    WrappedView(chat: loaded.chat, highlights: highlights, topEmojis: loaded.analysis.topEmojis)
                }
            }
            .task(id: id) {
                do {
                    loaded = try await library.load(id)
                } catch {
                    failure = error.localizedDescription
                }
            }
    }

    @ViewBuilder private var content: some View {
        if let loaded {
            AnalyticsView(analysis: loaded.analysis)
        } else if let failure {
            ContentUnavailableView("Couldn't open this chat", systemImage: "exclamationmark.bubble", description: Text(failure))
        } else {
            ProgressView("Analysing…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
