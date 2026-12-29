import Foundation
import Testing
import ZIPFoundation
@testable import ChatKit

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: (Int, Int)?
    func record(_ done: Int, _ total: Int) { lock.lock(); value = (done, total); lock.unlock() }
    var last: (Int, Int)? { lock.lock(); defer { lock.unlock() }; return value }
}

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

    @Test func aNewerExportUpdatesItsChat() throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        let saved = try store.add(text: text, title: "Mia")
        try store.saveReading("{}", for: saved.id)
        let updated = try store.add(text: text + "\n[05/01/2026, 09:00:00] Jonas: back again", title: "Mia")
        #expect(updated.id == saved.id)
        // Unlocks and free stories are kept by the fingerprint.
        #expect(updated.fingerprint == saved.fingerprint)
        #expect(updated.messageCount == 4)
        // The newer export again, and the older one, change nothing.
        #expect(try store.add(text: store.text(updated), title: "Mia").id == saved.id)
        #expect(try store.add(text: text, title: "Mia").messageCount == 4)
        #expect(store.list().count == 1)
        #expect(try store.text(updated).contains("back again"))
        #expect(store.reading(saved.id) != nil)

        // Other people, or another beginning: another chat.
        try store.add(text: "[03/01/2026, 14:00:00] Mia: hi\n[06/01/2026, 14:01:00] Lena: hey\n[06/01/2026, 14:02:00] Lena: you\n[06/01/2026, 14:03:00] Mia: yes\n[06/01/2026, 14:04:00] Mia: hm", title: "Lena")
        #expect(store.list().count == 2)
    }

    @Test func memoryKeepsWhatItDoesNotKnow() throws {
        var memory = ChatMemory(json: #"{"readings":[{"id":"r"}],"known":{"facts":[{"id":"a","text":"One","by":"reading"},{"id":"b","text":"Two"}],"seen":["r"]},"coach":{"x":[1]}}"#)
        #expect(memory.hasReadings && memory.me == nil)
        memory.me = "Mia"
        memory.editFact("a", to: " One\nmore ")
        memory.removeFact("b")
        let again = ChatMemory(json: memory.json)
        #expect(again.me == "Mia")
        #expect(again.facts == [.init(id: "a", text: "One more")])
        let document = try #require(try JSONSerialization.jsonObject(with: Data(memory.json.utf8)) as? [String: Any])
        #expect((document["known"] as? [String: Any])?["seen"] as? [String] == ["r"])
        #expect(document["coach"] != nil)
        #expect(ChatMemory(json: "not json").facts.isEmpty)
    }

    @Test func voiceMessagePackets() throws {
        let url = try #require(Bundle.module.url(forResource: "voice", withExtension: "opus", subdirectory: "Fixtures"))
        let file = try Data(contentsOf: url)
        let voice = try OggOpus(file)
        #expect(voice.channels == 1)
        #expect(voice.preSkip == 312)
        #expect(voice.packets.allSatisfy { OggOpus.samples(in: $0) == 960 })
        #expect(voice.packets.count > 100)
        // Cut short: what is whole stays readable.
        #expect(try OggOpus(file.prefix(file.count / 2)).packets.count < voice.packets.count)
        #expect(throws: OggOpus.Failure.self) { try OggOpus(Data("RIFF....WAVE".utf8)) }
    }

    @Test func rejectsTextWithoutMessages() throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        #expect(throws: ChatLibraryStore.Failure.noMessages) {
            try store.add(text: "just some notes", title: "Notes")
        }
    }

    @Test func inboxHandOver() async throws {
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
        let added = await store.importInbox(inbox)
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

    @Test func anUnreadableIndexIsNeverOverwritten() throws {
        let directory = try tempDirectory()
        let store = ChatLibraryStore(directory: directory)
        try store.add(text: text, title: "Mia")
        let index = directory.appendingPathComponent("index.json")
        // One record short of a field: the whole list doesn't decode.
        let broken = Data(#"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Old"}]"#.utf8)
        try broken.write(to: index)
        #expect(store.list().isEmpty)
        #expect(throws: (any Error).self) {
            try store.add(text: "[03/01/2026, 14:00:00] Ann: hi\n[03/01/2026, 14:01:00] Ben: yo", title: "Ann")
        }
        #expect(throws: (any Error).self) { try store.delete(UUID()) }
        #expect(try Data(contentsOf: index) == broken)
    }

    @Test func anExportThatCouldNotBeSavedStaysInTheInbox() async throws {
        let root = try tempDirectory()
        let inbox = ChatInbox(directory: root.appendingPathComponent("Inbox"))
        let export = root.appendingPathComponent("WhatsApp Chat - Mia.txt")
        try Data(text.utf8).write(to: export)
        try inbox.deposit(fileAt: export)

        // A file where the library's folder should be: nothing can be written.
        let library = root.appendingPathComponent("Library")
        try Data().write(to: library)
        let store = ChatLibraryStore(directory: library)
        #expect(await store.importInbox(inbox).isEmpty)
        #expect(inbox.pending().count == 1)

        try FileManager.default.removeItem(at: library)
        #expect(await store.importInbox(inbox).map(\.title) == ["Mia"])
        #expect(inbox.pending().isEmpty)
    }

    @Test func aFileThatIsNoChatLeavesTheInbox() async throws {
        let root = try tempDirectory()
        let inbox = ChatInbox(directory: root.appendingPathComponent("Inbox"))
        let item = inbox.directory.appendingPathComponent("one", isDirectory: true)
        try FileManager.default.createDirectory(at: item, withIntermediateDirectories: true)
        try Data("just some notes".utf8).write(to: item.appendingPathComponent("notes.txt"))
        let store = ChatLibraryStore(directory: root.appendingPathComponent("Library"))
        #expect(await store.importInbox(inbox).isEmpty)
        #expect(inbox.pending().isEmpty)
    }

    /// An iOS export with a photo, a voice message, a video and a sticker.
    private func exportWithMedia(in root: URL) throws -> URL {
        let chat = "[03/01/2026, 14:00:00] Mia: \u{200E}<attached: 00000001-PHOTO-2026-01-03.jpg>\n[03/01/2026, 14:01:00] Jonas: \u{200E}<attached: 00000002-AUDIO-2026-01-03.opus>\n[03/01/2026, 14:02:00] Mia: \u{200E}<attached: 00000003-VIDEO-2026-01-03.mp4>\n[03/01/2026, 14:03:00] Jonas: ok"
        let url = root.appendingPathComponent("WhatsApp Chat - Mia.zip")
        let archive = try Archive(url: url, accessMode: .create)
        for (name, data) in [
            ("_chat.txt", Data(chat.utf8)),
            ("00000001-PHOTO-2026-01-03.jpg", Data(repeating: 1, count: 1000)),
            ("00000002-AUDIO-2026-01-03.opus", Data(repeating: 2, count: 300)),
            ("00000003-VIDEO-2026-01-03.mp4", Data(repeating: 3, count: 5000)),
            ("00000004-STICKER-2026-01-03.webp", Data(repeating: 4, count: 50)),
        ] {
            try archive.addEntry(with: name, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate) { position, size in
                data.subdata(in: Int(position)..<Int(position) + size)
            }
        }
        return url
    }

    /// Writes a "preview" for photos and videos, as the app's previewer does.
    struct FakePreviewer: MediaPreviewer {
        func preview(of file: URL, item: MediaItem, into folder: URL) async throws -> MediaItem? {
            var result = item
            switch item.kind {
            case .photo, .video:
                let name = item.name + ".jpg"
                try Data(repeating: 9, count: 100).write(to: folder.appendingPathComponent(name))
                result.file = name
                result.duration = item.kind == .video ? 12 : nil
            case .voice:
                return try await PlainMediaPreviewer().preview(of: file, item: item, into: folder)
            case .other:
                break
            }
            return result
        }
    }

    @Test func mediaKeptWithTheChat() async throws {
        let root = try tempDirectory()
        let store = ChatLibraryStore(directory: root.appendingPathComponent("Library"))
        let export = try exportWithMedia(in: root)
        #expect(MediaFiles.hasMedia(export))

        let saved = try store.add(fileAt: export)
        #expect(saved.media == nil && saved.storedBytes != nil)
        let counted = Counter()
        let withMedia = try await store.addMedia(from: export, to: saved, previewer: FakePreviewer()) { done, total in
            counted.record(done, total)
        }
        #expect(withMedia.media == MediaCounts([
            MediaItem(name: "a.jpg", kind: .photo, originalBytes: 0),
            MediaItem(name: "b.opus", kind: .voice, originalBytes: 0),
            MediaItem(name: "c.mp4", kind: .video, originalBytes: 0),
            MediaItem(name: "d.webp", kind: .other, originalBytes: 0),
        ]))
        #expect(counted.last.map { $0 == 4 && $1 == 4 } == true)

        let items = store.media(withMedia)
        #expect(items.count == 4)
        let video = try #require(items.first { $0.kind == .video })
        #expect(video.file == "00000003-VIDEO-2026-01-03.mp4.jpg" && video.duration == 12 && video.originalBytes == 5000)
        let voice = try #require(items.first { $0.kind == .voice })
        #expect(voice.file == "00000002-AUDIO-2026-01-03.opus")
        #expect(FileManager.default.fileExists(atPath: store.mediaFolder(saved.id).appendingPathComponent(voice.file!).path))
        // Text + the kept files (two previews of 100 bytes, the voice message) + the manifest.
        #expect((withMedia.storedBytes ?? 0) > 500)
        #expect(store.list().first?.media == withMedia.media)

        // Already has its media: not made again.
        let again = try await store.addMedia(from: export, to: withMedia, previewer: FakePreviewer())
        #expect(again == withMedia)

        try store.delete(saved.id)
        #expect(!FileManager.default.fileExists(atPath: store.mediaFolder(saved.id).path))
    }

    @Test func inboxKeepsTheExportWithMedia() async throws {
        let root = try tempDirectory()
        let inbox = ChatInbox(directory: root.appendingPathComponent("Inbox"))
        let export = try exportWithMedia(in: root)
        #expect(try inbox.deposit(fileAt: export) == "Mia")
        #expect(inbox.pending().first?.file.pathExtension == "zip")

        let store = ChatLibraryStore(directory: root.appendingPathComponent("Library"))
        let added = await store.importInbox(inbox, previewer: FakePreviewer())
        #expect(added.first?.media?.photos == 1 && added.first?.media?.videos == 1 && added.first?.media?.voice == 1)
        #expect(inbox.pending().isEmpty)
    }

    @Test func readingKeptAndDeleted() throws {
        let store = ChatLibraryStore(directory: try tempDirectory())
        let saved = try store.add(text: text, title: "Mia")
        #expect(store.reading(saved.id) == nil)
        try store.saveReading(#"{"kind":"ai"}"#, for: saved.id)
        #expect(store.reading(saved.id) == #"{"kind":"ai"}"#)
        try store.delete(saved.id)
        #expect(store.reading(saved.id) == nil)
    }

    @Test func titles() {
        #expect(Chat.title(fromFileName: URL(fileURLWithPath: "/x/WhatsApp Chat - Anna Schmidt.zip")) == "Anna Schmidt")
        #expect(Chat.title(fromFileName: URL(fileURLWithPath: "/x/WhatsApp Chat with Team.txt")) == "Team")
        #expect(Chat.title(fromFileName: URL(fileURLWithPath: "/x/_chat.txt")) == "_chat")
    }
}
