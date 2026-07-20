import XCTest
@testable import GolfBetCore

final class WolfEngineTests: XCTestCase {
    func testTeamWinLoneWolfWinAndPush() {
        let ids = ["p1", "p2", "p3", "p4"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [4, 5, 6],
            "p2": [5, 3, 4],
            "p3": [6, 5, 4],
            "p4": [6, 6, 6],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = WolfConfig(
            playerOrder: ids,
            betPerHole: 2,
            loneWolfMultiplier: 2,
            useNetScore: false,
            decisions: [
                WolfHoleDecision(hole: 1, partnerID: "p2"), // wolf p1 + p2 vs p3 + p4
                WolfHoleDecision(hole: 2, partnerID: nil),  // wolf p2 goes lone
                WolfHoleDecision(hole: 3, partnerID: "p1"), // wolf p3 + p1 vs p2 + p4 -> push
            ]
        )

        let result = WolfEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults.count, 3)
        XCTAssertEqual(payout(result.payouts, "p1"), 0, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), 16, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), -8, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p4"), -8, accuracy: 0.001)

        if case .push = result.holeResults[2].outcome {} else {
            XCTFail("Expected hole 3 to push")
        }
    }
}
