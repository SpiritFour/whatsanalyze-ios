import Foundation

/// Scores over a set of outcomes. Rates are 0…1; nil when nothing counted.
struct Aggregate: Codable, Sendable {
    var calls: Int
    /// Excerpt descriptions: slots kept of four.
    var slotPassRate: Double?
    /// Question notes kept.
    var notePassRate: Double?
    /// Calls that came back without an answer (guardrail, refusal, …).
    var noAnswer: Int
    var grounded: Double?
    var languageMatch: Double?
    var toneAgreement: Double?
    var medianSeconds: Double?
    var p90Seconds: Double?
    var meanOutputTokens: Double?

    init(_ outcomes: [Outcome]) {
        func rate(_ values: [Bool]) -> Double? {
            values.isEmpty ? nil : Double(values.filter { $0 }.count) / Double(values.count)
        }
        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        let slices = outcomes.filter { $0.task == .slice }
        let notes = outcomes.filter { $0.task == .answer }
        let answered = outcomes.filter { !$0.raw.isEmpty }
        let times = answered.map(\.seconds).sorted()
        calls = outcomes.count
        slotPassRate = mean(slices.map { Double($0.slotsPassed) / 4 })
        notePassRate = mean(notes.map { Double($0.slotsPassed) })
        noAnswer = outcomes.count - answered.count
        grounded = rate(answered.map(\.groundingIssues.isEmpty))
        languageMatch = rate(outcomes.compactMap(\.inLanguage))
        toneAgreement = rate(outcomes.compactMap(\.toneAgrees))
        medianSeconds = times.isEmpty ? nil : times[times.count / 2]
        p90Seconds = times.isEmpty ? nil : times[min(times.count - 1, Int(Double(times.count) * 0.9))]
        meanOutputTokens = mean(answered.map { Double($0.outputTokens) })
    }
}

/// One model's results, or why it wasn't measured.
struct ModelReport: Codable, Sendable {
    var id: EvalModelID
    var name: String
    var unmeasured: String?
    /// The first call: loading the model (MLX: weights and Metal shaders).
    var firstCallSeconds: Double?
    var overall: Aggregate?
    var byLanguage: [String: Aggregate] = [:]
    /// How often each check dropped a slot ("about:language", …).
    var issues: [String: Int] = [:]
    /// Why calls came back without an answer.
    var errors: [String: Int] = [:]
    /// Grounding failures by kind, on raw answers.
    var groundingIssues: [String: Int] = [:]
    var pipeline: String
    var machine: String
    var date: Date

    init(_ id: EvalModelID, unmeasured: String, pipeline: String) {
        self.id = id
        self.name = id.description
        self.unmeasured = unmeasured
        self.pipeline = pipeline
        self.machine = Self.machine
        self.date = Date()
    }

    init(_ id: EvalModelID, outcomes: [Outcome], firstCallSeconds: Double, pipeline: String) {
        self.id = id
        self.name = id.description
        self.firstCallSeconds = firstCallSeconds
        self.overall = Aggregate(outcomes)
        self.byLanguage = Dictionary(grouping: outcomes, by: \.lang).mapValues(Aggregate.init)
        for outcome in outcomes {
            for issue in outcome.issues { issues[issue, default: 0] += 1 }
            if let error = outcome.error { errors[error, default: 0] += 1 }
            for issue in outcome.groundingIssues { groundingIssues[issue, default: 0] += 1 }
        }
        self.pipeline = pipeline
        self.machine = Self.machine
        self.date = Date()
    }

    static var machine: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var chip = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &chip, &size, nil, 0)
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        return "\(String(cString: chip)), \(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB, \(os)"
    }
}

/// Where results go: READING_EVAL_OUT, else a temporary folder. Results on
/// the synthetic excerpts may be shared; on real chats only the aggregate
/// numbers are written, never a message or a model answer.
enum Report {
    static var directory: URL {
        let path = ProcessInfo.processInfo.environment["READING_EVAL_OUT"]
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("reading-eval").path
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func write(_ report: ModelReport, prefix: String = "", outcomes: [Outcome]? = nil, to directory: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(report).write(to: directory.appendingPathComponent("\(prefix)\(report.id.rawValue).json"))
        if let outcomes {
            try encoder.encode(outcomes).write(to: directory.appendingPathComponent("\(prefix)\(report.id.rawValue)-outcomes.json"))
        }
        try comparison(in: directory, prefix: prefix).write(
            to: directory.appendingPathComponent("\(prefix)comparison.md"), atomically: true, encoding: .utf8)
    }

    /// The table, from every model report in the folder.
    static func comparison(in directory: URL, prefix: String = "") throws -> String {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let reports = EvalModelID.allCases.compactMap { id -> ModelReport? in
            let url = directory.appendingPathComponent("\(prefix)\(id.rawValue).json")
            return (try? Data(contentsOf: url)).flatMap { try? decoder.decode(ModelReport.self, from: $0) }
        }
        let pct = { (x: Double?) in x.map { String(format: "%.0f%%", $0 * 100) } ?? "–" }
        let sec = { (x: Double?) in x.map { String(format: "%.1f s", $0) } ?? "–" }
        var lines = [
            "| Model | Calls | Slots kept | Notes kept | No answer | Grounded | Language | Tone agrees | Median | p90 | First call |",
            "| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |",
        ]
        for report in reports {
            guard let o = report.overall else {
                lines.append("| \(report.name) | not measured: \(report.unmeasured ?? "") | | | | | | | | | |")
                continue
            }
            lines.append("| \(report.name) | \(o.calls) | \(pct(o.slotPassRate)) | \(pct(o.notePassRate)) | \(o.noAnswer) | \(pct(o.grounded)) | \(pct(o.languageMatch)) | \(pct(o.toneAgreement)) | \(sec(o.medianSeconds)) | \(sec(o.p90Seconds)) | \(sec(report.firstCallSeconds)) |")
            for (lang, a) in report.byLanguage.sorted(by: { $0.key < $1.key }) {
                lines.append("| ↳ \(lang) | \(a.calls) | \(pct(a.slotPassRate)) | \(pct(a.notePassRate)) | \(a.noAnswer) | \(pct(a.grounded)) | \(pct(a.languageMatch)) | \(pct(a.toneAgreement)) | \(sec(a.medianSeconds)) | \(sec(a.p90Seconds)) | |")
            }
        }
        lines.append("")
        for report in reports where report.overall != nil {
            let top = report.issues.sorted { $0.value > $1.value }.prefix(8).map { "\($0.key) ×\($0.value)" }
            lines.append("- \(report.name): dropped \(top.joined(separator: ", "))"
                + (report.errors.isEmpty ? "" : "; no answer: \(report.errors.map { "\($0.key) ×\($0.value)" }.joined(separator: ", "))"))
        }
        if let first = reports.first {
            lines.append("")
            lines.append("Pipeline: \(first.pipeline). Machine: \(first.machine).")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
