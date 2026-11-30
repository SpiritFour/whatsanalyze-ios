import ChatKit
import SwiftUI

/// A saved chat: its analytics, with the PDF tool, the other tools and
/// Wrapped one tap away in the bottom bar.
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
            // The analysis is the site's light page; the bars match it in
            // any appearance.
            .toolbarBackground(Theme.surfaceLight, for: .navigationBar, .bottomBar)
            .toolbarColorScheme(.light, for: .navigationBar, .bottomBar)
            .toolbar {
                if let loaded {
                    ToolbarItem(placement: .bottomBar) {
                        NavigationLink {
                            PDFToolView(loaded: loaded)
                        } label: {
                            Label("PDF", systemImage: "doc.richtext")
                                .labelStyle(.titleAndIcon)
                        }
                    }
                    ToolbarItem(placement: .bottomBar) {
                        NavigationLink {
                            ToolsView(loaded: loaded)
                        } label: {
                            Label("Tools", systemImage: "square.grid.2x2")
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
                    }
                }
            }
            .fullScreenCover(isPresented: $showingWrapped) {
                if let loaded {
                    WrappedView(loaded: loaded)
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
            AnalyticsView(loaded: loaded)
        } else if let failure {
            ContentUnavailableView("Couldn't open this chat", systemImage: "exclamationmark.bubble", description: Text(failure))
        } else {
            ProgressView("Opening…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surfaceLight)
                .environment(\.colorScheme, .light)
        }
    }
}
