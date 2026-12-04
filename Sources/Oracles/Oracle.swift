#if canImport(Foundation)
import Foundation
#endif

/// One oracle: a law, an independent model, generated histories, reach and calibrations. Conform an enum, then call
/// `campaign()` and `calibrate(…)` from tests (Swift Testing), or check the reports they return (`OraclesXCTest`).
public protocol Oracle {
    associatedtype Step: Sendable
    associatedtype Model
    associatedtype Real
    associatedtype Observation: Equatable
    /// `laws[0]` is the model's law: the default `check` compares every step's observation with the model's under it.
    static var laws: [Law] { get }
    /// Required states, each with the fewest histories per campaign that must enter it.
    static var reach: [String: Int] { get }
    /// States only counted. A state entered that is in neither list is a problem, so a misspelling can't pass unseen.
    static var measured: Set<String> { get }
    /// The history grammar: what can happen, and in what order. A step that targets something names it by position
    /// ("finish the 2nd running job"), so a shrunk history still makes sense.
    static func history(_ random: inout OracleRandom) -> [Step]
    /// A fresh model and a fresh system under test.
    static func start() -> (model: Model, real: Real)
    /// The expected observation after `step`, from the model alone. It never calls the code under test.
    static func expect(_ model: inout Model, _ step: Step) -> Observation
    /// Runs `step` through the code under test and observes it, as plain data. It decides nothing. A synchronous
    /// implementation satisfies it too.
    static func drive(_ real: inout Real, _ step: Step) async -> Observation
    /// Judges one step. Only `check` can fail a law.
    static func check(_ step: Step, actual: Observation, expected: Observation) throws(OracleViolation)
    /// The declared states `step` entered, read from the model's side.
    static func reached(_ step: Step, _ expected: Observation) -> [String]
}

/// What a campaign or a calibration found: problems (empty when it passed) and how often each state was reached.
public struct OracleReport: Sendable, CustomStringConvertible {
    public var problems: [OracleProblem] = []
    public var reach: [String: Int] = [:]
    public var histories = 0
    public var passed: Bool { problems.isEmpty }
    public var description: String {
        passed ? "passed \(histories) histories, reach \(reach)" : problems.map(\.message).joined(separator: "\n")
    }
}

/// One problem: a broken law (with its shrunk history and replay), missing reach, an undeclared state, a calibration
/// that couldn't fail, or a non-deterministic trace.
public struct OracleProblem: Sendable, CustomStringConvertible {
    public let message: String
    /// `ORACLE_REPLAY=…` for a broken law: set it and rerun the test to run exactly that history.
    public let replay: String?
    public var description: String { message }
}

public extension Oracle {
    typealias Driver = (inout Real, Step) async -> Observation

    static var measured: Set<String> { [] }
    static func reached(_ step: Step, _ expected: Observation) -> [String] { [] }
    static func check(_ step: Step, actual: Observation, expected: Observation) throws(OracleViolation) {
        try differs(laws[0], "after \(step)", actual: actual, expected: expected)
    }

    /// Runs one history against the model and the code under test, step by step, and returns the trace. Each state a
    /// history enters is counted once in `reach`.
    static func trace(_ steps: [Step], mutant: Driver? = nil, reach: inout [String: Int]) async throws(OracleFailure) -> [Observation] {
        var (model, real) = start()
        var trace: [Observation] = []
        var entered: Set<String> = []
        for (index, step) in steps.enumerated() {
            let expected = expect(&model, step)
            let actual = if let mutant { await mutant(&real, step) } else { await drive(&real, step) }
            trace.append(actual)
            do { try check(step, actual: actual, expected: expected) } catch {
                throw OracleFailure(step: index, violation: error)
            }
            entered.formUnion(reached(step, expected))
        }
        for state in entered { reach[state, default: 0] += 1 }
        return trace
    }

    /// Generated histories from `seed` on, then the reach thresholds and a determinism pass. The first failure is shrunk
    /// (keeping its law) and reported with a replay. `ORACLE_SEED` moves the seed, `ORACLE_RUNS` multiplies the runs,
    /// and `ORACLE_REPLAY` runs exactly one reported history.
    static func runCampaign(runs: Int = 1_000, seed: UInt64 = 1) async -> OracleReport {
        var report = OracleReport()
        if let replay = environment("ORACLE_REPLAY").flatMap(Replay.init), replay.oracle == name {
            let all = generated(replay.seed)
            let kept = replay.indices.filter(all.indices.contains)
            report.histories = 1
            if let failure = await failure(kept.map { all[$0] }, reach: &report.reach) {
                report.problems.append(problem(seed: replay.seed, all: all, kept: kept, failure, shrunkFrom: nil))
            }
            return report
        }
        let base = environment("ORACLE_SEED").flatMap(UInt64.init) ?? seed
        let total = UInt64(runs * max(1, environment("ORACLE_RUNS").flatMap(Int.init) ?? 1))
        for seed in base..<base + total {
            let steps = generated(seed)
            report.histories += 1
            if let failure = await failure(steps, reach: &report.reach) {
                let kept = await shrink(steps, law: failure.violation.law)
                var scratch: [String: Int] = [:]
                let small = await self.failure(kept.map { steps[$0] }, reach: &scratch)
                report.problems.append(problem(seed: seed, all: steps, kept: kept, small ?? failure, shrunkFrom: steps.count))
                return report
            }
        }
        for seed in base..<base + min(total, 5) {
            var scratch: [String: Int] = [:]
            let first = await completedTrace(generated(seed), reach: &scratch)
            let second = await completedTrace(generated(seed), reach: &scratch)
            if first != second { report.problems.append(.init(message: "\(name): seed \(seed) gave two different traces", replay: nil)) }
        }
        for (state, least) in Self.reach.sorted(by: { $0.key < $1.key }) where report.reach[state, default: 0] < least {
            report.problems.append(.init(
                message: "\(name): reach \"\(state)\" in \(report.reach[state, default: 0]) histories, needs \(least)\n  \(report.reach)",
                replay: nil))
        }
        let undeclared = Set(report.reach.keys).subtracting(Self.reach.keys).subtracting(measured)
        if !undeclared.isEmpty { report.problems.append(.init(message: "\(name): undeclared states \(undeclared.sorted())", replay: nil)) }
        return report
    }

    /// A named history that must pass: a regression kept from a shrunk failure, say.
    static func runRegression(_ label: String, _ steps: [Step]) async -> OracleReport {
        var report = OracleReport(histories: 1)
        if let failure = await failure(steps, reach: &report.reach) {
            let kept = await shrink(steps, law: failure.violation.law)
            report.problems.append(.init(
                message: "\(name) regression \"\(label)\" broke \(failure)\n  shrunk: \(kept.map { "\(steps[$0])" })", replay: nil))
        }
        return report
    }

    /// A planted wrong answer that `law`, and no other, must reject: `corrupt` bends an observation, `mutant` is the
    /// code under test wired wrongly. With no `history`, the generated campaign has to find a history that kills it.
    static func runCalibration(
        _ label: String, law: String, history: [Step]? = nil, runs: Int = 1_000,
        corrupt: ((Step, inout Observation) -> Void)? = nil, mutant: Driver? = nil
    ) async -> OracleReport {
        let wrong: Driver = { real, step in
            var observation = if let mutant { await mutant(&real, step) } else { await drive(&real, step) }
            corrupt?(step, &observation)
            return observation
        }
        var report = OracleReport()
        let histories = history.map { [$0] } ?? (1...UInt64(runs)).map(generated)
        for steps in histories {
            report.histories += 1
            if let clean = await failure(steps, reach: &report.reach) {
                report.problems.append(.init(message: "calibration \"\(label)\": the clean history already fails: \(clean)", replay: nil))
                return report
            }
            var scratch: [String: Int] = [:]
            guard let caught = await failure(steps, mutant: wrong, reach: &scratch) else { continue }
            if caught.violation.law != law {
                report.problems.append(.init(
                    message: "calibration \"\(label)\": rejected under \"\(caught.violation.law)\", not \"\(law)\"", replay: nil))
            }
            return report
        }
        report.problems.append(.init(message: "calibration \"\(label)\": the planted wrong answer passed, so \"\(law)\" can't fail", replay: nil))
        return report
    }

    private static var name: String { "\(Self.self)" }

    private static func failure(_ steps: [Step], mutant: Driver? = nil, reach: inout [String: Int]) async -> OracleFailure? {
        do { _ = try await trace(steps, mutant: mutant, reach: &reach); return nil } catch { return error }
    }

    /// The trace, or nil when a law breaks. (`do`/`catch`, not `try?`: Swift 6.1 crashes in IRGen on `try?` over an
    /// async typed-throws call in a protocol extension.)
    private static func completedTrace(_ steps: [Step], reach: inout [String: Int]) async -> [Observation]? {
        do { return try await trace(steps, reach: &reach) } catch { return nil }
    }

    private static func generated(_ seed: UInt64) -> [Step] {
        var random = OracleRandom(seed: seed)
        return history(&random)
    }

    /// Delta debugging over the steps: drop chunks, then single steps, while the history still fails the same law.
    private static func shrink(_ steps: [Step], law: String) async -> [Int] {
        var kept = Array(steps.indices)
        var chunk = max(1, kept.count / 2)
        while chunk >= 1 {
            var start = 0, progressed = false
            while start < kept.count {
                var candidate = kept
                candidate.removeSubrange(start..<min(kept.count, start + chunk))
                var scratch: [String: Int] = [:]
                if await failure(candidate.map { steps[$0] }, reach: &scratch)?.violation.law == law {
                    kept = candidate
                    progressed = true
                } else {
                    start += chunk
                }
            }
            if !progressed { chunk /= 2 }
        }
        return kept
    }

    private static func problem(seed: UInt64, all: [Step], kept: [Int], _ failure: OracleFailure, shrunkFrom: Int?) -> OracleProblem {
        let law = laws.first { $0.name == failure.violation.law }.map { "\n\($0)" } ?? ""
        let size = shrunkFrom.map { "shrunk from \($0) to \(kept.count) steps" } ?? "replayed \(kept.count) steps"
        let replay = "ORACLE_REPLAY='\(Replay(oracle: name, seed: seed, indices: kept))'"
        return OracleProblem(
            message: """
                \(name) broke \(failure.violation) (step \(failure.step), seed \(seed), \(size))\(law)
                  history: \(kept.map { "\(all[$0])" })
                  replay: \(replay)
                """,
            replay: replay)
    }

    private static func environment(_ key: String) -> String? {
        #if canImport(Foundation)
        ProcessInfo.processInfo.environment[key]
        #else
        nil
        #endif
    }
}

/// `Name@seed:i,j,k`: the generated history of `seed`, keeping only the steps at those indices.
struct Replay: CustomStringConvertible {
    let oracle: String, seed: UInt64, indices: [Int]
    init(oracle: String, seed: UInt64, indices: [Int]) { (self.oracle, self.seed, self.indices) = (oracle, seed, indices) }
    init?(_ text: String) {
        let parts = text.split(separator: "@", maxSplits: 1)
        guard parts.count == 2, let colon = parts[1].firstIndex(of: ":"), let seed = UInt64(parts[1][..<colon]) else { return nil }
        let rest = parts[1][parts[1].index(after: colon)...]
        self.init(oracle: String(parts[0]), seed: seed, indices: rest.split(separator: ",").compactMap { Int($0) })
    }
    var description: String { "\(oracle)@\(seed):\(indices.map(String.init).joined(separator: ","))" }
}
