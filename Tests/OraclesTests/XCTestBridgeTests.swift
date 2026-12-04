#if canImport(XCTest)
import Oracles
import OraclesXCTest
import XCTest

/// The same worked example from XCTest.
final class XCTestBridgeTests: XCTestCase {
    func testTheRingBufferCampaignPasses() async {
        XCTAssertOracle(await RingBufferOracle.runCampaign(runs: 500))
    }
}
#endif
