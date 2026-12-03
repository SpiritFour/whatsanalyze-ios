import Foundation
import FoundationModels

/// Any FoundationModels model answering the pipeline's two tasks: Apple's
/// on-device model (`SystemLanguageModel`), Private Cloud Compute
/// (`PrivateCloudComputeLanguageModel`) or a downloaded one (MLX Swift's
/// `MLXLanguageModel`). All go through `LanguageModelSession`, and guided
/// generation holds each answer to `SliceDescription` or `QuestionNote`.
public struct ReadingModel: Sendable {
    public let model: any LanguageModel

    public init(_ model: any LanguageModel) {
        self.model = model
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
            let text: String
            let usage: LanguageModelSession.Usage
            switch task.name {
            case "slice":
                let response = try await session.respond(to: task.prompt, generating: SliceDescription.self, options: options)
                text = try Self.json(response.content)
                usage = response.usage
            case "answer":
                let response = try await session.respond(to: task.prompt, generating: QuestionNote.self, options: options)
                text = try Self.json(response.content)
                usage = response.usage
            default:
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

    private static func json(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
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
