import Foundation

public struct Transaction: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var fromPlayerID: String
    public var toPlayerID: String
    public var amount: Double

    public init(id: String = UUID().uuidString, fromPlayerID: String, toPlayerID: String, amount: Double) {
        self.id = id
        self.fromPlayerID = fromPlayerID
        self.toPlayerID = toPlayerID
        self.amount = amount
    }
}

/// Combines every game's payouts for a round into one net dollar figure per
/// player, then reduces that into the smallest possible set of payments
/// (rather than every pair of players settling every game separately).
public enum SettlementCalculator {
    public static func netAmounts(gamePayouts: [[PlayerMoneyResult]]) -> [String: Double] {
        var net: [String: Double] = [:]
        for game in gamePayouts {
            for result in game {
                net[result.playerID, default: 0] += result.amount
            }
        }
        return net.mapValues { roundedCents($0) }
    }

    /// Greedy largest-creditor-vs-largest-debtor matching. Not guaranteed to
    /// be the theoretical minimum number of transactions in every case, but
    /// it's simple, deterministic, and always at most (playerCount - 1)
    /// transactions.
    public static func minimalTransactions(net: [String: Double], epsilon: Double = 0.005) -> [Transaction] {
        let filtered = net.filter { abs($0.value) > epsilon }
        var creditors = filtered.filter { $0.value > 0 }
            .map { (id: $0.key, amount: $0.value) }
            .sorted { $0.amount > $1.amount }
        var debtors = filtered.filter { $0.value < 0 }
            .map { (id: $0.key, amount: -$0.value) }
            .sorted { $0.amount > $1.amount }

        var transactions: [Transaction] = []
        var ci = 0
        var di = 0
        while ci < creditors.count && di < debtors.count {
            let amount = min(creditors[ci].amount, debtors[di].amount)
            if amount > epsilon {
                transactions.append(Transaction(fromPlayerID: debtors[di].id, toPlayerID: creditors[ci].id, amount: roundedCents(amount)))
            }
            creditors[ci].amount -= amount
            debtors[di].amount -= amount
            if creditors[ci].amount <= epsilon { ci += 1 }
            if debtors[di].amount <= epsilon { di += 1 }
        }
        return transactions
    }
}
