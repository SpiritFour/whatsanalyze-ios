import Foundation
import FoundationModels
import OnDeviceReading
import WebKit

/// Which model reads a chat. Any FoundationModels `LanguageModel` works
/// (`OnDeviceModel` takes `any LanguageModel`); these are the ones the app
/// offers. Apple's on-device model is the default and the only one in
/// release builds: Private Cloud Compute leaves the phone, which the app's
/// "never leaves this iPhone" doesn't allow for yet, and needs Apple to
/// grant the app access. A downloaded model (Qwen3.5-2B through MLX Swift,
/// `Packages/OnDeviceEval` `ReadingMLX`) is the third; it isn't linked into
/// the app yet (size, and a download screen).
enum AIModelChoice: String, CaseIterable, Identifiable {
    /// Apple's on-device model (`SystemLanguageModel`): nothing leaves the iPhone.
    case onDevice
    /// Apple's larger model on Private Cloud Compute: leaves the iPhone
    /// (end-to-end to Apple's servers), daily quota, needs Apple's grant.
    case privateCloud

    var id: String { rawValue }

    /// The model the reading uses. Debug builds can pick one in Settings.
    static var current: AIModelChoice {
        #if DEBUG
        AIModelChoice(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .onDevice
        #else
        .onDevice
        #endif
    }

    static let storageKey = "aiModel"

    var model: any LanguageModel {
        switch self {
        case .onDevice: SystemLanguageModel.default
        case .privateCloud: PrivateCloudComputeLanguageModel()
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .onDevice: "Apple on-device model"
        case .privateCloud: "Private Cloud Compute"
        }
    }

    var leavesDevice: Bool { self == .privateCloud }

    var availability: OnDeviceModel.Availability {
        switch self {
        case .onDevice:
            switch SystemLanguageModel.default.availability {
            case .available: .available
            case .unavailable(.deviceNotEligible): .notEligible
            case .unavailable(.appleIntelligenceNotEnabled): .notEnabled
            case .unavailable(.modelNotReady): .notReady
            case .unavailable: .unavailable
            }
        case .privateCloud:
            switch PrivateCloudComputeLanguageModel().availability {
            case .available: .available
            case .unavailable(.deviceNotEligible): .notEligible
            case .unavailable(.systemNotReady): .notReady
            case .unavailable: .unavailable
            }
        }
    }
}

/// The model answering the requests the web code's AI analysis makes
/// (`utils/ai/localModel.ts`; the `llm` message from WebEmbed's `ai.html`).
/// Requests are chat-style, as the site sends them to its own model: a
/// system message, user (and assistant) turns, a length and a temperature.
/// The answer is the text, or an error the web code reads like its own
/// model's ("exceed context window" makes it try again on less of the chat).
///
/// A request with a `response_format` schema is one of the web's on-device
/// reading tasks (`utils/ai/onDevice/`, SpiritFour/whatsanalyze#568): its
/// slots are generated as `SliceDescription` or `QuestionNote`
/// (`OnDeviceReading`), held to that shape by guided generation.
///
/// The model is any FoundationModels `LanguageModel`; by default Apple's
/// on-device model, so nothing leaves the device.
@MainActor
final class OnDeviceModel: NSObject, WKScriptMessageHandlerWithReply {
    enum Availability {
        case available
        /// This iPhone can't run the model.
        case notEligible
        /// Apple Intelligence is off in Settings.
        case notEnabled
        /// The model is still downloading, or the system isn't ready.
        case notReady
        case unavailable
    }

    let model: any LanguageModel

    init(model: any LanguageModel = AIModelChoice.current.model) {
        self.model = model
    }

    static var availability: Availability { AIModelChoice.current.availability }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let request = message.body as? [String: Any],
              let messages = request["messages"] as? [[String: Any]] else { return (nil, "Bad request") }
        let system = messages.first { $0["role"] as? String == "system" }?["content"] as? String ?? ""
        let turns: [Turn] = messages.compactMap { message in
            guard let role = message["role"] as? String, role != "system",
                  let content = message["content"] as? String else { return nil }
            return Turn(fromAssistant: role == "assistant", content: content)
        }
        let maxTokens = (request["max_tokens"] as? NSNumber)?.intValue
        let temperature = (request["temperature"] as? NSNumber)?.doubleValue

        if let name = Self.readingTask(request["response_format"]) {
            let task = ModelTask(
                name: name,
                system: system,
                prompt: turns.last?.content ?? "",
                maxTokens: maxTokens ?? 120,
                temperature: temperature ?? 0.2
            )
            do {
                let answer = try await ReadingModel(model).complete(task)
                return (["content": answer.text, "finish": "stop"], nil)
            } catch is RecoverableModelError {
                // That excerpt's slots fall back to the pipeline's templates
                // (an empty answer doesn't parse); the reading goes on.
                return (["content": "", "finish": "stop"], nil)
            } catch {
                return (nil, Self.describe(error))
            }
        }

        do {
            let text = try await Self.respond(system: system, turns: turns, maxTokens: maxTokens, temperature: temperature, model: model)
            return (["content": text, "finish": "stop"], nil)
        } catch {
            return (nil, Self.describe(error))
        }
    }

    struct Turn: Sendable {
        var fromAssistant: Bool
        var content: String
    }

    /// One answer, in a fresh session: each request carries all it needs,
    /// as the web code builds them for a model without memory.
    /// `model` is the reading's model unless one is given (the chat video
    /// asks with the default).
    nonisolated static func respond(system: String, turns: [Turn], maxTokens: Int?, temperature: Double?, model: any LanguageModel = AIModelChoice.current.model) async throws -> String {
        let session = LanguageModelSession(model: model, instructions: system)
        let prompt = turns.count <= 1
            ? turns.last?.content ?? ""
            : turns.map { "\($0.fromAssistant ? "Assistant" : "User"): \($0.content)" }.joined(separator: "\n\n")
        let options = GenerationOptions(temperature: temperature, maximumResponseTokens: maxTokens)
        return try await session.respond(to: prompt, options: options).content
    }

    /// Which reading task a `response_format` asks for, by its schema's
    /// slots: "slice" for an excerpt's description, "answer" for a question
    /// note, nil for anything else (answered as plain text).
    nonisolated static func readingTask(_ format: Any?) -> String? {
        guard let format = format as? [String: Any] else { return nil }
        let schema: [String: Any]?
        if let text = format["schema"] as? String {
            schema = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
        } else {
            schema = format["schema"] as? [String: Any]
        }
        guard let properties = schema?["properties"] as? [String: Any] else { return nil }
        switch Set(properties.keys) {
        case ["topic", "about", "tone", "moment"]: return "slice"
        case ["note"]: return "answer"
        default: return nil
        }
    }

    /// The error as the web code tells errors apart (utils/ai/localErrors.js).
    nonisolated static func describe(_ error: Error) -> String {
        if let error = error as? LanguageModelError {
            switch error {
            case .contextSizeExceeded: return "Prompt would exceed context window"
            case .guardrailViolation, .refusal: return "guardrail: the model declined"
            case .unsupportedLanguageOrLocale: return "unsupported language"
            case .rateLimited: return "rate limited: try again later"
            default: return error.localizedDescription
            }
        }
        guard let error = error as? LanguageModelSession.GenerationError else { return error.localizedDescription }
        switch error {
        case .exceededContextWindowSize: return "Prompt would exceed context window"
        case .guardrailViolation: return "guardrail: the on-device model declined"
        case .unsupportedLanguageOrLocale: return "unsupported language"
        case .assetsUnavailable: return "model not ready"
        default: return error.localizedDescription
        }
    }
}
