import Foundation
import FoundationModels

/// Any FoundationModels model answering the pipeline's two tasks: Apple's
/// on-device model (`SystemLanguageModel`), Private Cloud Compute
/// (`PrivateCloudComputeLanguageModel`) or a downloaded one (MLX Swift's
/// `MLXLanguageModel`). All go through `LanguageModelSession`, and guided
/// generation holds each answer to `SliceDescription` or `QuestionNote`.
public struct ReadingModel: Sendable {
    public let model: any LanguageModel
    /// Holds each answer to the slots' schema (guided generation). Off, the
    /// model writes its JSON freely and the pipeline's `parseAnswer` reads
    /// it, as for a model without a grammar.
    public let guided: Bool

    public init(_ model: any LanguageModel, guided: Bool = true) {
        self.model = model
        self.guided = guided
    }

    /// One task, in a fresh session: each carries all it needs, as the
    /// pipeline builds them for a model without memory. The answer is the
    /// slots as JSON with the web's keys, which is what the JS parses.
    ///
    /// Throws `RecoverableModelError` when only this task's slots should fall
    /// back (the prompt didn't fit, the model declined this excerpt, its
    /// answer didn't decode). Anything else (the model isn't there, the
    /// language isn't supported, a quota) fails the reading.
    public func complete(_ task: ModelTask) async throws -> ModelAnswer {
        let started = ContinuousClock.now
        let session = LanguageModelSession(model: model, instructions: task.system)
        let options = GenerationOptions(temperature: task.temperature, maximumResponseTokens: task.maxTokens)
        do {
            // The answer is passed on as the model's JSON, not decoded into
            // the slot type: an answer missing a slot still has its others,
            // and validate.js decides slot by slot, as for the web's models.
            let schema: GenerationSchema? = switch task.name {
            case "slice": SliceDescription.generationSchema
            case "answer": QuestionNote.generationSchema
            default: nil
            }
            let text: String
            let usage: LanguageModelSession.Usage
            if guided, let schema {
                let response = try await session.respond(to: task.prompt, schema: schema, options: options)
                text = response.content.jsonString
                usage = response.usage
            } else {
                let response = try await session.respond(to: task.prompt, options: options)
                text = response.content
                usage = response.usage
            }
            return ModelAnswer(
                text: text,
                seconds: (ContinuousClock.now - started).seconds,
                inputTokens: usage.input.totalTokenCount,
                outputTokens: usage.output.totalTokenCount
            )
        } catch {
            if let reason = Self.recoverable(error) {
                throw RecoverableModelError(reason: reason, underlying: error)
            }
            throw error
        }
    }

    /// Why an error only costs this task its slots, or nil if it ends the
    /// reading. The web marks only a prompt over the context recoverable; a
    /// guardrail or refusal on one excerpt (a fight, say) is that too here,
    /// as Apple's model declines what the web's models don't.
    public static func recoverable(_ error: Error) -> String? {
        if let error = error as? LanguageModelError {
            switch error {
            case .contextSizeExceeded: return "context"
            case .guardrailViolation: return "guardrail"
            case .refusal: return "refusal"
            default: return nil
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize: return "context"
            case .guardrailViolation: return "guardrail"
            case .refusal: return "refusal"
            case .decodingFailure: return "decoding"
            default: return nil
            }
        }
        return nil
    }
}

/// A model's answer to one task, with what the evaluations time it by.
public struct ModelAnswer: Sendable, Codable, Equatable {
    public var text: String
    public var seconds: Double
    public var inputTokens: Int
    public var outputTokens: Int

    public init(text: String, seconds: Double, inputTokens: Int, outputTokens: Int) {
        self.text = text
        self.seconds = seconds
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}

/// The model couldn't answer this task, but the reading goes on: the
/// pipeline uses its templates for this step's slots.
public struct RecoverableModelError: Error, CustomStringConvertible {
    public var reason: String
    public var underlying: Error

    public var description: String { "\(reason): \(underlying)" }
}

extension Duration {
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
