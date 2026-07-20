import XCTest
@testable import GolfBetCore

final class BankerEngineTests: XCTestCase {
    func testRotatingBankerWithDoubleAndPush() {
        let ids = ["p1", "p2", "p3"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [4, 5, 4],
            "p2": [5, 3, 4],
            "p3": [3, 5, 4],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = BankerConfig(playerOrder: ids, baseBet: 1, useNetScore: false, doubledHoles: [2])
        let result = BankerEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].banker, "p1")
        XCTAssertEqual(result.holeResults[1].banker, "p2")
        XCTAssertEqual(result.holeResults[1].multiplier, 2)
        XCTAssertEqual(result.holeResults[2].banker, "p3")

        XCTAssertEqual(payout(result.payouts, "p1"), -2, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), 3, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), -1, accuracy: 0.001)
    }
}
