import Foundation
import Testing
import ZIPFoundation
@testable import ChatKit

@Suite struct ArchiveTests {
    @Test func readsChatFromIOSZip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let text = "[03/01/2026, 14:00:00] Mia: hi\n[03/01/2026, 14:01:00] Jonas: hey"
        let zipURL = dir.appendingPathComponent("WhatsApp Chat - Mia.zip")
        let archive = try Archive(url: zipURL, accessMode: .create)
        let data = Data(text.utf8)
        // An attachment .txt first: the chat must still be found by its name.
        try archive.addEntry(with: "notes.txt", type: .file, uncompressedSize: Int64(5), provider: { _, _ in Data("other".utf8) })
        try archive.addEntry(with: "_chat.txt", type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate, provider: { position, size in
            data.subdata(in: Int(position)..<Int(position) + size)
        })

        let chat = try Chat.load(from: zipURL)
        #expect(chat.title == "Mia")
        #expect(chat.participants.count == 2)
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: ChatArchive.Failure.unsupportedFile) {
            try ChatArchive.readText(from: URL(fileURLWithPath: "/tmp/photo.jpg"))
        }
    }
}
