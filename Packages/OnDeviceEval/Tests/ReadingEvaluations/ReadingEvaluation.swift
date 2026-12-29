import Evaluations
import Foundation
import FoundationModels
import OnDeviceReading
import OnDeviceRuntime

/// The suite as an Xcode Evaluation: each sample is one model call of the
/// web's pipeline (the prompt `tasks.js` writes for that excerpt), scored on
/// the model's raw answer with the pipeline's own checks (`validate.js`).
///
/// - slotPassRate: slots `checkSlice` / `checkNote` keep (the rest fall back
///   to templates);
/// - grounded: the raw prose names no one, quotes nothing and states no
///   number the excerpt doesn't have;
/// - languageMatch: the raw prose is in the excerpt's language;
/// - toneAgreement: the tone is the one the fixture gives (a person's call);
/// - seconds: wall time of the call.
struct ReadingEvaluation: Evaluation {
    typealias Sample = EvalSample
    typealias Subject = ModelSubject<Outcome>
    typealias SampleLoader = ArrayLoader<EvalSample>

    let modelID: EvalModelID
    let model: ReadingModel
    let runtime: ReadingRuntime
    let samples: [EvalSample]
    let recorder: Recorder

    var name: String { "on-device-reading-\(modelID.rawValue)" }

    var dataset: ArrayLoader<EvalSample> { ArrayLoader(samples: samples) }

    func subject(from sample: EvalSample) async throws -> ModelSubject<Outcome> {
        let outcome = try await Runner.run(sample.sample, model: model, runtime: runtime)
        await recorder.add(outcome)
        return ModelSubject(value: outcome)
    }

    var evaluators: [any EvaluatorProtocol<EvalSample, ModelSubject<Outcome>>] {
        Evaluator { _, subject in
            let o = subject.value
            return Metrics.slotPassRate.scoring(Double(o.slotsPassed) / Double(o.slotsTotal), rationale: o.issues.joined(separator: ", "))
        }
        Evaluator { _, subject in
            let o = subject.value
            if o.raw.isEmpty { return Metrics.grounded.ignore(rationale: o.error) }
            return o.groundingIssues.isEmpty
                ? Metrics.grounded.passing()
                : Metrics.grounded.failing(rationale: o.groundingIssues.joined(separator: ", "))
        }
        Evaluator { _, subject in
            guard let ok = subject.value.inLanguage else { return Metrics.languageMatch.ignore() }
            return ok ? Metrics.languageMatch.passing() : Metrics.languageMatch.failing()
        }
        Evaluator { _, subject in
            guard let agrees = subject.value.toneAgrees else { return Metrics.toneAgreement.ignore() }
            return agrees ? Metrics.toneAgreement.passing() : Metrics.toneAgreement.failing(rationale: subject.value.tone)
        }
        Evaluator { _, subject in
            Metrics.seconds.scoring(subject.value.seconds)
        }
    }

    func aggregateMetrics(using aggregator: inout MetricsAggregator) {
        aggregator.computeMean(of: Metrics.slotPassRate)
        aggregator.computeMean(of: Metrics.grounded)
        aggregator.computeMean(of: Metrics.languageMatch)
        aggregator.computeMean(of: Metrics.toneAgreement)
        aggregator.computeMedian(of: Metrics.seconds)
        aggregator.computeMaximum(of: Metrics.seconds)
    }
}

enum Metrics {
    static let slotPassRate = Metric("slotPassRate")
    static let grounded = Metric("grounded")
    static let languageMatch = Metric("languageMatch")
    static let toneAgreement = Metric("toneAgreement")
    static let seconds = Metric("seconds")
}

/// A sample as the Evaluations framework wants one: an input it can print
/// and an expected value (none: the checks are the expectation).
struct EvalSample: SampleProtocol {
    var input: String
    var expected: Outcome?
    var sample: ExcerptSample

    init(_ sample: ExcerptSample) {
        self.input = "\(sample.excerpt.id) \(sample.task.rawValue)"
        self.expected = nil
        self.sample = sample
    }
}

/// Collects every outcome as it lands, for the report.
actor Recorder {
    private(set) var outcomes: [Outcome] = []
    func add(_ outcome: Outcome) { outcomes.append(outcome) }
}

/// One sample: the pipeline's prompt, the model's answer, the pipeline's
/// checks on it.
enum Runner {
    static func run(_ sample: ExcerptSample, model: ReadingModel, runtime: ReadingRuntime) async throws -> Outcome {
        let excerpt = sample.excerpt
        let slice = excerpt.slice
        let lang = excerpt.lang

        let task: ModelTask
        let source: String
        switch sample.task {
        case .slice:
            task = try await runtime.describeSliceTask(slice, lang: lang)
            source = slice.source
        case .answer:
            let question = excerpt.question!
            task = try await runtime.answerQuestionTask(
                question: question.text, me: question.me, lang: lang,
                facts: question.facts, topics: [], slice: slice)
            // What pipeline.js lets a note draw on: the question, the facts,
            // the topics (none here) and the excerpt.
            source = [question.text, question.facts.joined(separator: "\n"), "", try await runtime.sliceText(slice)]
                .joined(separator: "\n")
        }

        var raw = ""
        var noAnswer: String?
        var seconds = 0.0
        var outputTokens = 0
        do {
            let answer = try await Gate.shared.run { try await model.complete(task) }
            raw = answer.text
            seconds = answer.seconds
            outputTokens = answer.outputTokens
        } catch let failure as RecoverableModelError {
            noAnswer = failure.reason
        } catch {
            // One the app's reading wouldn't survive (unsupported language,
            // a quota): counted as no answer, with what it was.
            noAnswer = "failed: \(String(describing: error).prefix(160))"
        }

        let fields = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any] ?? [:]
        switch sample.task {
        case .slice:
            let check = try await runtime.checkSlice(raw: raw, slice: slice, lang: lang)
            let about = fields["about"] as? String
            let prose = [fields["topic"] as? String, about].compactMap { $0 }.joined(separator: ". ")
            let grounding = prose.isEmpty ? [] : try await runtime.groundingIssues(prose, lang: lang, source: source, aliases: slice.people)
            let inLanguage: Bool? = if let about { try await runtime.isInLanguage(about, lang: lang) } else { nil }
            let tone = fields["tone"] as? String
            return Outcome(
                sample: excerpt.id, lang: lang, task: .slice, raw: raw, error: noAnswer,
                seconds: seconds, outputTokens: outputTokens,
                slotsPassed: check.passed, slotsTotal: 4, issues: check.issues,
                groundingIssues: grounding, inLanguage: inLanguage,
                tone: tone, toneAgrees: tone.map { $0 == excerpt.tone }
            )
        case .answer:
            let aliases = slice.people
            let check = try await runtime.checkNote(raw: raw, lang: lang, source: source, aliases: aliases)
            let note = fields["note"] as? String
            let grounding = if let note { try await runtime.groundingIssues(note, lang: lang, source: source, aliases: aliases) } else { [String]() }
            let inLanguage: Bool? = if let note { try await runtime.isInLanguage(note, lang: lang) } else { nil }
            return Outcome(
                sample: excerpt.id, lang: lang, task: .answer, raw: raw, error: noAnswer,
                seconds: seconds, outputTokens: outputTokens,
                slotsPassed: check.note == nil ? 0 : 1, slotsTotal: 1, issues: check.issues,
                groundingIssues: grounding, inLanguage: inLanguage,
                tone: nil, toneAgrees: nil
            )
        }
    }
}
