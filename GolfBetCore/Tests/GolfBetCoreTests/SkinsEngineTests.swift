import XCTest
@testable import GolfBetCore

final class SkinsEngineTests: XCTestCase {
    func testOutrightWinnerEachHole() {
        let players = makePlayers(["p1", "p2", "p3"])
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [4, 5, 3],
            "p2": [5, 4, 3],
            "p3": [6, 6, 2],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)
        let config = SkinsConfig(playerIDs: ["p1", "p2", "p3"], betPerSkin: 1, useNetScore: false, carryOverOnTie: true)

        let result = SkinsEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeOutcomes[1], .won(playerID: "p1", skinsValue: 1))
        XCTAssertEqual(result.holeOutcomes[2], .won(playerID: "p2", skinsValue: 1))
        XCTAssertEqual(result.holeOutcomes[3], .won(playerID: "p3", skinsValue: 1))
        XCTAssertEqual(payout(result.payouts, "p1"), 0, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), 0, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), 0, accuracy: 0.001)
    }

    func testCarryoverAccumulatesUntilOutrightWinner() {
        let players = makePlayers(["p1", "p2", "p3"])
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [4, 3, 6],
            "p2": [4, 5, 6],
            "p3": [5, 3, 2],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)
        let config = SkinsConfig(playerIDs: ["p1", "p2", "p3"], betPerSkin: 1, useNetScore: false, carryOverOnTie: true)

        let result = SkinsEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeOutcomes[1], .tied)
        XCTAssertEqual(result.holeOutcomes[2], .tied)
        XCTAssertEqual(result.holeOutcomes[3], .won(playerID: "p3", skinsValue: 3))
        XCTAssertEqual(result.skinsWonCount["p3"], 3)
        XCTAssertEqual(payout(result.payouts, "p1"), -3, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -3, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), 6, accuracy: 0.001)
    }

    func testNoCarryoverVoidsTiedSkin() {
        let players = makePlayers(["p1", "p2"])
        let course = makeCourse(holeCount: 2)
        let strokes = makeStrokes([
            "p1": [4, 3],
            "p2": [4, 5],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)
        let config = SkinsConfig(playerIDs: ["p1", "p2"], betPerSkin: 1, useNetScore: false, carryOverOnTie: false)

        let result = SkinsEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeOutcomes[1], .tied)
        XCTAssertEqual(result.holeOutcomes[2], .won(playerID: "p1", skinsValue: 1))
        XCTAssertEqual(payout(result.payouts, "p1"), 1, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -1, accuracy: 0.001)
    }
}
