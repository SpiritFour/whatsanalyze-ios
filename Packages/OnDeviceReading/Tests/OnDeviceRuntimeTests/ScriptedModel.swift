import Foundation
import FoundationModels

/// A `LanguageModel` that answers from a script: shows that the reading
/// takes any model (Apple's, Private Cloud Compute, MLX) through the same
/// `LanguageModelSession` path, with no model on the machine.
struct ScriptedModel: LanguageModel {
    typealias Executor = ScriptedExecutor

    /// The answer's text for a request (its prompt and whether a schema
    /// holds it), as a model would stream it.
    let answer: @Sendable (_ prompt: String, _ guided: Bool) -> String

    var capabilities: LanguageModelCapabilities { LanguageModelCapabilities([.guidedGeneration]) }
    var executorConfiguration: ScriptedExecutor.Configuration { .init() }
}

struct ScriptedExecutor: LanguageModelExecutor {
    struct Configuration: Hashable, Sendable {}

    init(configuration: Configuration) {}

    func respond(
        to request: LanguageModelExecutorGenerationRequest,
        model: ScriptedModel,
        streamingInto channel: LanguageModelExecutorGenerationChannel
    ) async throws {
        let prompt = request.transcript.compactMap { entry -> String? in
            guard case .prompt(let prompt) = entry else { return nil }
            return prompt.segments.compactMap { segment in
                if case .text(let text) = segment { return text.content }
                return nil
            }.joined()
        }.last ?? ""
        let text = model.answer(prompt, request.schema != nil)
        await channel.send(.response(action: .appendText(text, tokenCount: max(1, text.count / 4))))
    }
}
