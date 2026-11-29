import ChatKit
import SwiftUI

/// A chat is open: its headline numbers and the three tools.
struct ChatHomeView: View {
    let loaded: AppModel.LoadedChat
    @Environment(AppModel.self) private var model
    @State private var showingWrapped = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(loaded.chat.title).font(.title2.bold())
                    Text("\(loaded.analysis.totalMessages) messages · \(loaded.analysis.people.count) people")
                        .foregroundStyle(.secondary)
                    if let first = loaded.analysis.firstDate, let last = loaded.analysis.lastDate {
                        Text("\(first.formatted(date: .abbreviated, time: .omitted)) – \(last.formatted(date: .abbreviated, time: .omitted))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                NavigationLink {
                    AnalyticsView(analysis: loaded.analysis)
                } label: {
                    ToolRow(title: "Analytics", subtitle: "Who writes more, when, which words and emoji", systemImage: "chart.bar.xaxis")
                }
                NavigationLink {
                    PDFToolView(chat: loaded.chat, analysis: loaded.analysis)
                } label: {
                    ToolRow(title: "Chat to PDF", subtitle: "The chat as it looks on a phone, ready to print", systemImage: "doc.richtext")
                }
                Button {
                    showingWrapped = true
                } label: {
                    ToolRow(title: "Wrapped", subtitle: "Your year in this chat, as a story", systemImage: "play.rectangle.on.rectangle")
                }
                .disabled(loaded.highlights == nil)
            }
        }
        .navigationTitle("Your chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close chat", systemImage: "xmark") { model.reset() }
            }
        }
        .fullScreenCover(isPresented: $showingWrapped) {
            if let highlights = loaded.highlights {
                WrappedView(chat: loaded.chat, highlights: highlights, topEmojis: loaded.analysis.topEmojis)
            }
        }
    }
}

private struct ToolRow: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage).foregroundStyle(.brand)
        }
        .padding(.vertical, 6)
    }
}
