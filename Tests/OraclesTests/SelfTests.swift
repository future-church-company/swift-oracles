import Testing

@testable import Oracles

// The tool judged on itself: a counter whose code under test wraps at 3. Its campaign must fail under the law that
// names the bug, with a history shrunk to exactly three increments and a replay line; a calibration that can't fail,
// a misnamed state and missing reach must each be reported.

private enum CounterOracle: Oracle {
    enum Step: Sendable, CustomStringConvertible {
        case increment, noise(Int)
        var description: String { if case .noise(let n) = self { "noise(\(n))" } else { "increment" } }
    }

    static let laws = [Law("counts", statement: "the count is the number of increments", authority: "this test", limits: "none")]
    static let reach = ["increment": 1]
    static let measured: Set<String> = ["noise"]

    static func history(_ random: inout OracleRandom) -> [Step] {
        (0..<random.nextInt(in: 0...12)).map { _ in random.nextBool() ? .increment : .noise(random.nextInt(in: 0...9)) }
    }

    static func start() -> (model: Int, real: Int) { (0, 0) }
    static func expect(_ model: inout Int, _ step: Step) -> Int {
        if case .increment = step { model += 1 }
        return model
    }
    static func drive(_ real: inout Int, _ step: Step) -> Int {
        if case .increment = step { real = (real + 1) % 3 }  // the planted bug
        return real
    }
    static func reached(_ step: Step, _ expected: Int) -> [String] {
        if case .increment = step { ["increment"] } else { ["noise"] }
    }
}

/// A correct counter that declares a state its campaign can't reach, and misspells one it does.
private enum ShyOracle: Oracle {
    static let laws = [Law("counts", statement: "the count is the number of steps", authority: "this test", limits: "none")]
    static let reach = ["a million": 1]
    static func history(_ random: inout OracleRandom) -> [Int] { [1, 2] }
    static func start() -> (model: Int, real: Int) { (0, 0) }
    static func expect(_ model: inout Int, _ step: Int) -> Int { model += 1; return model }
    static func drive(_ real: inout Int, _ step: Int) -> Int { real += 1; return real }
    static func reached(_ step: Int, _ expected: Int) -> [String] { ["incremnt"] }
}

@Suite("Self-test")
struct SelfTests {
    @Test func aBrokenCounterShrinksToThreeIncrementsWithAReplay() async throws {
        let report = await CounterOracle.runCampaign(runs: 200)
        let problem = try #require(report.problems.first)
        #expect(report.problems.count == 1)
        #expect(problem.message.contains("broke \"counts\""))
        #expect(problem.message.contains("to 3 steps"))
        #expect(problem.message.contains(#"history: ["increment", "increment", "increment"]"#))
        let replay = try #require(problem.replay)
        #expect(replay.hasPrefix("ORACLE_REPLAY='CounterOracle@"))
    }

    @Test func theReplayRunsExactlyTheShrunkHistory() async throws {
        let replay = try #require(await CounterOracle.runCampaign(runs: 200).problems.first?.replay)
        let text = String(replay.dropFirst("ORACLE_REPLAY='".count).dropLast())
        let parsed = try #require(Replay(text))
        #expect(parsed.oracle == "CounterOracle" && parsed.indices.count == 3)
        #expect(Replay(parsed.description)?.description == text)
    }

    @Test func aCalibrationThatCannotFailIsReported() async {
        let report = await CounterOracle.runCalibration("noise is harmless", law: "counts", history: [.noise(1)]) { _, _ in }
        #expect(report.problems.map(\.message) == [#"calibration "noise is harmless": the planted wrong answer passed, so "counts" can't fail"#])
    }

    @Test func aCalibrationRejectedUnderAnotherLawIsReported() async {
        let report = await CounterOracle.runCalibration("wrong law", law: "elsewhere", history: [.noise(1)]) { _, count in count += 1 }
        #expect(report.problems.first?.message.contains(#"rejected under "counts", not "elsewhere""#) == true)
    }

    @Test func missingReachAndUndeclaredStatesAreReported() async {
        let messages = await ShyOracle.runCampaign(runs: 10).problems.map(\.message)
        #expect(messages.contains { $0.contains(#"reach "a million" in 0 histories, needs 1"#) })
        #expect(messages.contains { $0.contains(#"undeclared states ["incremnt"]"#) })
    }

    @Test func aRegressionThatFailsIsShrunk() async {
        let report = await CounterOracle.runRegression("three", [.noise(0), .increment, .increment, .noise(2), .increment])
        #expect(report.problems.first?.message.contains(#"shrunk: ["increment", "increment", "increment"]"#) == true)
    }

    @Test func theGeneratorIsTheSameEverywhere() {
        var random = OracleRandom(seed: 1)
        #expect([random.next(), random.next()] == [0x910a_2dec_8902_5cc1, 0xbeeb_8da1_658e_ec67])
    }
}
