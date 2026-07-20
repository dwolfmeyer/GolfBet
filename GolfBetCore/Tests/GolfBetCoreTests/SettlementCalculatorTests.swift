import XCTest
@testable import GolfBetCore

final class SettlementCalculatorTests: XCTestCase {
    func testNetAmountsCombinesMultipleGames() {
        let game1 = [PlayerMoneyResult(playerID: "p1", amount: 4), PlayerMoneyResult(playerID: "p2", amount: -4)]
        let game2 = [
            PlayerMoneyResult(playerID: "p1", amount: 4),
            PlayerMoneyResult(playerID: "p2", amount: 1),
            PlayerMoneyResult(playerID: "p3", amount: -5),
        ]

        let net = SettlementCalculator.netAmounts(gamePayouts: [game1, game2])

        XCTAssertEqual(net["p1"], 8)
        XCTAssertEqual(net["p2"], -3)
        XCTAssertEqual(net["p3"], -5)
    }

    func testMinimalTransactionsSettleLargestFirst() {
        let net = ["p1": 8.0, "p2": -3.0, "p3": -5.0]

        let transactions = SettlementCalculator.minimalTransactions(net: net)

        XCTAssertEqual(transactions.count, 2)
        XCTAssertEqual(transactions[0].fromPlayerID, "p3")
        XCTAssertEqual(transactions[0].toPlayerID, "p1")
        XCTAssertEqual(transactions[0].amount, 5)
        XCTAssertEqual(transactions[1].fromPlayerID, "p2")
        XCTAssertEqual(transactions[1].toPlayerID, "p1")
        XCTAssertEqual(transactions[1].amount, 3)
    }

    func testBalancedNetProducesNoTransactions() {
        let net = ["p1": 0.001, "p2": -0.001]
        let transactions = SettlementCalculator.minimalTransactions(net: net)
        XCTAssertTrue(transactions.isEmpty)
    }
}
