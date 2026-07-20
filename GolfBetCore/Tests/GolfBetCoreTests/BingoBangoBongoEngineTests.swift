import XCTest
@testable import GolfBetCore

final class BingoBangoBongoEngineTests: XCTestCase {
    func testPointsAndPairwisePayouts() {
        let config = BingoBangoBongoConfig(
            playerIDs: ["p1", "p2", "p3"],
            pointValue: 2,
            awards: [
                BingoBangoBongoHoleAwards(hole: 1, bingoPlayerID: "p1", bangoPlayerID: "p2", bongoPlayerID: "p1"),
                BingoBangoBongoHoleAwards(hole: 2, bingoPlayerID: nil, bangoPlayerID: "p3", bongoPlayerID: "p3"),
            ]
        )

        let result = BingoBangoBongoEngine.compute(config: config)

        XCTAssertEqual(result.pointsByPlayer["p1"], 2)
        XCTAssertEqual(result.pointsByPlayer["p2"], 1)
        XCTAssertEqual(result.pointsByPlayer["p3"], 2)

        XCTAssertEqual(payout(result.payouts, "p1"), 2, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -4, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), 2, accuracy: 0.001)
    }
}
