import Foundation
import Testing
@testable import ChatKit

@Suite struct VideoScenesTests {
    private let chat = Chat.parse("""
    [03/01/2026, 14:00:00] Mia: ok
    [03/01/2026, 14:01:00] Jonas: We finally did the thing we promised ourselves
    [03/01/2026, 14:02:00] Mia: Short
    [03/01/2026, 14:03:00] Jonas: This message is quite a bit longer than the others in this chat
    [03/01/2026, 14:04:00] Messages and calls are end-to-end encrypted. No one outside of this chat can read them.
    [04/01/2026, 09:00:00] Mia: And here is a final message that is long enough to count
    """, title: "Test")

    @Test func candidatesAreLongTextMessagesInChatOrder() {
        // "ok" and "Short" are too short; the notice is a system message.
        #expect(VideoScenes.candidates(in: chat) == [1, 3, 5])
    }

    @Test func parsesJSONWithWordsAround() {
        let answer = "Here you go: {\"scenes\": [{\"n\": 2, \"caption\": \" The big one \"}, {\"n\": 0, \"caption\": \"\"}]} Enjoy!"
        let scenes = VideoScenes.parse(answer, chat: chat, candidates: [1, 3, 5])
        #expect(scenes == [VideoScene(index: 1, caption: nil), VideoScene(index: 5, caption: "The big one")])
    }

    @Test func dropsOutOfRangeAndRepeatedNumbers() {
        let answer = "{\"scenes\": [{\"n\": 9, \"caption\": \"x\"}, {\"n\": 1, \"caption\": \"a\"}, {\"n\": 1, \"caption\": \"b\"}]}"
        #expect(VideoScenes.parse(answer, chat: chat, candidates: [1, 3, 5]) == [VideoScene(index: 3, caption: "a")])
    }

    @Test func badAnswerGivesNothing() {
        #expect(VideoScenes.parse("Sorry, I can't.", chat: chat, candidates: [1]).isEmpty)
        #expect(VideoScenes.parse("{\"scenes\": \"none\"}", chat: chat, candidates: [1]).isEmpty)
    }

    @Test func fallbackSpreadsScenesEvenly() {
        let candidates = VideoScenes.candidates(in: chat)
        let scenes = VideoScenes.evenlySpaced(in: chat, candidates: candidates)
        #expect(scenes.map(\.index) == [1, 3, 5])
        #expect(scenes.allSatisfy { $0.caption == nil })
    }

    @Test func fallbackUsesAnyMessageForShortChats() {
        let short = Chat.parse("[03/01/2026, 14:00:00] Mia: ok\n[03/01/2026, 14:01:00] Jonas: yes", title: "Short")
        #expect(VideoScenes.candidates(in: short).isEmpty)
        #expect(VideoScenes.evenlySpaced(in: short, candidates: []).map(\.index) == [0, 1])
    }
}
