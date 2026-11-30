import Foundation
import Testing
@testable import ChatKit

@Suite struct LibraryTests {
    private func tempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private let text = "[03/01/2026, 14:00:00] Mia: hi\n[03/01/2026, 14:01:00] Jonas: hey\n[04/01/2026, 09:00:00] Mia: morning"

    @Test func addListLoadDelete() throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        #expect(store.list().isEmpty)
        let saved = try store.add(text: text, title: "Mia")
        #expect(saved.messageCount == 3)
        #expect(saved.participants == ["Mia", "Jonas"])
        #expect(store.list() == [saved])
        #expect(try store.chat(saved).participantMessages.count == 3)

        // The same export again is kept once.
        let again = try store.add(text: text, title: "Mia", now: .now.addingTimeInterval(60))
        #expect(again.id == saved.id)
        #expect(store.list().count == 1)

        try store.rename(saved.id, to: "Mia ❤️")
        #expect(store.list().first?.title == "Mia ❤️")
        try store.delete(saved.id)
        #expect(store.list().isEmpty)
    }

    @Test func rejectsTextWithoutMessages() throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        #expect(throws: ChatLibraryStore.Failure.noMessages) {
            try store.add(text: "just some notes", title: "Notes")
        }
    }

    @Test func inboxHandOver() throws {
        let root = try tempDirectory()
        let inbox = ChatInbox(directory: root.appendingPathComponent("Inbox"))
        let export = root.appendingPathComponent("WhatsApp Chat - Mia.txt")
        try Data(text.utf8).write(to: export)

        #expect(try inbox.deposit(fileAt: export) == "Mia")
        #expect(inbox.pending().count == 1)

        let notAChat = root.appendingPathComponent("notes.txt")
        try Data("hello".utf8).write(to: notAChat)
        #expect(throws: (any Error).self) { try inbox.deposit(fileAt: notAChat) }

        let store = ChatLibraryStore(directory: root.appendingPathComponent("Library"))
        let added = store.importInbox(inbox)
        #expect(added.map(\.title) == ["Mia"])
        #expect(inbox.pending().isEmpty)
        #expect(store.list().count == 1)
    }

    @Test func concurrentAddsKeepEveryChat() async throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        let ids = try await withThrowingTaskGroup(of: UUID.self) { group in
            for index in 0..<20 {
                group.addTask {
                    let text = "[03/01/2026, 14:00:00] Mia: hi \(index)\n[03/01/2026, 14:01:00] Jonas: hey"
                    return try store.add(text: text, title: "Chat \(index)").id
                }
            }
            return try await group.reduce(into: Set<UUID>()) { $0.insert($1) }
        }
        #expect(ids.count == 20)
        #expect(Set(store.list().map(\.id)) == ids)
    }

    @Test func lastOpenedFirstAndSearch() throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        let start = Date(timeIntervalSince1970: 1_000_000)
        let older = try store.add(text: text, title: "Mia", now: start)
        let newer = try store.add(text: "[03/01/2026, 14:00:00] Ann: hi\n[03/01/2026, 14:01:00] Ben: yo", title: "Ann", now: start.addingTimeInterval(60))
        #expect(store.list().map(\.id) == [newer.id, older.id])
        try store.markOpened(older.id, now: start.addingTimeInterval(120))
        #expect(store.list().map(\.id) == [older.id, newer.id])
        #expect(older.matches("mi") && older.matches("jonas") && older.matches(" "))
        #expect(!older.matches("ben"))
    }

    @Test func readsAnIndexWithoutOpenedAt() throws {
        let directory = try tempDirectory()
        let json = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Old","addedAt":0,"messageCount":2,"participants":["A","B"]}]"#
        try Data(json.utf8).write(to: directory.appendingPathComponent("index.json"))
        let chats = ChatLibraryStore(directory: directory).list()
        #expect(chats.count == 1 && chats[0].openedAt == nil)
    }

    @Test func titles() {
        #expect(Chat.title(fromFileName: URL(fileURLWithPath: "/x/WhatsApp Chat - Anna Schmidt.zip")) == "Anna Schmidt")
        #expect(Chat.title(fromFileName: URL(fileURLWithPath: "/x/WhatsApp Chat with Team.txt")) == "Team")
        #expect(Chat.title(fromFileName: URL(fileURLWithPath: "/x/_chat.txt")) == "_chat")
    }
}
