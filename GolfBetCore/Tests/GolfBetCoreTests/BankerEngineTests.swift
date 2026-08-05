import XCTest
@testable import GolfBetCore

final class BankerEngineTests: XCTestCase {
    // MARK: - Banker rotation

    func testFirstHoleBankerDefaultsToFirstPlayerWhenUnset() {
        let ids = ["p1", "p2", "p3"]
        let context = RoundContext(course: makeCourse(holeCount: 1), players: makePlayers(ids), strokes: [])
        let config = BankerConfig(playerOrder: ids)

        XCTAssertEqual(BankerEngine.bankerSequence(context: context, config: config)[1], "p1")
    }

    func testBankerAdvancesToSoleLowScorer() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        let context = RoundContext(course: makeCourse(holeCount: 2), players: players, strokes: makeStrokes(["p1": [5], "p2": [3]]))
        let config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1")

        let sequence = BankerEngine.bankerSequence(context: context, config: config)
        XCTAssertEqual(sequence[1], "p1")
        XCTAssertEqual(sequence[2], "p2") // p2's outright low score on hole 1 wins them the bank
    }

    func testTieKeepsBankerWhenBankerWasInTheTie() {
        let ids = ["p1", "p2", "p3"]
        let players = makePlayers(ids)
        let context = RoundContext(course: makeCourse(holeCount: 2), players: players, strokes: makeStrokes(["p1": [4], "p2": [4], "p3": [6]]))
        let config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1")

        // p1 and p2 tie for low on hole 1; p1 (the outgoing banker) was in
        // the tie, so they keep the role.
        XCTAssertEqual(BankerEngine.bankerSequence(context: context, config: config)[2], "p1")
    }

    /// When a tied group beats the banker with no earlier hole available
    /// to break the tie between them, it falls to whoever comes first in
    /// playerOrder among the tied players (not to the ousted banker).
    func testTieAmongNonBankersWithNoPriorHoleFallsBackToFirstTiedPlayer() {
        let ids = ["p1", "p2", "p3"]
        let players = makePlayers(ids)
        let context = RoundContext(course: makeCourse(holeCount: 2), players: players, strokes: makeStrokes(["p1": [4], "p2": [4], "p3": [6]]))
        let config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p3")

        // p1 and p2 tie for low on hole 1, beating p3 (the outgoing
        // banker) outright. There's no hole 0 to break their tie, so it
        // falls to p1 (first of the tied pair in playerOrder).
        XCTAssertEqual(BankerEngine.bankerSequence(context: context, config: config)[2], "p1")
    }

    /// The exact worked example: Dave banks hole 3 and loses it to Joe and
    /// Sam tying each other. Joe shot a 4 on hole 2, Sam a 5 — Joe's
    /// better hole 2 wins him the bank for hole 4.
    func testTieAmongNonBankersResolvesByTheirOwnPreviousHole() {
        let ids = ["dave", "joe", "sam"]
        let players = makePlayers(ids)
        let context = RoundContext(
            course: makeCourse(holeCount: 4),
            players: players,
            strokes: makeStrokes([
                "dave": [3, 2, 6], // wins holes 1 and 2 outright, so banks holes 2 and 3
                "joe": [5, 4, 4],
                "sam": [6, 5, 4],
            ])
        )
        let config = BankerConfig(playerOrder: ids, firstHoleBankerID: "dave")

        let sequence = BankerEngine.bankerSequence(context: context, config: config)
        XCTAssertEqual(sequence[2], "dave")
        XCTAssertEqual(sequence[3], "dave")
        // Hole 3: joe and sam tie at 4, both beating dave's 6. Break the
        // tie with hole 2: joe shot 4, sam shot 5 -> joe banks hole 4.
        XCTAssertEqual(sequence[4], "joe")
    }

    func testBankerSequenceStopsAtUndeterminedHole() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        // Only hole 1 has been scored.
        let context = RoundContext(course: makeCourse(holeCount: 3), players: players, strokes: makeStrokes(["p1": [4], "p2": [5]]))
        let config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1")

        let sequence = BankerEngine.bankerSequence(context: context, config: config)
        XCTAssertNotNil(sequence[1])
        XCTAssertNotNil(sequence[2]) // derivable from hole 1's result
        XCTAssertNil(sequence[3]) // hole 2 isn't scored yet, so hole 3 can't be determined
    }

    // MARK: - Pricing

    func testPerHoleCustomPricesAndMinimumBetFloor() {
        let ids = ["p1", "p2", "p3"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 3)
        let strokes = makeStrokes([
            "p1": [5, 6, 4],
            "p2": [3, 5, 4],
            "p3": [6, 3, 4],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        var config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1", minimumBet: 2, useNetScore: false)
        config.holeBets[BankerConfig.holeBetKey(hole: 1, playerID: "p3")] = 4
        config.holeBets[BankerConfig.holeBetKey(hole: 2, playerID: "p1")] = 6
        config.holeBets[BankerConfig.holeBetKey(hole: 2, playerID: "p3")] = 3
        // Hole 3: nobody sets a price, so both fall back to the minimum.

        let result = BankerEngine.compute(context: context, config: config)

        // p2 wins hole 1 outright (3) -> banks hole 2. p3 wins hole 2
        // outright (3) -> banks hole 3. Hole 3 ties, but there's no hole 4
        // to hand off to, so that doesn't matter here.
        XCTAssertEqual(result.holeResults[0].banker, "p1")
        XCTAssertEqual(result.holeResults[1].banker, "p2")
        XCTAssertEqual(result.holeResults[2].banker, "p3")

        XCTAssertEqual(result.holeResults[0].outcomes.first { $0.opponentID == "p2" }?.amount, 2, accuracy: 0.001)
        XCTAssertEqual(result.holeResults[0].outcomes.first { $0.opponentID == "p3" }?.amount, 4, accuracy: 0.001)
        XCTAssertEqual(result.holeResults[1].outcomes.first { $0.opponentID == "p1" }?.amount, 6, accuracy: 0.001)
        XCTAssertEqual(result.holeResults[1].outcomes.first { $0.opponentID == "p3" }?.amount, 3, accuracy: 0.001)
        XCTAssertEqual(result.holeResults[2].outcomes.first { $0.opponentID == "p1" }?.amount, 2, accuracy: 0.001)

        XCTAssertEqual(payout(result.payouts, "p1"), -4, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), 5, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p3"), -1, accuracy: 0.001)
    }

    /// Mirrors a worked real-world example: golfer bets $5, presses to $10
    /// (hits the banker's $10 max for the hole), banker presses back —
    /// the banker's own press isn't bound by their own cap, so it goes to $20.
    func testBankerPressIsNotBoundByTheBankersOwnCap() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 1)
        let strokes = makeStrokes(["p1": [3], "p2": [5]])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        var config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1", minimumBet: 1, useNetScore: false)
        config.holeBets[BankerConfig.holeBetKey(hole: 1, playerID: "p2")] = 5
        config.holeMaxBets[BankerConfig.holeMaxKey(hole: 1)] = 10
        config.presses = [BankerPress(hole: 1, opponentID: "p2", golferPressed: true, bankerPressed: true)]

        let result = BankerEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].outcomes[0].amount, 20, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p1"), 20, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -20, accuracy: 0.001)
    }

    /// A golfer's own press IS bound by the banker's cap (16 -> capped to
    /// 10) until the banker also presses, at which point the cap no longer
    /// applies to that further escalation (10 -> 20).
    func testCapBoundsGolferPressButNotSubsequentBankerPress() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 2)
        // p2 wins hole 1 outright, so they bank hole 2.
        let strokes = makeStrokes([
            "p1": [5, 4],
            "p2": [4, 5],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        var config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1", minimumBet: 1, useNetScore: false)
        // Hole 1: banker is p1, opponent p2. Golfer presses only.
        config.holeBets[BankerConfig.holeBetKey(hole: 1, playerID: "p2")] = 8
        config.holeMaxBets[BankerConfig.holeMaxKey(hole: 1)] = 10
        // Hole 2: banker is p2, opponent p1. Both press.
        config.holeBets[BankerConfig.holeBetKey(hole: 2, playerID: "p1")] = 8
        config.holeMaxBets[BankerConfig.holeMaxKey(hole: 2)] = 10
        config.presses = [
            BankerPress(hole: 1, opponentID: "p2", golferPressed: true),
            BankerPress(hole: 2, opponentID: "p1", golferPressed: true, bankerPressed: true),
        ]

        let result = BankerEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].banker, "p1")
        XCTAssertEqual(result.holeResults[1].banker, "p2")
        XCTAssertEqual(result.holeResults[0].outcomes[0].amount, 10, accuracy: 0.001) // 8*2=16, capped to 10
        XCTAssertEqual(result.holeResults[1].outcomes[0].amount, 20, accuracy: 0.001) // 8*2=16, capped to 10, then banker press *2 = 20
    }

    func testAutoDoubleOnBirdie() {
        let ids = ["p1", "p2"]
        let players = makePlayers(ids)
        let course = makeCourse(holeCount: 2) // par 4 each
        // p2 wins hole 1 outright, so they bank hole 2; p1 birdies hole 2.
        let strokes = makeStrokes([
            "p1": [5, 3],
            "p2": [4, 4],
        ])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = BankerConfig(playerOrder: ids, firstHoleBankerID: "p1", minimumBet: 2, useNetScore: false, autoDoubleOnBirdie: true)
        let result = BankerEngine.compute(context: context, config: config)

        XCTAssertEqual(result.holeResults[0].banker, "p1")
        XCTAssertEqual(result.holeResults[1].banker, "p2")
        XCTAssertEqual(result.holeResults[0].outcomes[0].amount, 2, accuracy: 0.001) // no birdie
        XCTAssertEqual(result.holeResults[1].outcomes[0].amount, 4, accuracy: 0.001) // p1's birdie doubles it

        XCTAssertEqual(payout(result.payouts, "p1"), 2, accuracy: 0.001)
        XCTAssertEqual(payout(result.payouts, "p2"), -2, accuracy: 0.001)
    }

    // MARK: - Match-play stroke advantage

    func testMatchPlayStrokesDifferential() {
        // A 19 vs a 15 (difference of 4) gets a stroke on the 4 hardest holes.
        XCTAssertEqual(matchPlayStrokes(playerHandicap: 19, opponentHandicap: 15, holeStrokeIndex: 4), 1)
        XCTAssertEqual(matchPlayStrokes(playerHandicap: 19, opponentHandicap: 15, holeStrokeIndex: 5), 0)
        XCTAssertEqual(matchPlayStrokes(playerHandicap: 15, opponentHandicap: 19, holeStrokeIndex: 1), 0)
        XCTAssertEqual(matchPlayStrokes(playerHandicap: 19, opponentHandicap: 19, holeStrokeIndex: 1), 0)
    }

    func testStrokeAdvantageHelper() {
        let banker = RoundPlayer(id: "banker", name: "Banker", courseHandicap: 19)
        let opponent = RoundPlayer(id: "opp", name: "Opp", courseHandicap: 15)

        XCTAssertEqual(BankerEngine.strokeAdvantage(banker: banker, opponent: opponent, holeStrokeIndex: 4), "banker")
        XCTAssertNil(BankerEngine.strokeAdvantage(banker: banker, opponent: opponent, holeStrokeIndex: 5))
        XCTAssertEqual(BankerEngine.strokeAdvantage(banker: opponent, opponent: banker, holeStrokeIndex: 4), "opp")
    }

    func testUseNetScoreAppliesPairwiseMatchPlayDifferential() {
        let players = [
            RoundPlayer(id: "banker", name: "Banker", courseHandicap: 19),
            RoundPlayer(id: "opp", name: "Opp", courseHandicap: 15),
        ]
        // Stroke index 4 is within the 4-stroke gap, so the banker (higher
        // handicap) gets 1 stroke here.
        let course = CourseInfo(name: "t", holes: [HoleInfo(number: 1, par: 4, strokeIndex: 4)])
        let strokes = makeStrokes(["banker": [5], "opp": [4]])
        let context = RoundContext(course: course, players: players, strokes: strokes)

        let config = BankerConfig(playerOrder: ["banker", "opp"], firstHoleBankerID: "banker", minimumBet: 1, useNetScore: true)
        let result = BankerEngine.compute(context: context, config: config)

        // Gross: banker 5, opp 4 (opp wins outright). Net: banker gets a
        // stroke (5-1=4), opp doesn't (4-0=4) -> the match ties.
        XCTAssertEqual(result.holeResults[0].outcomes[0].result, .push)
    }
}
