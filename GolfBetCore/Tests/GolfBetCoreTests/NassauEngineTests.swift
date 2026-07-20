import XCTest
@testable import GolfBetCore

final class NassauEngineTests: XCTestCase {
    func testFrontBackTotalAndPress() {
        let players = makePlayers(["p1", "p2"])
        let course = makeCourse(holeCount: 18)
        let p1Scores = Array(repeating: 4, count: 9) + Array(repeating: 5, count: 9)
        let p2Scores = Array(repeating: 5, count: 9) + Array(repeating: 4, count: 9)
        let strokes = makeStrokes(["p1": p1Scores, "p2": p2Scores])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = NassauConfig(
            teamA: ["p1"],
            teamB: ["p2"],
            frontBet: 10,
            backBet: 5,
            totalBet: 5,
            format: .matchPlay,
            useNetScore: false,
            presses: [NassauPress(startHole: 5, amount: 3)]
        )

        let result = NassauEngine.compute(context: context, config: config)

        let front = result.segments.first { $0.id == "front" }
        let back = result.segments.first { $0.id == "back" }
        let total = result.segments.first { $0.id == "total" }
        let press = result.segments.first { $0.id.hasPrefix("press-") }

        XCTAssertEqual(front?.winner, .teamA)
        XCTAssertEqual(back?.winner, .teamB)
        XCTAssertEqual(total?.winner, .push)
        XCTAssertEqual(press?.winner, .teamA)
        XCTAssertEqual(press?.holes, Array(5...9))

        XCTAssertEqual(payout(result.payouts, "p1"), 8, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -8, accuracy: 0.001)
    }

    func testIncompleteSegmentHasNoWinner() {
        let players = makePlayers(["p1", "p2"])
        let course = makeCourse(holeCount: 18)
        // Only 5 of the front 9 holes entered.
        let strokes = makeStrokes([
            "p1": [4, 4, 4, 4, 4],
            "p2": [5, 5, 5, 5, 5],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)
        let config = NassauConfig(teamA: ["p1"], teamB: ["p2"])

        let result = NassauEngine.compute(context: context, config: config)
        let front = result.segments.first { $0.id == "front" }

        XCTAssertEqual(front?.isComplete, false)
        XCTAssertNil(front?.winner)
        XCTAssertEqual(payout(result.payouts, "p1"), 0, accuracy: 0.001)
    }
}
