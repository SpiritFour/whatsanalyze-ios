import Foundation
import FoundationModels
import Testing
@testable import OnDeviceReading

/// A made-up chat of two over a few weeks: plans, a laugh, a goodnight,
/// `rounds` times over (each round three weeks later).
func sampleChat(rounds: Int = 3) -> [ChatLine] {
    let start = 1_767_225_600_000.0 // 2026-01-01
    let minute = 60_000.0
    let day = 86_400_000.0
    let conversations: [[(String, String)]] = [
        [
            ("Person A", "Hast du Lust, am Samstag zum Flohmarkt am Kanal zu gehen?"),
            ("Person B", "Ja voll! Ich wollte eh nach einem Regal schauen"),
            ("Person A", "Perfekt, dann treffen wir uns um zehn an der Brücke"),
            ("Person B", "Bring Kaffee mit, ich bring Croissants"),
            ("Person A", "Deal ❤️"),
            ("Person B", "Ich freu mich schon richtig auf Samstag"),
            ("Person A", "Ich auch, das wird schön"),
            ("Person B", "Soll ich Lena auch fragen ob sie mitkommt?"),
            ("Person A", "Ja klar, je mehr desto besser"),
            ("Person B", "Sie kommt! Sie bringt ihren Bollerwagen mit 😂"),
            ("Person A", "Haha der Bollerwagen ist legendär"),
            ("Person B", "Dann bis Samstag ❤️"),
        ],
        [
            ("Person B", "Ich hab das Regal gestern endlich aufgebaut"),
            ("Person A", "Und? Steht es gerade?"),
            ("Person B", "Es wackelt ein bisschen aber es hält 😂"),
            ("Person A", "Hahaha typisch, hast du die Schrauben übrig?"),
            ("Person B", "Drei Stück, keine Ahnung wofür die waren 😂😂"),
            ("Person A", "Klassiker, Hauptsache die Bücher passen rein"),
            ("Person B", "Alle Bücher passen rein, sogar die Kochbücher"),
            ("Person A", "Dann musst du jetzt endlich mal für mich kochen haha"),
            ("Person B", "Nächste Woche Lasagne bei mir?"),
            ("Person A", "Unbedingt, ich bring den Nachtisch mit"),
        ],
        [
            ("Person A", "Danke für den schönen Abend gestern ❤️"),
            ("Person B", "Danke dir, die Lasagne war ein Erfolg 🥰"),
            ("Person A", "Der Nachtisch auch, oder? Ich hab ewig gebraucht"),
            ("Person B", "Der Nachtisch war der Hammer, ehrlich"),
            ("Person A", "Hab dich lieb, schlaf gut ❤️"),
            ("Person B", "Du auch, gute Nacht ❤️"),
        ],
    ]
    var lines: [ChatLine] = []
    for round in 0..<rounds {
        for (c, conversation) in conversations.enumerated() {
            for (i, message) in conversation.enumerated() {
                let t = start + Double(round * 27 + c * 9) * day + Double(i * 3) * minute
                lines.append(ChatLine(t: t, a: message.0, x: message.1))
            }
        }
    }
    return lines
}

/// A good answer for whichever task the prompt is.
func scriptedAnswer(_ prompt: String) -> String {
    if prompt.hasPrefix("Question:") {
        return #"{"note":"Person A bedankt sich für den schönen Abend und Person B antwortet herzlich."}"#
    }
    return #"{"topic":"Flohmarkt am Samstag","about":"Die beiden planen einen Ausflug zum Flohmarkt und freuen sich darauf.","tone":"warm","moment":2}"#
}

@Suite struct ReadingRuntimeTests {
    @Test func loadsTheWebPipeline() async throws {
        let runtime = try ReadingRuntime()
        #expect(ReadingRuntime.source.contains("SpiritFour/whatsanalyze"))
        let slice = Slice(id: "s1", kind: "warm", lines: [
            .init(n: 1, a: "Person A", x: "Kommst du morgen mit ins Kino?"),
            .init(n: 2, a: "Person B", x: "Gerne, welcher Film läuft denn?"),
        ])
        let task = try await runtime.describeSliceTask(slice, lang: "de")
        #expect(task.name == "slice")
        #expect(task.system.contains("German"))
        #expect(task.prompt.contains("2 Person B: Gerne, welcher Film läuft denn?"))
        #expect(task.maxTokens == 120)
    }

    @Test func checksEverySlot() async throws {
        let runtime = try ReadingRuntime()
        let slice = Slice(id: "s1", kind: "funny", lines: [
            .init(n: 1, a: "Person A", x: "Ich hab das Regal gestern endlich aufgebaut"),
            .init(n: 2, a: "Person B", x: "Und? Steht es gerade oder wackelt es?"),
            .init(n: 3, a: "Person A", x: "Es wackelt ein bisschen aber es hält 😂"),
        ])
        let good = try await runtime.checkSlice(
            raw: #"{"topic":"Das neue Regal","about":"Person A hat ein Regal aufgebaut, das ein bisschen wackelt.","tone":"playful","moment":3}"#,
            slice: slice, lang: "de")
        #expect(good.passed == 4, "\(good.issues)")

        // A name the excerpt doesn't have, a number it doesn't have, English.
        let bad = try await runtime.checkSlice(
            raw: #"{"topic":"Furniture","about":"Michael builds 4 shelves and they all wobble a lot today.","tone":"angry","moment":40}"#,
            slice: slice, lang: "de")
        #expect(bad.about == nil)
        #expect(bad.tone == nil)
        #expect(bad.moment == nil)
        #expect(bad.issues.contains("about:invented_name"))
        #expect(bad.issues.contains("about:invented_number"))

        let grounding = try await runtime.groundingIssues(
            "Michael says \"we need 4 screws\".", lang: "en", source: slice.source, aliases: slice.people)
        #expect(Set(grounding) == ["invented_name", "invented_number", "quote_not_in_source"])
        #expect(try await runtime.isInLanguage("Die beiden planen einen Ausflug und freuen sich sehr darauf", lang: "de"))
        #expect(try await !runtime.isInLanguage("They are planning a trip and they are looking forward to it", lang: "de"))
    }

    @Test func readsAChatWithAnyCompletion() async throws {
        let runtime = try ReadingRuntime()
        let input = ReadingInput(messages: sampleChat(), aliases: ["Person A", "Person B"], lang: "de",
                                 ask: ReadingAsk(question: "Wer meldet sich öfter?", me: "Person A"))
        let tasks = Counter()
        let saves = Counter()
        let reading = try await runtime.read(input, complete: { task in
            await tasks.add(task.name)
            return scriptedAnswer(task.prompt)
        }, onSave: { _ in Task { await saves.add("save") } })

        #expect(!reading.slices.isEmpty)
        let names = await tasks.items
        #expect(names.filter { $0 == "slice" }.count == reading.slices.count)
        #expect(names.last == "answer")
        let insights = try #require(try JSONSerialization.jsonObject(with: Data(reading.insightsJSON.utf8)) as? [String: Any])
        #expect(insights["summary"] is String)
        #expect((insights["answer"] as? String)?.isEmpty == false)
        #expect(reading.log.allSatisfy { $0.error == nil })
    }

    @Test func aRecoverableErrorCostsOnlyThatStep() async throws {
        let runtime = try ReadingRuntime()
        let input = ReadingInput(messages: sampleChat(), aliases: ["Person A", "Person B"], lang: "de")
        let reading = try await runtime.read(input, complete: { task in
            throw RecoverableModelError(reason: "guardrail", underlying: CancellationError())
        })
        #expect(!reading.slices.isEmpty)
        #expect(reading.log.allSatisfy { $0.error?.contains("guardrail") == true })
        #expect(reading.log.allSatisfy { $0.issues == ["unparsed"] })
        // The reading still comes, from counts and templates alone.
        #expect(reading.insightsJSON.contains("summary"))
    }

    @Test func anyOtherErrorEndsTheReadingAsItself() async throws {
        struct Unavailable: Error {}
        let runtime = try ReadingRuntime()
        let input = ReadingInput(messages: sampleChat(), aliases: ["Person A", "Person B"], lang: "de")
        await #expect(throws: Unavailable.self) {
            _ = try await runtime.read(input, complete: { _ in throw Unavailable() })
        }
    }

    /// SpiritFour/whatsanalyze#568 (still in web dev d9230b30): compose.js names the one
    /// who laughs most from `enough` (people with 20+ messages), which is
    /// empty in a short chat, so a short chat with many laughs throws
    /// "laugher is undefined" and gets no reading at all. Fix it in the web
    /// repo; this starts failing (telling you to drop it) once it's fixed.
    @Test func aShortChatFullOfLaughs() async throws {
        let runtime = try ReadingRuntime()
        let input = ReadingInput(messages: sampleChat(rounds: 1), aliases: ["Person A", "Person B"], lang: "de")
        await withKnownIssue("web #568: compose.js reads laugher.alias when no one has 20 messages") {
            _ = try await runtime.read(input, complete: { scriptedAnswer($0.prompt) })
        }
    }

    @Test func resumesFromSavedSteps() async throws {
        let runtime = try ReadingRuntime()
        let input = ReadingInput(messages: sampleChat(), aliases: ["Person A", "Person B"], lang: "en")
        let saved = Box<SavedSteps?>(nil)
        _ = try await runtime.read(input, complete: { scriptedAnswer($0.prompt) }, onSave: { saved.value = $0 })
        let state = try #require(saved.value)

        let calls = Counter()
        let again = try await runtime.read(input, saved: state, complete: { task in
            await calls.add(task.name)
            return scriptedAnswer(task.prompt)
        })
        #expect(await calls.items.isEmpty)
        #expect(again.log.allSatisfy { $0.resumed == true })
    }

    /// The same reading through `LanguageModelSession` and guided generation,
    /// with a model that isn't Apple's: what MLX and Private Cloud Compute
    /// plug into.
    @Test func readsWithAnyLanguageModel() async throws {
        let model = ReadingModel(ScriptedModel { prompt, guided in
            #expect(guided)
            return scriptedAnswer(prompt)
        })
        let runtime = try ReadingRuntime()
        let input = ReadingInput(messages: sampleChat(), aliases: ["Person A", "Person B"], lang: "de",
                                 ask: ReadingAsk(question: "Wer meldet sich öfter?", me: "Person A"))
        let reading = try await runtime.read(input, model: model)
        let first = try #require(reading.log.first)
        #expect(first.issues == [], "\(first.issues ?? []) \(first.raw ?? "")")
        let answer = try await model.complete(ModelTask(name: "slice", system: "Fill in the fields.", prompt: "Excerpt (1 messages, one conversation):\n1 Person A: Hallo", maxTokens: 120, temperature: 0.2))
        let decoded = try JSONDecoder().decode(SliceDescription.self, from: Data(answer.text.utf8))
        #expect(decoded.tone == "warm")
        #expect(decoded.moment == 2)
    }
}

actor Counter {
    private(set) var items: [String] = []
    func add(_ item: String) { items.append(item) }
}

final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
