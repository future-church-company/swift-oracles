#if canImport(Testing)
import Testing

// Swift Testing: each call runs, then records every problem as an issue at the caller's line. A broken law's issue
// ends with a one-line replay command.

public extension Oracle {
    /// `runCampaign`, recorded.
    @discardableResult
    static func campaign(runs: Int = 1_000, seed: UInt64 = 1, sourceLocation: SourceLocation = #_sourceLocation) async -> OracleReport {
        await runCampaign(runs: runs, seed: seed).recorded(sourceLocation)
    }

    /// `runRegression`, recorded.
    @discardableResult
    static func regression(_ label: String, _ steps: [Step], sourceLocation: SourceLocation = #_sourceLocation) async -> OracleReport {
        await runRegression(label, steps).recorded(sourceLocation)
    }

    /// `runCalibration`, recorded.
    @discardableResult
    static func calibrate(
        _ label: String, law: String, history: [Step]? = nil, runs: Int = 1_000,
        corrupt: ((Step, inout Observation) -> Void)? = nil, mutant: Driver? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async -> OracleReport {
        await runCalibration(label, law: law, history: history, runs: runs, corrupt: corrupt, mutant: mutant).recorded(sourceLocation)
    }
}

extension OracleReport {
    func recorded(_ location: SourceLocation) -> OracleReport {
        let filter = Test.current.map { " --filter '\($0.name)'" } ?? ""
        for problem in problems {
            let command = problem.replay.map { "\n  run: \($0) swift test\(filter)" } ?? ""
            Issue.record(Comment(rawValue: problem.message + command), sourceLocation: location)
        }
        return self
    }
}
#endif
