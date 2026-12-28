import Foundation
import Testing
@testable import ChatKit

private func fixture(_ name: String) throws -> String {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"))
    return try String(contentsOf: url, encoding: .utf8)
}

private func components(_ date: Date) -> DateComponents {
    Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
}

@Suite struct ParserTests {
    @Test func androidExportWithMultilineMessages() throws {
        let messages = WhatsAppParser.parse(try fixture("chat_example"))
        #expect(messages.count > 10)
        // The encryption notice has no author on Android.
        #expect(messages[0].author == nil)
        #expect(messages[1].author == "Jane Doe")
        // "John Doe " — the library keeps the trailing space before the colon.
        #expect(messages[2].author == "John Doe ")
        #expect(messages[4].message.contains("\n"))
        let first = components(messages[0].date)
        #expect(first.year == 2019 && first.month == 8 && first.day == 26 && first.hour == 17 && first.minute == 47)
    }

    @Test func iosExportDaysFirstWithSeconds() throws {
        let messages = WhatsAppParser.parse(try fixture("wrapped_group_ios"))
        let first = components(try #require(messages.first).date)
        #expect(first.year == 2026 && first.month == 1 && first.day == 3 && first.hour == 14)
        #expect(messages.first?.author == "Jonas")
    }

    @Test func twelveHourClock() {
        let text = "1/2/24, 12:05 AM - Ann: midnight\n1/2/24, 1:15 PM - Ben: afternoon\n1/13/24, 12:30 PM - Ann: noon"
        let messages = WhatsAppParser.parse(text)
        #expect(messages.count == 3)
        #expect(components(messages[0].date).hour == 0)
        #expect(components(messages[1].date).hour == 13)
        // "12 PM" becomes 00 + 12, as the library does.
        #expect(components(messages[2].date).hour == 12)
        // 13 in the second place: months come first.
        #expect(components(messages[2].date).month == 1 && components(messages[2].date).day == 13)
    }

    @Test func attachments() {
        let text = "[03/01/2026, 14:00:00] Mia: \u{200E}<attached: 00000012-PHOTO-2026-01-03.jpg>\n03/01/2026, 14:01 - Jonas: IMG-20260103-WA0001.jpg (file attached)"
        let messages = WhatsAppParser.parse(text)
        #expect(messages[0].attachment == "00000012-PHOTO-2026-01-03.jpg")
        #expect(messages[1].attachment == "IMG-20260103-WA0001.jpg")
        #expect(Patterns.isMedia(messages[0]))
    }

    @Test func systemNoticesRelabelled() throws {
        let chat = Chat.parse(try fixture("chat_example"), title: "Test")
        #expect(chat.messages[0].author == Chat.systemAuthor)
        #expect(chat.participantMessages.allSatisfy { $0.author != Chat.systemAuthor })
        #expect(chat.fingerprint != nil)
    }
}

@Suite struct AccessTests {
    @Test func gating() {
        var access = AccessState()
        #expect(access.allows(.analytics))
        #expect(!access.allows(.fullPDF(chatFingerprint: "abc")))
        #expect(access.allows(.wrapped(chatFingerprint: "a")))
        access.wrappedChats = ["a", "b"]
        #expect(access.freeWrappedLeft == 1)
        #expect(access.allows(.wrapped(chatFingerprint: "c")))
        access.wrappedChats.insert("c")
        #expect(access.freeWrappedLeft == 0)
        // A fourth chat needs Pro; the three already unwrapped replay for free.
        #expect(!access.allows(.wrapped(chatFingerprint: "d")))
        #expect(access.allows(.wrapped(chatFingerprint: "b")))
        #expect(AccessState(isPro: true, wrappedChats: ["a", "b", "c"]).allows(.wrapped(chatFingerprint: "d")))
        access.unlockedChats = ["abc"]
        #expect(access.allows(.fullPDF(chatFingerprint: "abc")))
        #expect(!access.allows(.fullPDF(chatFingerprint: "other")))
        #expect(!access.allows(.fullPDF(chatFingerprint: nil)))
        #expect(AccessState(isPro: true).allows(.fullPDF(chatFingerprint: nil)))
    }

    @Test func premiumDesign() {
        var options = ChatPDFOptions()
        #expect(!options.isPremiumDesign)
        options.style = .romance
        #expect(options.isPremiumDesign)
        options.style = .iphoneDark
        options.dedication = "For our 5th anniversary"
        #expect(options.isPremiumDesign)
        #expect((options.webOptions["cover"] as? [String: Any])?["dedication"] as? String == "For our 5th anniversary")
    }

    @Test func designForTheWebCode() throws {
        var options = ChatPDFOptions()
        options.background = .hearts
        #expect(options.isPremiumDesign)
        var wallpaper = try #require(options.webOptions["wallpaper"] as? [String: Any])
        #expect(wallpaper["kind"] as? String == "pattern" && wallpaper["pattern"] as? String == "hearts")
        options.background = .photo
        wallpaper = try #require(options.webOptions["wallpaper"] as? [String: Any])
        #expect(wallpaper["kind"] as? String == "photo")
        // Free on the website: the days and the photos.
        options = ChatPDFOptions()
        options.from = "2026-01-01"
        options.showMedia = false
        #expect(!options.isPremiumDesign)
        options.choose(.custom)
        #expect(options.isPremiumDesign && options.baseStyle == .iphoneLight)
    }

    @Test func lookNamesAsOnTheWebsite() {
        #expect(ChatPDFStyle.style(.iphoneLight).displayName == "iPhone light")
        #expect(ChatPDFStyle.style(.contrast).displayName == "High contrast")
        #expect(Set(ChatPDFStyle.all.map(\.displayName)).count == ChatPDFStyle.all.count)
    }

    @Test func baseStyleFollowsTheLastFreeLook() {
        var options = ChatPDFOptions()
        options.choose(.androidDark)
        options.choose(.romance)
        #expect(options.style == .romance)
        #expect(options.baseStyle == .androidDark)
        #expect(options.webOptions["baseStyle"] as? String == "android-dark")
    }

    @Test func startingOptionsAsOnTheWeb() {
        let group = ChatPDFOptions(participantCount: 5, regionCode: "US")
        #expect(group.showNames)
        #expect(group.paper == .letter)
        let couple = ChatPDFOptions(participantCount: 2, regionCode: "DE")
        #expect(!couple.showNames)
        #expect(couple.paper == .a4)
        #expect(ChatPDFOptions.defaultPaper(regionCode: nil) == .a4)
        #expect(ChatPDFOptions.defaultPaper(regionCode: "ca") == .letter)
    }

    @Test func unlockTokenRoundTrip() throws {
        for fingerprint in ["0", "abc", "1z141z3", String(UInt32.max, radix: 36)] {
            let token = try #require(ChatUnlockToken.token(for: fingerprint))
            #expect(ChatUnlockToken.fingerprint(from: token) == fingerprint)
            // Version 8, RFC variant.
            #expect(token.uuidString.dropFirst(14).first == "8")
        }
        #expect(ChatUnlockToken.token(for: "not a fingerprint!") == nil)
        #expect(ChatUnlockToken.fingerprint(from: UUID()) == nil)
        let chat = Chat.parse(try fixture("chat_example"), title: "Example")
        let fingerprint = try #require(chat.fingerprint)
        #expect(ChatUnlockToken.fingerprint(from: try #require(ChatUnlockToken.token(for: fingerprint))) == fingerprint)
    }
}
