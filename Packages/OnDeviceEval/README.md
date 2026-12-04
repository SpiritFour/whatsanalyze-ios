# OnDeviceEval

Compares the models the on-device reading can use, on the same pipeline
(`OnDeviceReading`, the web's `utils/ai/onDevice/`) and the same excerpts:

| id | Model | Runs | Leaves the phone |
| --- | --- | --- | --- |
| `system` | Apple's on-device model (`SystemLanguageModel`) | Apple Intelligence devices | no |
| `pcc` | Apple's model on Private Cloud Compute (`PrivateCloudComputeLanguageModel`) | needs Apple to grant the app access | yes |
| `qwen` | Qwen3.5-2B 4-bit through MLX Swift (`ReadingMLX`, an `MLXLanguageModel`) | 1.7 GB download, Apple silicon GPU | no |

All three are a FoundationModels `LanguageModel`, so the same
`LanguageModelSession` code and the same `@Generable` slots serve each.

## The suite

`Tests/ReadingEvaluations/Fixtures/`: 60 made-up excerpts, 30 German and 30
English, as the pipeline would pick them (heated, warm, funny, longest,
recent, era; two people or a group), each with the tone a reader would give
it. Ten carry a question of the reader's own with the counted facts the page
would show. They mention times, prices and third people by name, so a model
that invents one is caught. **Everything in the fixtures is synthetic.**

Each excerpt is one call with the prompt `tasks.js` writes, scored on the
model's raw answer with the pipeline's own checks (`validate.js`):

- **Slots kept**: of `topic`, `about`, `tone`, `moment`, the share
  `checkSlice` keeps (the rest fall back to templates). **Notes kept**: the
  same for the question notes (`checkNote`).
- **Grounded**: the raw prose names no person, placeholder, quote or number
  the excerpt doesn't have.
- **Language**: the raw `about` (or note) is in the excerpt's language.
- **Tone agrees**: the tone is the fixture's (a person's call; soft).
- **Latency**: wall time of each call, one at a time; the first call (model
  load) is timed apart.

It's an Xcode Evaluation (`ReadingEvaluation`, the Evaluations framework in
Xcode 27) run from Swift Testing; the run also writes Apple's result JSON.

## Run

MLX compiles Metal shaders, so use xcodebuild (needs the Metal toolchain:
`xcodebuild -downloadComponent MetalToolchain`):

```bash
cd Packages/OnDeviceEval
TEST_RUNNER_READING_EVAL_MODELS=system,pcc,qwen \
TEST_RUNNER_READING_EVAL_QWEN_DIR=$HOME/.cache/whatsanalyze-ai-eval/mlx/Qwen3.5-2B-4bit \
TEST_RUNNER_READING_EVAL_OUT=$HOME/whatsanalyze-ai-eval/ios \
xcodebuild test -scheme OnDeviceEval -destination 'platform=macOS' \
  -only-testing:ReadingEvaluations/ModelComparisonTests
```

Without `READING_EVAL_QWEN_DIR` the model is downloaded into the Hugging Face
cache (`huggingface-cli download mlx-community/Qwen3.5-2B-4bit` does the same).
Results: `<model>.json`, `<model>-outcomes.json` (every answer),
`evaluations-<model>/` (Apple's) and `comparison.md`.

### Real chats

Add `TEST_RUNNER_READING_EVAL_CHATS=$HOME/whatsanalyze-test-chats` and
`-only-testing:ReadingEvaluations/RealChatTests`. Each export is anonymized
as the web's `buildDigest` does (`Anonymizer`), read whole with each model,
and only aggregate numbers are written (`real-<model>.json`,
`real-comparison.md`): no message, name or answer. Real chats never go into
the repo, and nothing from them goes into a PR.

## Results

See the PR that added this package for the latest table; rerun to refresh.
