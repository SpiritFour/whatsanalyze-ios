import Foundation
import Testing
@testable import ChatKit

/// Reference values produced by the web app's parser (`whatsapp-chat-parser`
/// 4.0.2 `parseString`, run in Node with TZ=UTC) on the same fixtures. If one
/// of these changes, the app and the web no longer read a chat the same way.
@Suite struct ParityTests {
    struct Reference: Sendable {
        var fixture: String
        var count: Int
        var lastDate: String
        var lastAuthor: String
    }

    static let references = [
        Reference(fixture: "chat_example", count: 537, lastDate: "2021-02-16T16:47:00Z", lastAuthor: "Jane Doe"),
        Reference(fixture: "wrapped_group_ios", count: 713, lastDate: "2026-10-28T12:06:00Z", lastAuthor: "Jonas"),
    ]

    @Test(arguments: references)
    func matchesWebParser(_ reference: Reference) throws {
        let url = try #require(Bundle.module.url(forResource: reference.fixture, withExtension: "txt", subdirectory: "Fixtures"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let messages = WhatsAppParser.parse(try String(contentsOf: url, encoding: .utf8), options: .init(calendar: calendar))
        #expect(messages.count == reference.count)
        #expect(messages.last?.author == reference.lastAuthor)
        #expect(messages.last.map { ISO8601DateFormatter().string(from: $0.date) } == reference.lastDate)
    }
}
