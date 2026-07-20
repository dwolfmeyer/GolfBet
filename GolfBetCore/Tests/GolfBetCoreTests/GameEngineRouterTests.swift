import XCTest
@testable import GolfBetCore

final class GameEngineRouterTests: XCTestCase {
    func testSettleRoundCombinesMultipleGames() {
        let players = makePlayers(["p1", "p2"])
        let course = makeCourse(holeCount: 2)
        let strokes = makeStrokes([
            "p1": [4, 3],
            "p2": [5, 3],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let skins = GameInstance(skinsConfig: SkinsConfig(playerIDs: ["p1", "p2"], betPerSkin: 2, useNetScore: false, carryOverOnTie: true))
        let nassau = GameInstance(nassauConfig: NassauConfig(teamA: ["p1"], teamB: ["p2"], frontBet: 3, backBet: 3, totalBet: 3, format: .matchPlay, useNetScore: false))

        let outcome = GameEngineRouter.settleRound(games: [skins, nassau], context: context)

        // Skins: hole1 p1 wins (4<5) => +2 p1, hole2 tie => carried, unresolved (voided). Net skins: p1 +2, p2 -2.
        // Nassau (2-hole "front", back doesn't exist so back segment skipped, total==front here since holeCount=2):
        // p1 wins both holes (hole1 4<5, hole2 tie) -> hole2 tie doesn't count as a win for either.
        // front: p1 1-0 (hole2 tied, matchPlay only counts strict wins) => p1 wins front bet 3.
        // total: same holes as front here (holeCount=2) => p1 wins total bet 3.
        // Nassau net: p1 +6, p2 -6.
        XCTAssertEqual(outcome.net["p1"], 8)
        XCTAssertEqual(outcome.net["p2"], -8)
        XCTAssertEqual(outcome.transactions.count, 1)
        XCTAssertEqual(outcome.transactions[0].fromPlayerID, "p2")
        XCTAssertEqual(outcome.transactions[0].toPlayerID, "p1")
        XCTAssertEqual(outcome.transactions[0].amount, 8)
    }
}
