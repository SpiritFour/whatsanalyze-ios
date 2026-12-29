import Foundation
import FoundationModels
import OnDeviceReading
import OnDeviceRuntime
import ReadingMLX
import Testing

/// Prints a model's raw output for a few excerpts under a few settings:
/// unguided text, and guided generation with the pipeline's temperature,
/// greedy and nucleus sampling. For looking into a model's failures, not
/// part of the comparison. READING_EVAL_PROBE=1 (and the model variables).
@Suite struct ProbeTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["READING_EVAL_PROBE"] != nil), arguments: EvalModelID.selected)
    func rawOutput(_ id: EvalModelID) async throws {
        guard case .success(let reading) = await id.make() else { return }
        let runtime = try ReadingRuntime()
        let all = try Excerpt.all()
        let settings: [(String, Bool, GenerationOptions)] = [
            ("text t0.2", false, GenerationOptions(temperature: 0.2, maximumResponseTokens: 200)),
            ("guided t0.2", true, GenerationOptions(temperature: 0.2, maximumResponseTokens: 120)),
            ("guided greedy", true, GenerationOptions(sampling: .greedy, maximumResponseTokens: 120)),
            ("guided p0.8 t0.7", true, GenerationOptions(sampling: .random(probabilityThreshold: 0.8), temperature: 0.7, maximumResponseTokens: 120)),
        ]
        for excerpt in [all[0], all[2], all[30], all[32]] {
            let task = try await runtime.describeSliceTask(excerpt.slice, lang: excerpt.lang)
            for (label, guided, options) in settings {
                let session = LanguageModelSession(model: reading.model, instructions: task.system)
                let started = ContinuousClock.now
                do {
                    let text: String
                    if guided {
                        text = try await session.respond(to: task.prompt, schema: SliceDescription.generationSchema, options: options).content.jsonString
                    } else {
                        text = try await session.respond(to: task.prompt, options: options).content
                    }
                    let flat = text.replacingOccurrences(of: "\n", with: " ")
                    print("[\(id.rawValue)] \(excerpt.id) \(label), \(ContinuousClock.now - started): \(flat)")
                } catch {
                    print("[\(id.rawValue)] \(excerpt.id) \(label): \(error)")
                }
            }
        }
    }
}
