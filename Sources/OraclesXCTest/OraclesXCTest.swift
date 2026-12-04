#if canImport(XCTest)
import Oracles
import XCTest

/// Fails the current XCTest test once for each problem in `report`:
/// `XCTAssertOracle(await QueueOracle.runCampaign())`.
public func XCTAssertOracle(_ report: OracleReport, file: StaticString = #filePath, line: UInt = #line) {
    for problem in report.problems {
        XCTFail(problem.message + (problem.replay.map { "\n  run: \($0) swift test" } ?? ""), file: file, line: line)
    }
}
#endif
