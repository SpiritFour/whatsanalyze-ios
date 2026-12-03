import FoundationModels

/// What the model fills for one excerpt (`tasks.js` `describeSlice`). Guided
/// generation holds the answer to this shape; `validate.js` `checkSlice` then
/// keeps or drops each slot, and a dropped one falls back to a template.
///
/// The descriptions are the web README's, the tones `templates.js` `TONES`.
@Generable
public struct SliceDescription: Codable, Sendable, Equatable {
    @Guide(description: "What they talk about, 1-4 words")
    public var topic: String

    @Guide(description: "One short sentence on what happens, no names")
    public var about: String

    @Guide(description: "The overall tone", .anyOf(["warm", "playful", "practical", "supportive", "tense", "sad"]))
    public var tone: String

    @Guide(description: "Number of the most memorable message")
    public var moment: Int

    public init(topic: String, about: String, tone: String, moment: Int) {
        self.topic = topic
        self.about = about
        self.tone = tone
        self.moment = moment
    }
}

/// The note on a question of the reader's own (`tasks.js` `answerQuestion`),
/// checked by `validate.js` `checkNote`.
@Generable
public struct QuestionNote: Codable, Sendable, Equatable {
    @Guide(description: "1 or 2 sentences on what the excerpt shows that bears on the question")
    public var note: String

    public init(note: String) {
        self.note = note
    }
}

/// One short model call of the pipeline: what `tasks.js` hands `complete`.
/// The task's JSON schema isn't read: the Swift types above are the schema.
public struct ModelTask: Codable, Sendable, Equatable {
    /// "slice" (→ `SliceDescription`) or "answer" (→ `QuestionNote`).
    public var name: String
    public var system: String
    public var prompt: String
    public var maxTokens: Int
    public var temperature: Double

    public init(name: String, system: String, prompt: String, maxTokens: Int, temperature: Double) {
        self.name = name
        self.system = system
        self.prompt = prompt
        self.maxTokens = maxTokens
        self.temperature = temperature
    }
}
