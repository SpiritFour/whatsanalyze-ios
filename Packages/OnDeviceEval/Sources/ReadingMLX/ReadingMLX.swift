import Foundation
import FoundationModels
import HuggingFace
import MLXFoundationModels
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

/// Downloaded models for the reading, run by MLX Swift on the GPU and seen
/// by the app as any other FoundationModels `LanguageModel`
/// (`MLXLanguageModel`): `LanguageModelSession` and `@Generable` work
/// unchanged, with the schema enforced by MLX's grammar (xgrammar).
public enum ReadingMLX {
    /// Qwen3.5-2B, 4-bit (mlx-community/Qwen3.5-2B-4bit, Apache 2.0, 1.7 GB
    /// on disk): the model the web's on-device reading was tuned on (it runs
    /// there through WebLLM). Thinking stays off: `.reasoning` isn't
    /// declared, so the adapter renders the chat template without it.
    ///
    /// - Parameter directory: a folder with the model's files (config,
    ///   tokenizer, safetensors). Nil downloads into the Hugging Face cache.
    public static func qwen35_2B(directory: URL? = nil) -> MLXLanguageModel {
        let configuration = directory.map {
            ModelConfiguration(directory: $0, extraEOSTokens: ["<|im_end|>"])
        } ?? LLMRegistry.qwen3_5_2b_4bit
        return MLXLanguageModel(
            configuration: configuration,
            capabilities: [.guidedGeneration],
            weightsLocation: { id in directory ?? hubSnapshot(id) },
            load: { configuration, progress in
                if let directory {
                    return try await loadModelContainer(
                        from: directory, using: #huggingFaceTokenizerLoader(), progress: progress)
                }
                return try await loadModelContainer(
                    from: #hubDownloader(), using: #huggingFaceTokenizerLoader(),
                    id: configuration.name, progress: progress)
            }
        )
    }

    /// Where the Hugging Face cache keeps a model's files.
    private static func hubSnapshot(_ id: String) -> URL {
        let cache = HubCache.default
        guard let repo = Repo.ID(rawValue: id) else { return cache.cacheDirectory }
        if let commit = cache.resolveRevision(repo: repo, kind: .model, ref: "main"),
           let snapshot = try? cache.snapshotPath(repo: repo, kind: .model, commitHash: commit) {
            return snapshot
        }
        return cache.repoDirectory(repo: repo, kind: .model)
    }
}
