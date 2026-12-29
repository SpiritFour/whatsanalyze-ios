import Foundation

/// One message as the pipeline reads it (`buildDigest`'s `messages`): time
/// in ms, the sender's placeholder ("Person A") and the scrubbed text.
public struct ChatLine: Codable, Sendable, Equatable {
    public var t: Double
    public var a: String
    public var x: String

    public init(t: Double, a: String, x: String) {
        self.t = t
        self.a = a
        self.x = x
    }
}

/// The reader's question: their own (`question`), or one of the page's
/// presets (`preset`), which the counted facts answer without the model.
public struct ReadingAsk: Codable, Sendable, Equatable {
    public var question: String?
    public var preset: String?
    /// The reader's placeholder, to be addressed as "you".
    public var me: String?

    public init(question: String? = nil, preset: String? = nil, me: String? = nil) {
        self.question = question
        self.preset = preset
        self.me = me
    }
}

/// What `readChat` reads: slice sizes are the phone's or the computer's.
public struct ReadingInput: Codable, Sendable {
    public enum Device: String, Codable, Sendable {
        case desktop, mobile
    }

    public var messages: [ChatLine]
    /// Placeholders, most active first.
    public var aliases: [String]
    /// "en", "de", "es", "fr", "pt" or "it": the reading's language.
    public var lang: String
    public var ask: ReadingAsk?
    public var device: Device

    public init(messages: [ChatLine], aliases: [String], lang: String, ask: ReadingAsk? = nil, device: Device = .mobile) {
        self.messages = messages
        self.aliases = aliases
        self.lang = lang
        self.ask = ask
        self.device = device
    }
}

/// One excerpt the model reads (`slices.js`): numbered lines of a single
/// conversation.
public struct Slice: Codable, Sendable, Equatable {
    public struct Line: Codable, Sendable, Equatable {
        public var n: Int
        public var a: String
        public var x: String
        /// Index of the message in the chat; nil for an excerpt made by hand.
        public var i: Int?

        public init(n: Int, a: String, x: String, i: Int? = nil) {
            self.n = n
            self.a = a
            self.x = x
            self.i = i
        }
    }

    public var id: String
    /// heated, warm, funny, longest, recent or era.
    public var kind: String
    public var day: Double?
    public var lines: [Line]
    public var keywords: [String]?

    public init(id: String, kind: String, day: Double? = nil, lines: [Line], keywords: [String]? = nil) {
        self.id = id
        self.kind = kind
        self.day = day
        self.lines = lines
        self.keywords = keywords
    }

    /// The placeholders writing in it, in order of appearance.
    public var people: [String] {
        var seen: [String] = []
        for line in lines where !seen.contains(line.a) { seen.append(line.a) }
        return seen
    }

    /// The excerpt as the checks read it: "Person A: text" per line.
    public var source: String {
        lines.map { "\($0.a): \($0.x)" }.joined(separator: "\n")
    }
}

/// `checkSlice`'s verdict: each slot the value to show, or nil (its
/// template is used), and why slots were dropped ("about:language", …).
public struct SliceCheck: Codable, Sendable, Equatable {
    public var topic: String?
    public var about: String?
    public var tone: String?
    public var moment: Int?
    public var issues: [String]

    /// Slots that passed, of four.
    public var passed: Int {
        [topic != nil, about != nil, tone != nil, moment != nil].filter { $0 }.count
    }
}

/// `checkNote`'s verdict on a question note.
public struct NoteCheck: Codable, Sendable, Equatable {
    public var note: String?
    public var issues: [String]
}

/// What a step of the run did (the pipeline's `log`).
public struct StepLog: Codable, Sendable {
    public var id: String
    public var task: String?
    public var raw: String?
    public var error: String?
    public var issues: [String]?
    public var resumed: Bool?
}

/// Where a reading is: `step` is a slice kind, "answer" or "write".
public struct ReadingProgress: Codable, Sendable, Equatable {
    public var done: Int
    public var total: Int
    public var step: String
}

/// A finished reading.
public struct Reading: Sendable {
    /// The reading (`ChatInsights`), as JSON with placeholders: what the AI
    /// page's report shows.
    public var insightsJSON: String
    public var slices: [Slice]
    public var log: [StepLog]
}

/// The run's finished steps (`onSave`), as JSON: handed back to resume.
public struct SavedSteps: Sendable, Equatable {
    public var json: String

    public init(json: String) {
        self.json = json
    }
}
