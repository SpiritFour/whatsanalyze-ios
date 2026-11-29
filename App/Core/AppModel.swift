import ChatKit
import Foundation
import Observation

/// The chat on screen and everything computed from it. Parsing and analysis
/// run off the main actor; the result is plain Sendable values.
@MainActor
@Observable
final class AppModel {
    struct LoadedChat: Sendable, Identifiable {
        var id: String { chat.fingerprint ?? chat.title }
        let chat: Chat
        let analysis: ChatAnalysis
        let highlights: Highlights?
    }

    enum Phase {
        case empty
        case loading
        case loaded(LoadedChat)
        case failed(String)
    }

    private(set) var phase: Phase = .empty

    var loaded: LoadedChat? {
        if case .loaded(let loaded) = phase { return loaded }
        return nil
    }

    func importChat(from url: URL) async {
        phase = .loading
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                try Self.load(url)
            }.value
            phase = .loaded(loaded)
        } catch {
            phase = .failed(Self.describe(error))
        }
    }

    /// The made-up sample chat bundled with the app, for trying it out.
    func importSample() async {
        guard let url = Bundle.main.url(forResource: "sample-chat", withExtension: "txt") else { return }
        await importChat(from: url)
    }

    func reset() { phase = .empty }

    nonisolated private static func load(_ url: URL) throws -> LoadedChat {
        let chat = try Chat.load(from: url)
        guard !chat.participantMessages.isEmpty else { throw ChatArchive.Failure.unreadableText }
        return LoadedChat(chat: chat, analysis: ChatAnalysis(chat: chat), highlights: Highlights.compute(chat: chat))
    }

    nonisolated private static func describe(_ error: Error) -> String {
        switch error as? ChatArchive.Failure {
        case .unsupportedFile: String(localized: "Pick the .zip or .txt file WhatsApp exported.")
        case .noChatInArchive: String(localized: "This archive holds no WhatsApp chat.")
        case .unreadableText: String(localized: "No messages found. Is this a WhatsApp export?")
        case nil: error.localizedDescription
        }
    }
}
