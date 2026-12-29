import Foundation
import JavaScriptCore
import OnDeviceReading

/// The web's on-device reading (`utils/ai/onDevice/`, Resources/onDevice.js)
/// in a JavaScriptCore context of its own: no web view, so it runs in tests,
/// in evaluations and, later, in the background.
///
/// The JS is the web's, unchanged (js/bundle.sh): it counts, picks the
/// excerpts, writes the prompts, checks every slot and composes the reading.
/// Swift only answers `complete(task)`, with whatever model it's given.
///
/// An actor: a JSContext is used from one place at a time.
public actor ReadingRuntime {
    private let context: JSContext
    private let onDevice: JSValue
    private let errors = ScriptErrors()
    /// A model error that ended the run, to throw as itself (not as the
    /// string JS turned it into).
    private var fatal: Error?

    /// The web commit the bundled pipeline comes from (ONDEVICE_VERSION).
    public static let source: String = {
        guard let url = Bundle.module.url(forResource: "ONDEVICE_VERSION", withExtension: nil),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "unknown" }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    public init() throws {
        guard let url = Bundle.module.url(forResource: "onDevice", withExtension: "js"),
              let script = try? String(contentsOf: url, encoding: .utf8) else {
            throw ReadingError.script("onDevice.js is missing from the bundle")
        }
        guard let context = JSContext() else { throw ReadingError.script("no JavaScript context") }
        context.name = "OnDeviceReading"
        let errors = self.errors
        context.exceptionHandler = { _, exception in
            errors.record(exception?.toString() ?? "unknown error")
        }
        context.evaluateScript(script, withSourceURL: url)
        if let message = errors.take() { throw ReadingError.script(message) }
        guard let onDevice = context.objectForKeyedSubscript("OnDevice"), onDevice.isObject else {
            throw ReadingError.script("onDevice.js defined no OnDevice")
        }
        self.context = context
        self.onDevice = onDevice
    }

    // MARK: - The reading

    /// Reads a chat: the web's `readChat`, with `complete` answering each
    /// model task with the model's raw text. Throw `RecoverableModelError`
    /// from it to let only that step's slots fall back.
    ///
    /// `saved` resumes a run cut short; `onSave` gets the state after every
    /// model step.
    public func read(
        _ input: ReadingInput,
        saved: SavedSteps? = nil,
        complete: @escaping @Sendable (ModelTask) async throws -> String,
        onProgress: @escaping @Sendable (ReadingProgress) -> Void = { _ in },
        onSave: @escaping @Sendable (SavedSteps) -> Void = { _ in }
    ) async throws -> Reading {
        fatal = nil
        let context = self.context

        let runtime = self
        let completeBlock: @convention(block) (String) -> JSValue? = { taskJSON in
            Self.promise(in: context, runtime: runtime, taskJSON: taskJSON, complete: complete)
        }
        let progressBlock: @convention(block) (String) -> Void = { json in
            if let progress = try? JSONDecoder().decode(ReadingProgress.self, from: Data(json.utf8)) {
                onProgress(progress)
            }
        }
        let saveBlock: @convention(block) (String) -> Void = { json in
            onSave(SavedSteps(json: json))
        }

        let inputJSON = String(decoding: try JSONEncoder().encode(input), as: UTF8.self)
        let promise = onDevice.invokeMethod("readChat", withArguments: [
            inputJSON,
            saved?.json ?? NSNull(),
            Self.function(unsafeBitCast(completeBlock, to: AnyObject.self), in: context),
            Self.function(unsafeBitCast(progressBlock, to: AnyObject.self), in: context),
            Self.function(unsafeBitCast(saveBlock, to: AnyObject.self), in: context),
        ])
        if let message = errors.take() { throw ReadingError.script(message) }
        guard let promise else { throw ReadingError.script("readChat returned nothing") }

        let json: String
        do {
            json = try await withCheckedThrowingContinuation { continuation in
            let once = Once(continuation)
            let done: @convention(block) (JSValue) -> Void = { value in once.resume(returning: value.toString() ?? "") }
            let failed: @convention(block) (JSValue) -> Void = { value in
                let message = value.objectForKeyedSubscript("message")?.toString() ?? value.toString() ?? "failed"
                once.resume(throwing: ReadingError.script(message))
            }
            promise.invokeMethod("then", withArguments: [
                Self.function(unsafeBitCast(done, to: AnyObject.self), in: context),
                Self.function(unsafeBitCast(failed, to: AnyObject.self), in: context),
            ])
            }
        } catch {
            throw fatal ?? error
        }

        struct Raw: Decodable {
            var insights: String
            var slices: [Slice]
            var log: [StepLog]
        }
        let raw = try JSONDecoder().decode(Raw.self, from: Data(json.utf8))
        return Reading(insightsJSON: raw.insights, slices: raw.slices, log: raw.log)
    }

    /// Reads a chat with a model: `read` with `model.complete`.
    public func read(
        _ input: ReadingInput,
        model: ReadingModel,
        saved: SavedSteps? = nil,
        onProgress: @escaping @Sendable (ReadingProgress) -> Void = { _ in },
        onSave: @escaping @Sendable (SavedSteps) -> Void = { _ in }
    ) async throws -> Reading {
        try await read(input, saved: saved, complete: { try await model.complete($0).text }, onProgress: onProgress, onSave: onSave)
    }

    /// A Swift block as a JS function. (`JSValue(object:in:)` gives null
    /// for a block; going through a global is the documented way.)
    private nonisolated static func function(_ block: AnyObject, in context: JSContext) -> JSValue {
        let key = "__swiftFunction" as NSString
        context.setObject(block, forKeyedSubscript: key)
        let value = context.objectForKeyedSubscript(key)!
        context.evaluateScript("delete globalThis.__swiftFunction")
        return value
    }

    /// The promise `complete(task)` hands the JS: settled on this actor once
    /// the model has answered.
    private nonisolated static func promise(
        in context: JSContext,
        runtime: ReadingRuntime,
        taskJSON: String,
        complete: @escaping @Sendable (ModelTask) async throws -> String
    ) -> JSValue? {
        JSValue(newPromiseIn: context) { resolve, reject in
            guard let resolve, let reject else { return }
            let settle = Settle(resolve: resolve, reject: reject)
            Task.detached {
                do {
                    let task = try JSONDecoder().decode(ModelTask.self, from: Data(taskJSON.utf8))
                    let text = try await complete(task)
                    await runtime.resolve(settle, with: text)
                } catch {
                    await runtime.reject(settle, with: error)
                }
            }
        }
    }

    private func resolve(_ settle: Settle, with text: String) {
        settle.resolve.call(withArguments: [text])
    }

    private func reject(_ settle: Settle, with error: Error) {
        let message = String(describing: error)
        let jsError = JSValue(newErrorFromMessage: message, in: context)
        if error is RecoverableModelError {
            jsError?.setValue(true, forProperty: "recoverable")
        } else {
            fatal = error
        }
        settle.reject.call(withArguments: [jsError as Any])
    }

    // MARK: - The pipeline's steps, one at a time (for evaluations)

    /// The prompt for describing one excerpt (`describeSlice`).
    public func describeSliceTask(_ slice: Slice, lang: String) throws -> ModelTask {
        try call("describeSlice", SliceArgs(slice: slice, lang: lang))
    }

    /// The prompt for a note on the reader's question (`answerQuestion`).
    public func answerQuestionTask(question: String, me: String?, lang: String, facts: [String], topics: [String], slice: Slice?) throws -> ModelTask {
        struct Args: Encodable {
            var question: String
            var me: String?
            var lang: String
            var facts: [String]
            var topics: [String]
            var slice: Slice?
        }
        return try call("answerQuestion", Args(question: question, me: me, lang: lang, facts: facts, topics: topics, slice: slice))
    }

    /// `checkSlice` on a model's raw answer.
    public func checkSlice(raw: String, slice: Slice, lang: String) throws -> SliceCheck {
        struct Args: Encodable {
            var answer: JSONText
            var slice: Slice
            var lang: String
        }
        return try call("checkSlice", Args(answer: try parsed(raw), slice: slice, lang: lang))
    }

    /// `checkNote` on a model's raw answer; `source` is all the model saw.
    public func checkNote(raw: String, lang: String, source: String, aliases: [String]) throws -> NoteCheck {
        struct Args: Encodable {
            var answer: JSONText
            var lang: String
            var source: String
            var aliases: [String]
        }
        return try call("checkNote", Args(answer: try parsed(raw), lang: lang, source: source, aliases: aliases))
    }

    /// What a piece of model prose made up: people, quotes, first names or
    /// numbers its source doesn't have (`proseIssues`' grounding checks).
    public func groundingIssues(_ text: String, lang: String, source: String, aliases: [String]) throws -> [String] {
        struct Args: Encodable {
            var text: String
            var lang: String
            var source: String
            var aliases: [String]
        }
        return try call("groundingIssues", Args(text: text, lang: lang, source: source, aliases: aliases))
    }

    /// Is the text in `lang`, by `language.js` (short texts pass)?
    public func isInLanguage(_ text: String, lang: String) throws -> Bool {
        struct Args: Encodable {
            var text: String
            var lang: String
        }
        return try call("isInLanguage", Args(text: text, lang: lang))
    }

    /// The language a text is most likely in ("de", "en", …), or nil when
    /// it has too few telling words (`language.js` `detectLanguage`).
    public func detectLanguage(_ text: String) throws -> String? {
        struct Args: Encodable { var text: String }
        return try call("detectLanguage", Args(text: text))
    }

    /// An excerpt as the prompt shows it ("3 Person B: text" per line).
    public func sliceText(_ slice: Slice) throws -> String {
        struct Args: Encodable { var slice: Slice }
        return try call("sliceText", Args(slice: slice))
    }

    private struct SliceArgs: Encodable {
        var slice: Slice
        var lang: String
    }

    /// A model's answer as `parseAnswer` reads it (code fences, a word
    /// before it, a `<think>` block): the JSON object, or nil.
    public func parseAnswer(_ raw: String) throws -> [String: Any]? {
        let json = try parsed(raw).json
        return (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    /// The model's JSON as `parseAnswer` reads it, as raw JSON to pass on.
    private func parsed(_ raw: String) throws -> JSONText {
        struct Args: Encodable { var raw: String }
        let value = onDevice.invokeMethod("call", withArguments: ["parseAnswer", try encode(Args(raw: raw))])
        if let message = errors.take() { throw ReadingError.script(message) }
        return JSONText(json: value?.toString() ?? "null")
    }

    private func call<Result: Decodable>(_ step: String, _ args: some Encodable) throws -> Result {
        let value = onDevice.invokeMethod("call", withArguments: [step, try encode(args)])
        if let message = errors.take() { throw ReadingError.script(message) }
        guard let json = value?.toString() else { throw ReadingError.script("\(step) returned nothing") }
        return try JSONDecoder().decode(Result.self, from: Data(json.utf8))
    }

    private func encode(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }
}

public enum ReadingError: Error, CustomStringConvertible {
    /// The JS threw: a bug, or "no_messages" for a chat without text.
    case script(String)

    public var description: String {
        switch self {
        case .script(let message): message
        }
    }
}

// MARK: - Plumbing

/// JSON text that encodes as itself, to hand the JS an object verbatim.
private struct JSONText: Encodable {
    var json: String

    func encode(to encoder: Encoder) throws {
        let value = try JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])
        var container = encoder.singleValueContainer()
        try container.encode(AnyJSON(value))
    }
}

private struct AnyJSON: Encodable {
    var value: Any

    init(_ value: Any) {
        self.value = value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case is NSNull: try container.encodeNil()
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID(): try container.encode(number.boolValue)
        case let number as NSNumber: try container.encode(number.doubleValue)
        case let string as String: try container.encode(string)
        case let array as [Any]: try container.encode(array.map(AnyJSON.init))
        case let object as [String: Any]: try container.encode(object.mapValues(AnyJSON.init))
        default: try container.encodeNil()
        }
    }
}

/// A JS promise's resolve and reject, carried to the actor that settles it.
/// Only the runtime's actor calls them.
private struct Settle: @unchecked Sendable {
    let resolve: JSValue
    let reject: JSValue
}

/// Exceptions the context reports, read after each call into it.
private final class ScriptErrors: @unchecked Sendable {
    private let lock = NSLock()
    private var message: String?

    func record(_ message: String) {
        lock.withLock { self.message = message }
    }

    func take() -> String? {
        lock.withLock {
            defer { message = nil }
            return message
        }
    }
}

/// A continuation resumed at most once (a promise settles once, but be safe).
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Error>?

    init(_ continuation: CheckedContinuation<String, Error>) {
        self.continuation = continuation
    }

    func resume(returning value: String) {
        lock.withLock {
            continuation?.resume(returning: value)
            continuation = nil
        }
    }

    func resume(throwing error: Error) {
        lock.withLock {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }
}
