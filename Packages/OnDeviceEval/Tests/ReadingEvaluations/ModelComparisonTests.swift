import Evaluations
import Foundation
import OnDeviceReading
import OnDeviceRuntime
import Testing

/// The comparison: every selected model on the same 60 synthetic excerpts
/// (and their 10 questions), one call at a time. Writes `<model>.json`,
/// `<model>-outcomes.json`, Apple's Evaluation result and `comparison.md`
/// to READING_EVAL_OUT. See ../../README.md for how to run it.
@Suite(.serialized)
struct ModelComparisonTests {
    @Test("Synthetic excerpts, de and en", arguments: EvalModelID.selected)
    func excerpts(_ id: EvalModelID) async throws {
        let out = Report.directory
        let model: ReadingModel
        switch await id.make() {
        case .failure(let why):
            try Report.write(ModelReport(id, unmeasured: why.description, pipeline: ReadingRuntime.source), to: out)
            print("[\(id.rawValue)] not measured: \(why)")
            return
        case .success(let made):
            model = made
        }

        let runtime = try ReadingRuntime()
        let samples = try ExcerptSample.all()
        #expect(samples.filter { $0.task == .slice }.count == 60)

        // The first call loads the model (for MLX: weights and Metal
        // shaders). Timed on its own, not counted with the rest.
        let warmup = try await runtime.describeSliceTask(samples[0].excerpt.slice, lang: samples[0].excerpt.lang)
        let first = try await Gate.shared.run { try await model.complete(warmup) }

        let recorder = Recorder()
        let evaluation = ReadingEvaluation(
            modelID: id, model: model, runtime: runtime,
            samples: samples.map(EvalSample.init), recorder: recorder)
        let result = try await evaluation.run(info: ["model": id.rawValue, "pipeline": ReadingRuntime.source])
        try? result.saveJSON(to: out.appendingPathComponent("evaluations-\(id.rawValue)"))

        let outcomes = await recorder.outcomes
        #expect(outcomes.count == samples.count)
        let report = ModelReport(id, outcomes: outcomes, firstCallSeconds: first.seconds, pipeline: ReadingRuntime.source)
        try Report.write(report, outcomes: outcomes, to: out)
        print("[\(id.rawValue)] \(String(describing: result.groupedSummary))")
        print(try Report.comparison(in: out))
    }
}
