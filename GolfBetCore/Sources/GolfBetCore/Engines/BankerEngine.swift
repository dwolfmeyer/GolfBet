import Foundation

public struct BankerConfig: Codable, Hashable, Sendable {
    /// Rotation order the banker role passes through, one hole at a time
    /// (wraps around for rounds longer than the player count).
    public var playerOrder: [String]
    public var baseBet: Double
    public var useNetScore: Bool
    /// Holes where the banker chose to double the bet before tee-off.
    public var doubledHoles: Set<Int>

    public init(playerOrder: [String], baseBet: Double = 2, useNetScore: Bool = false, doubledHoles: Set<Int> = []) {
        self.playerOrder = playerOrder
        self.baseBet = baseBet
        self.useNetScore = useNetScore
        self.doubledHoles = doubledHoles
    }
}

public enum BankerMatchResult: String, Codable, Hashable, Sendable {
    case bankerWon
    case opponentWon
    case push
}

public struct BankerHoleOutcome: Codable, Hashable, Sendable {
    public var opponentID: String
    public var result: BankerMatchResult
}

public struct BankerHoleResult: Identifiable, Sendable {
    public var id: Int { hole }
    public var hole: Int
    public var banker: String
    public var multiplier: Double
    public var outcomes: [BankerHoleOutcome]
}

public struct BankerResult: Sendable {
    public var holeResults: [BankerHoleResult]
    public var payouts: [PlayerMoneyResult]
}

/// Banker: one player banks each hole (rotating through the group) and
/// plays a separate 1-on-1 match against every other player for that hole,
/// optionally doubled. The banker can win against some opponents and lose
/// to others on the same hole.
public enum BankerEngine {
    public static func compute(context: RoundContext, config: BankerConfig) -> BankerResult {
        guard config.playerOrder.count >= 2 else {
            return BankerResult(holeResults: [], payouts: config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: 0) })
        }

        var net: [String: Double] = Dictionary(uniqueKeysWithValues: config.playerOrder.map { ($0, 0) })
        var holeResults: [BankerHoleResult] = []
        let completeHoles = context.completeHoles(for: config.playerOrder)

        func score(_ playerID: String, hole: Int) -> Int? {
            config.useNetScore
                ? context.netStrokes(player: playerID, hole: hole)
                : context.grossStrokes(player: playerID, hole: hole)
        }

        for hole in completeHoles {
            let bankerIndex = (hole - 1) % config.playerOrder.count
            let banker = config.playerOrder[bankerIndex]
            let opponents = config.playerOrder.filter { $0 != banker }
            let multiplier: Double = config.doubledHoles.contains(hole) ? 2 : 1
            let amount = config.baseBet * multiplier

            guard let bankerScore = score(banker, hole: hole) else { continue }
            var outcomes: [BankerHoleOutcome] = []
            for opponent in opponents {
                guard let opponentScore = score(opponent, hole: hole) else { continue }
                if bankerScore < opponentScore {
                    net[banker, default: 0] += amount
                    net[opponent, default: 0] -= amount
                    outcomes.append(BankerHoleOutcome(opponentID: opponent, result: .bankerWon))
                } else if opponentScore < bankerScore {
                    net[banker, default: 0] -= amount
                    net[opponent, default: 0] += amount
                    outcomes.append(BankerHoleOutcome(opponentID: opponent, result: .opponentWon))
                } else {
                    outcomes.append(BankerHoleOutcome(opponentID: opponent, result: .push))
                }
            }
            holeResults.append(BankerHoleResult(hole: hole, banker: banker, multiplier: multiplier, outcomes: outcomes))
        }

        let payouts = config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return BankerResult(holeResults: holeResults, payouts: payouts)
    }
}
