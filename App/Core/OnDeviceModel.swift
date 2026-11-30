import Foundation
import FoundationModels
import WebKit

/// Apple's on-device model (Foundation Models), answering the requests the
/// web code's AI analysis makes (`utils/ai/localModel.ts`; the `llm`
/// message from WebEmbed's `ai.html`). Requests are chat-style, as the site
/// sends them to its own model: a system message, user (and assistant)
/// turns, a length and a temperature. The answer is the text, or an error
/// the web code reads like its own model's ("exceed context window" makes it
/// try again on less of the chat).
///
/// Nothing leaves the device: the model runs locally.
@MainActor
final class OnDeviceModel: NSObject, WKScriptMessageHandlerWithReply {
    enum Availability {
        case available
        /// This iPhone can't run Apple Intelligence.
        case notEligible
        /// Apple Intelligence is off in Settings.
        case notEnabled
        /// The model is still downloading.
        case notReady
        case unavailable
    }

    static var availability: Availability {
        switch SystemLanguageModel.default.availability {
        case .available: .available
        case .unavailable(.deviceNotEligible): .notEligible
        case .unavailable(.appleIntelligenceNotEnabled): .notEnabled
        case .unavailable(.modelNotReady): .notReady
        case .unavailable: .unavailable
        }
    }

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
        do {
            let text = try await Self.respond(system: system, turns: turns, maxTokens: maxTokens, temperature: temperature)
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
    nonisolated static func respond(system: String, turns: [Turn], maxTokens: Int?, temperature: Double?) async throws -> String {
        let session = LanguageModelSession(instructions: system)
        let prompt = turns.count <= 1
            ? turns.last?.content ?? ""
            : turns.map { "\($0.fromAssistant ? "Assistant" : "User"): \($0.content)" }.joined(separator: "\n\n")
        let options = GenerationOptions(temperature: temperature, maximumResponseTokens: maxTokens)
        return try await session.respond(to: prompt, options: options).content
    }

    /// The error as the web code tells errors apart (utils/ai/localErrors.js).
    nonisolated static func describe(_ error: Error) -> String {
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
