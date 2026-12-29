import ChatKit
import Foundation
import OnDeviceReading
import OnDeviceRuntime
import Testing

/// The whole reading on real exports, when READING_EVAL_CHATS names a
/// folder of them (`~/whatsanalyze-test-chats/`; never inside the repo).
/// Each chat is anonymized as the web's `buildDigest` does, read with each
/// model through the full pipeline, and only aggregate numbers are written
/// (`real-<model>.json`, `real-comparison.md`): no message, name or model
/// answer leaves the run.
@Suite(.serialized)
struct RealChatTests {
    static var folder: URL? {
        ProcessInfo.processInfo.environment["READING_EVAL_CHATS"].map { URL(fileURLWithPath: $0) }
    }

    @Test("Real chats, whole reading", .enabled(if: folder != nil), arguments: EvalModelID.selected)
    func realChats(_ id: EvalModelID) async throws {
        let out = Report.directory
        let source = ReadingRuntime.source
        let model: ReadingModel
        switch await id.make() {
        case .failure(let why):
            try Report.write(ModelReport(id, unmeasured: why.description, pipeline: source), prefix: "real-", to: out)
            return
        case .success(let made):
            model = made
        }
        let runtime = try ReadingRuntime()
        let files = try FileManager.default.contentsOfDirectory(at: Self.folder!, includingPropertiesForKeys: nil)
            .filter { ["txt", "zip"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var outcomes: [Outcome] = []
        var first: Double?
        var failedChats = 0
        for (index, file) in files.enumerated() {
            let chat = Chat.parse(try ChatArchive.readText(from: file), title: "")
            let (messages, aliases) = Anonymizer.lines(chat)
            guard messages.count >= 20 else { continue }
            let sample = messages.suffix(400).map(\.x).joined(separator: " ")
            let lang = try await runtime.detectLanguage(sample) ?? "en"
            let times = TimeLog()
            do {
                let reading = try await runtime.read(
                    ReadingInput(messages: messages, aliases: aliases, lang: lang, device: .mobile),
                    complete: { task in
                        let answer = try await Gate.shared.run { try await model.complete(task) }
                        await times.add(answer.seconds)
                        return answer.text
                    })
                let seconds = await times.all
                if first == nil { first = seconds.first }
                for (step, log) in reading.log.enumerated() where log.task == "slice" {
                    guard let slice = reading.slices.first(where: { $0.id == log.id }) else { continue }
                    outcomes.append(try await Self.outcome(
                        log, slice: slice, lang: lang, chat: "chat-\(index + 1)",
                        seconds: step < seconds.count ? seconds[step] : 0, runtime: runtime))
                }
            } catch {
                // The pipeline itself threw (see the known issue in
                // OnDeviceRuntimeTests): the reader would get no reading.
                failedChats += 1
            }
        }
        var report = ModelReport(id, outcomes: outcomes, firstCallSeconds: first ?? 0, pipeline: source)
        if failedChats > 0 { report.errors["chat failed in the pipeline"] = failedChats }
        try Report.write(report, prefix: "real-", to: out)
        print(try Report.comparison(in: out, prefix: "real-"))
    }

    /// A step of a real reading, scored as the suite scores an excerpt, with
    /// the answer itself left out.
    static func outcome(_ log: StepLog, slice: Slice, lang: String, chat: String, seconds: Double, runtime: ReadingRuntime) async throws -> Outcome {
        let raw = log.raw ?? ""
        let issues = log.issues ?? []
        let fields = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any] ?? [:]
        let dropped = Set(issues.compactMap { $0.split(separator: ":").first.map(String.init) })
        let passed = issues.contains("unparsed") ? 0 : 4 - dropped.intersection(["topic", "about", "tone", "moment"]).count
        let about = fields["about"] as? String
        let prose = [fields["topic"] as? String, about].compactMap { $0 }.joined(separator: ". ")
        let grounding = prose.isEmpty ? [] : try await runtime.groundingIssues(prose, lang: lang, source: slice.source, aliases: slice.people)
        let inLanguage: Bool? = if let about { try await runtime.isInLanguage(about, lang: lang) } else { nil }
        return Outcome(
            sample: chat, lang: lang, task: .slice,
            raw: raw.isEmpty ? "" : "(answered)", // never the answer itself
            error: log.error.map { String($0.prefix(while: { $0 != ":" })) },
            seconds: seconds, outputTokens: 0,
            slotsPassed: passed, slotsTotal: 4, issues: issues,
            groundingIssues: grounding, inLanguage: inLanguage,
            tone: nil, toneAgrees: nil)
    }
}

actor TimeLog {
    private(set) var all: [Double] = []
    func add(_ seconds: Double) { all.append(seconds) }
}

/// The web's `buildDigest` renaming and scrubbing (utils/ai/digest.js), for
/// the real-chat run: people become "Person A" (most messages first) in the
/// text too; links, emails, IBANs and phone numbers are blanked; media and
/// notices go; each message is cut at 280 characters.
enum Anonymizer {
    static func alias(_ index: Int) -> String {
        var label = ""
        var n = index
        repeat {
            label = String(UnicodeScalar(UInt8(65 + n % 26))) + label
            n = n / 26 - 1
        } while n >= 0
        return "Person \(label)"
    }

    static let media = try! NSRegularExpression(
        pattern: #"^<.*(omitted|omitido|omis|weggelassen|ausgeschlossen|omessi|ocultad|non inclus|nicht einbezogen)>$|^(image|video|audio|sticker|GIF|document) omitted$"#,
        options: [.caseInsensitive])

    static func lines(_ chat: Chat) -> (messages: [ChatLine], aliases: [String]) {
        let authors = chat.participants
        var patterns: [(NSRegularExpression, String)] = []
        var firstNames: [(NSRegularExpression, String)] = []
        for (i, author) in authors.enumerated() {
            let a = alias(i)
            patterns.append((wholeWord(author), a))
            let joined = author.replacingOccurrences(of: " ", with: "")
            if joined != author, joined.count >= 6 {
                patterns.append((try! NSRegularExpression(pattern: NSRegularExpression.escapedPattern(for: joined), options: [.caseInsensitive]), a))
            }
            let first = String(author.split(separator: " ").first ?? "")
            if first != author, first.count >= 3, !(first.first?.isNumber ?? false), !first.hasPrefix("+") {
                firstNames.append((wholeWord(first), a))
            }
        }
        patterns += firstNames
        let aliasOf = Dictionary(uniqueKeysWithValues: authors.enumerated().map { ($1, alias($0)) })

        var out: [ChatLine] = []
        for message in chat.participantMessages {
            guard let author = message.author, let a = aliasOf[author], message.attachment == nil else { continue }
            let text = message.message.replacingOccurrences(of: "\u{200E}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, !matches(media, text) else { continue }
            var x = scrub(text)
            for (pattern, alias) in patterns {
                x = pattern.stringByReplacingMatches(in: x, range: NSRange(x.startIndex..., in: x), withTemplate: NSRegularExpression.escapedTemplate(for: alias))
            }
            x = x.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if x.utf16.count > 280 { x = String(x.prefix(279)) + "…" }
            out.append(ChatLine(t: message.date.timeIntervalSince1970 * 1000, a: a, x: x))
        }
        return (out, authors.indices.map(alias))
    }

    private static func wholeWord(_ name: String) -> NSRegularExpression {
        try! NSRegularExpression(
            pattern: #"(?<![\p{L}\p{N}])"# + NSRegularExpression.escapedPattern(for: name) + #"(?![\p{L}\p{N}])"#,
            options: [.caseInsensitive])
    }

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func scrub(_ text: String) -> String {
        var x = text
        let rules: [(String, NSRegularExpression.Options, String)] = [
            (#"https?://\S+|www\.\S+"#, [.caseInsensitive], "[link]"),
            (#"[\w.+-]+@[\w-]+\.[\w.-]+"#, [], "[email]"),
            (#"\b[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,3})?\b"#, [], "[iban]"),
        ]
        for (pattern, options, template) in rules {
            let regex = try! NSRegularExpression(pattern: pattern, options: options)
            x = regex.stringByReplacingMatches(in: x, range: NSRange(x.startIndex..., in: x), withTemplate: template)
        }
        // Nine digits or more: a phone number, not a date.
        let phone = try! NSRegularExpression(pattern: #"\+?\d[\d\s\-/().]{6,}\d"#)
        for match in phone.matches(in: x, range: NSRange(x.startIndex..., in: x)).reversed() {
            guard let range = Range(match.range, in: x) else { continue }
            if x[range].filter(\.isNumber).count >= 9 { x.replaceSubrange(range, with: "[phone]") }
        }
        return x
    }
}
