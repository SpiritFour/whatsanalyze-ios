# OnDeviceReading

The AI reading of a chat, on the device: the web's constrained pipeline
(SpiritFour/whatsanalyze `utils/ai/onDevice/`, from #568) with its two model
tasks answered by any FoundationModels `LanguageModel`.

- **Code** counts everything with a number and picks a few short excerpts,
  each from one conversation.
- **The model** only fills schema-bound slots: `SliceDescription { topic,
  about, tone, moment }` for an excerpt and `QuestionNote { note }` for a
  question of the reader's own (`Slots.swift`, `@Generable`).
- **Code** checks every slot (`validate.js`) and writes the reading from the
  counts, the slots that passed and templates. A slot that fails costs a
  sentence, never the reading.

The web README (`utils/ai/onDevice/README.md`) is the spec.

## JavaScriptCore, not a Swift port

The pipeline runs as the web's own JavaScript, unchanged, in a
`JSContext` (`ReadingRuntime`). Swift owns only the model call.

- **One copy of the logic.** It's ~2,300 lines of string-heavy code: six
  languages of templates and word lists, Unicode regexes, the slot checks.
  It changed six times in its first two days as real chats showed problems
  (the last, ffd5dcd5, a day after the brief). A Swift port would need every
  such fix twice, and drift would be silent: a regex or word list slightly
  off gives a slightly different reading, not a failing build.
- **It was written for this.** The folder imports nothing from outside
  itself and touches no DOM, network or storage; the model is one function
  passed in.
- **The same code is measured.** The web's eval (`scripts/ai-eval/`) and
  this package's (`Packages/OnDeviceEval`) run the same prompts and checks, so
  their numbers compare.
- **It matches the app.** The app already runs the web's own code for the
  analysis, Wrapped and the PDF (`WebEmbed/`); a JSContext needs no web view,
  so the reading can run in tests and, later, in the background
  (`BGContinuedProcessingTask`), where a web view's JS stops.
- **Cost:** a 86 KB script, milliseconds per reading next to seconds per
  model call, and JSON across the bridge.

## Keeping it in sync

`Resources/onDevice.js` is generated: `js/bundle.sh` bundles the web's
folder with `js/entry.js` (which only exposes it to Swift) via esbuild.
`Resources/ONDEVICE_VERSION` names the commit.

```bash
# From a whatsanalyze checkout (now: #568's branch):
ESBUILD=/path/to/esbuild Packages/OnDeviceReading/js/bundle.sh ~/Developer/whatsanalyze/utils/ai/onDevice
# Once #568 is merged and WebEmbed is synced, the default is WebEmbed's copy:
Packages/OnDeviceReading/js/bundle.sh
```

## In the app

- `App/Core/OnDeviceModel.swift` takes `any LanguageModel` (Apple's
  on-device model by default; Private Cloud Compute in debug builds). The AI
  page (WebEmbed `ai.html`) sends its model requests there; one with a
  `response_format` schema (the pipeline's tasks, once WebEmbed is synced to
  #568) is answered with `ReadingModel` and the `@Generable` slots.
- `ReadingRuntime` runs the same pipeline natively, for the evaluations now
  and for a background reading later. It is a library of its own
  (`OnDeviceRuntime`, with `Resources/onDevice.js`), so the app doesn't carry
  the script before it uses it.

## Tests

```bash
swift test --package-path Packages/OnDeviceReading
```

The run, resuming, recoverable vs. fatal model errors, and a scripted
`LanguageModel` through `LanguageModelSession` and guided generation. One
known issue records a bug in the web pipeline (a short chat full of laughs
throws in `compose.js`); it fails once the web fixes it, to be removed.
