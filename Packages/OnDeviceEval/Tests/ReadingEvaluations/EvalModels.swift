import Foundation
import FoundationModels
import OnDeviceReading
import OnDeviceRuntime
import ReadingMLX

/// The three models the reading can use, by the id the suite is run with:
///
///     READING_EVAL_MODELS=system,pcc,qwen   (default: all three)
///     READING_EVAL_QWEN_DIR=/path/to/Qwen3.5-2B-4bit   (else downloaded)
///
/// Through xcodebuild, prefix them with TEST_RUNNER_.
enum EvalModelID: String, CaseIterable, Codable, Sendable, CustomStringConvertible {
    case system, pcc, qwen

    var description: String {
        switch self {
        case .system: "Apple on-device (SystemLanguageModel)"
        case .pcc: "Private Cloud Compute"
        case .qwen: "Qwen3.5-2B 4-bit (MLX Swift)"
        }
    }

    static var selected: [EvalModelID] {
        guard let list = ProcessInfo.processInfo.environment["READING_EVAL_MODELS"] else { return allCases }
        return list.split(separator: ",").compactMap { EvalModelID(rawValue: $0.trimmingCharacters(in: .whitespaces)) }
    }

    /// The model, or why it can't be measured here.
    func make() async -> Result<ReadingModel, Unmeasured> {
        switch self {
        case .system:
            switch SystemLanguageModel.default.availability {
            case .available: return .success(ReadingModel(SystemLanguageModel.default))
            case .unavailable(let reason): return .failure(Unmeasured("Apple Intelligence unavailable: \(reason)"))
            }
        case .pcc:
            let model = PrivateCloudComputeLanguageModel()
            if case .unavailable(let reason) = model.availability {
                return .failure(Unmeasured("Private Cloud Compute unavailable: \(reason)"))
            }
            // Availability says yes before Apple has granted the app access;
            // the first request says no.
            do {
                let session = LanguageModelSession(model: model)
                _ = try await session.respond(to: "Say ok.", options: GenerationOptions(maximumResponseTokens: 4))
                return .success(ReadingModel(model))
            } catch {
                let text = String(describing: error)
                let reason = text.contains("ModelManagerError error 1046") || text.contains("Code=1046")
                    ? "ModelManagerError 1046, session not permitted; likely no Private Cloud Compute access granted yet"
                    : String(text.prefix(160))
                return .failure(Unmeasured("first request refused (\(reason))"))
            }
        case .qwen:
            let directory = ProcessInfo.processInfo.environment["READING_EVAL_QWEN_DIR"].map { URL(fileURLWithPath: $0) }
            return .success(ReadingModel(ReadingMLX.qwen35_2B(directory: directory)))
        }
    }
}

struct Unmeasured: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}

/// One model call at a time: the on-device model serves one request at a
/// time anyway, and latency is only comparable without overlap.
actor Gate {
    static let shared = Gate()
    private var busy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func run<T: Sendable>(_ work: @Sendable () async throws -> T) async throws -> T {
        if busy {
            await withCheckedContinuation { waiting.append($0) }
        }
        busy = true
        defer {
            if waiting.isEmpty { busy = false } else { waiting.removeFirst().resume() }
        }
        return try await work()
    }
}
