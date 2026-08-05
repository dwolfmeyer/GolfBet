import XCTest
@testable import GolfBetCore

final class BankerEngineTests: XCTestCase {
    func testCustomPricesAndMinimumBetFloor() {
        let ids = ["p1", "p2", "p3"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [4, 5, 4],
            "p2": [5, 3, 4],
            "p3": [3, 5, 4],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        // p2's price (1) is below the round minimum (2), so it should be
        // floored to 2. p3 has no entry at all, so it also falls back to
        // the minimum (2).
        let config = BankerConfig(
            playerOrder: ids,
            minimumBet: 2,
            playerBets: ["p1": 5, "p2": 1],
            useNetScore: false
        )
        let result = BankerEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].banker, "p1")
        XCTAssertEqual(result.holeResults[1].banker, "p2")
        XCTAssertEqual(result.holeResults[2].banker, "p3")

        XCTAssertEqual(payout(result.payouts, "p1"), -5, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), 5, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), 0, accuracy: 0.001)
    }

    func testPressesStackAndBankerMaxCapsThem() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [4, 5, 3],
            "p2": [5, 4, 5],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = BankerConfig(
            playerOrder: ids,
            minimumBet: 1,
            playerBets: ["p1": 2, "p2": 2],
            bankerMaxBet: 6,
            useNetScore: false,
            presses: [
                BankerPress(hole: 2, opponentID: "p1", golferPressed: true),
                BankerPress(hole: 3, opponentID: "p2", golferPressed: true, bankerPressed: true),
            ]
        )
        let result = BankerEngine.compute(context: context, config: config)

        // Hole 1: no press, banker p1 wins at the base $2 price.
        XCTAssertEqual(result.holeResults[0].outcomes[0].amount, 2, accuracy: 0.001)
        // Hole 2: golfer press doubles p1's $2 price to $4.
        XCTAssertEqual(result.holeResults[1].outcomes[0].amount, 4, accuracy: 0.001)
        // Hole 3: both sides pressed (2 * 2 * 2 = $8) but the banker's $6 cap applies.
        XCTAssertEqual(result.holeResults[2].outcomes[0].amount, 6, accuracy: 0.001)

        XCTAssertEqual(payout(result.payouts, "p1"), 4, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -4, accuracy: 0.001)
    }

    func testAutoDoubleOnBirdie() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 2) // par 4 each
        let strokes = makeStrokes([
            "p1": [4, 3], // hole 2: birdie
            "p2": [5, 4],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = BankerConfig(
            playerOrder: ids,
            minimumBet: 1,
            playerBets: ["p1": 2, "p2": 2],
            useNetScore: false,
            autoDoubleOnBirdie: true
        )
        let result = BankerEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].outcomes[0].amount, 2, accuracy: 0.001) // no birdie
        XCTAssertEqual(result.holeResults[1].outcomes[0].amount, 4, accuracy: 0.001) // p1's birdie doubles it

        // Hole 1: p1 banks and wins at $2. Hole 2: p2 banks but p1 (the
        // opponent) birdies to both double the bet to $4 and win it.
        XCTAssertEqual(payout(result.payouts, "p1"), 6, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -6, accuracy: 0.001)
    }
}
