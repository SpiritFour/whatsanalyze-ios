/**
 * The web's on-device reading (SpiritFour/whatsanalyze, utils/ai/onDevice/)
 * for JavaScriptCore: the pipeline runs unchanged, and this file only hands
 * it to Swift as one global, `OnDevice`. Everything crosses as JSON strings,
 * so Swift decodes plain Codable types and never walks JS objects.
 *
 * `@onDevice/` is the web's folder; bundle.sh points it at a checkout.
 */
import { readChat, PIPELINE_VERSION } from "@onDevice/pipeline.js";
import { answerQuestion, describeSlice, parseAnswer } from "@onDevice/tasks.js";
import { checkNote, checkSlice, proseIssues } from "@onDevice/validate.js";
import { detectLanguage, isInLanguage } from "@onDevice/language.js";
import { sliceText } from "@onDevice/slices.js";

/** Problems that mean the model made something up, not that it wrote badly. */
const GROUNDING = new Set([
  "unknown_person",
  "quote_not_in_source",
  "invented_name",
  "invented_number",
]);

/** The pure steps, for Swift's evaluations: name → (args) → result. */
const steps = {
  describeSlice: ({ slice, lang }) => describeSlice(slice, lang),
  answerQuestion: (input) => answerQuestion(input),
  parseAnswer: ({ raw }) => parseAnswer(raw),
  checkSlice: ({ answer, slice, lang }) => checkSlice(answer, slice, lang),
  checkNote: ({ answer, lang, source, aliases }) =>
    checkNote(answer, { lang, source, aliases }),
  sliceText: ({ slice }) => sliceText(slice),
  isInLanguage: ({ text, lang }) => isInLanguage(text, lang),
  detectLanguage: ({ text }) => detectLanguage(text),
  /** What a piece of model prose made up, whatever its size or language. */
  groundingIssues: ({ text, lang, source, aliases }) =>
    proseIssues(text, { lang, source, aliases, maxWords: 1e6 }).filter((i) =>
      GROUNDING.has(i),
    ),
};

globalThis.OnDevice = {
  version: PIPELINE_VERSION,

  /** One pure step: `call("checkSlice", '{"answer":…}')` → JSON. */
  call(name, argsJSON) {
    const step = steps[name];
    if (!step) throw new Error(`unknown step: ${name}`);
    return JSON.stringify(step(JSON.parse(argsJSON)) ?? null);
  },

  /**
   * readChat with Swift's callbacks. `savedJSON` is what `onSave` last got
   * (or null), to resume. `complete(taskJSON)` returns a promise
   * of the model's raw text (rejected with `recoverable` set when only that
   * step's slots should fall back). Resolves to the result as JSON, with
   * the reading itself as a string so the app can hand it to the page as is.
   */
  async readChat(inputJSON, savedJSON, complete, onProgress, onSave) {
    const input = JSON.parse(inputJSON);
    const result = await readChat({
      ...input,
      saved: savedJSON ? JSON.parse(savedJSON) : null,
      complete: (task) => complete(JSON.stringify(task)),
      onProgress: (p) => onProgress(JSON.stringify(p)),
      onSave: (state) => onSave(JSON.stringify(state)),
    });
    return JSON.stringify({
      insights: JSON.stringify(result.insights),
      slices: result.slices,
      log: result.log,
    });
  },
};
