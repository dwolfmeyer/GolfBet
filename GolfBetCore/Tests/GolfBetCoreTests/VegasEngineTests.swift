import XCTest
@testable import GolfBetCore

final class VegasEngineTests: XCTestCase {
    func testTeamNumbersWithoutFlip() {
        let ids = ["p1", "p2", "p3", "p4"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 2, par: 4)
        let strokes = makeStrokes([
            "p1": [4, 6],
            "p2": [5, 6],
            "p3": [5, 4],
            "p4": [7, 5],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)
        let config = VegasConfig(teamA: ["p1", "p2"], teamB: ["p3", "p4"], pointValue: 1, useNetScore: false, useFlipRule: false)

        let result = VegasEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].teamANumber, 45)
        XCTAssertEqual(result.holeResults[0].teamBNumber, 57)
        XCTAssertEqual(result.holeResults[0].winner, .teamA)

        XCTAssertEqual(result.holeResults[1].teamANumber, 66)
        XCTAssertEqual(result.holeResults[1].teamBNumber, 45)
        XCTAssertEqual(result.holeResults[1].winner, .teamB)

        XCTAssertEqual(payout(result.payouts, "p1"), -4.5, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -4.5, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), 4.5, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p4"), 4.5, accuracy: 0.001)
    }

    func testFlipRulePenalizesBlowUpHole() {
        let ids = ["p1", "p2", "p3", "p4"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 1, par: 4)
        let strokes = makeStrokes([
            "p1": [4],
            "p2": [8],
            "p3": [5],
            "p4": [6],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)
        let config = VegasConfig(teamA: ["p1", "p2"], teamB: ["p3", "p4"], pointValue: 1, useNetScore: false, useFlipRule: true, flipBogeysThreshold: 3)

        let result = VegasEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].teamAFlipped, true)
        XCTAssertEqual(result.holeResults[0].teamANumber, 84)
        XCTAssertEqual(result.holeResults[0].teamBFlipped, false)
        XCTAssertEqual(result.holeResults[0].teamBNumber, 56)
        XCTAssertEqual(result.holeResults[0].winner, .teamB)

        XCTAssertEqual(payout(result.payouts, "p1"), -14, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), 14, accuracy: 0.001)
    }
}
