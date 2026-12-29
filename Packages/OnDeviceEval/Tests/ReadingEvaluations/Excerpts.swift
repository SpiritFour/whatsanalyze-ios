import Foundation
import OnDeviceReading
import OnDeviceRuntime

/// One made-up excerpt (Fixtures/excerpts-*.json): the kind of slice the
/// pipeline would pick, the tone a person would give it, and for some a
/// question of the reader's own with the counted facts the page would show.
/// Everything in the fixtures is synthetic; real chats never go in here.
struct Excerpt: Codable, Sendable {
    struct Question: Codable, Sendable {
        var text: String
        var me: String?
        var facts: [String]
    }

    var id: String
    var lang: String
    var kind: String
    /// The tone a reader would give it: one of the six.
    var tone: String
    /// "A: text" per message; A is "Person A".
    var lines: [String]
    var question: Question?

    var slice: Slice {
        Slice(id: id, kind: kind, lines: lines.enumerated().map { index, line in
            let parts = line.split(separator: ":", maxSplits: 1)
            let who = parts[0].trimmingCharacters(in: .whitespaces)
            let text = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
            return Slice.Line(n: index + 1, a: "Person \(who)", x: text)
        })
    }

    static func all() throws -> [Excerpt] {
        try ["de", "en"].flatMap { lang -> [Excerpt] in
            guard let url = Bundle.module.url(forResource: "excerpts-\(lang)", withExtension: "json", subdirectory: "Fixtures") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try JSONDecoder().decode([Excerpt].self, from: Data(contentsOf: url))
        }
    }
}

/// One model call of the suite: an excerpt's description, or the note on
/// its question.
struct ExcerptSample: Codable, Sendable {
    enum Task: String, Codable, Sendable {
        case slice, answer
    }

    var excerpt: Excerpt
    var task: Task

    static func all() throws -> [ExcerptSample] {
        try Excerpt.all().flatMap { excerpt in
            [ExcerptSample(excerpt: excerpt, task: .slice)]
                + (excerpt.question == nil ? [] : [ExcerptSample(excerpt: excerpt, task: .answer)])
        }
    }
}

/// What a model did with one sample, measured on its raw answer (before the
/// pipeline drops what fails), plus what the pipeline kept.
struct Outcome: Codable, Sendable {
    var sample: String
    var lang: String
    var task: ExcerptSample.Task
    /// The answer as the model gave it; "" when it gave none.
    var raw: String
    /// Why it gave none (guardrail, refusal, context, decoding).
    var error: String?
    var seconds: Double
    var outputTokens: Int
    /// Slots `checkSlice` / `checkNote` kept, of `slotsTotal` (4 or 1).
    var slotsPassed: Int
    var slotsTotal: Int
    var issues: [String]
    /// Names, people, quotes or numbers the raw prose has and its source doesn't.
    var groundingIssues: [String]
    /// Whether the raw prose is in the excerpt's language; nil without prose.
    var inLanguage: Bool?
    /// The raw tone, and whether it's the one the fixture gives.
    var tone: String?
    var toneAgrees: Bool?
}
