import Foundation

/// One side's press state for a specific banker-vs-opponent match on a
/// specific hole. Either side can press independently; if both press, the
/// bet quadruples rather than just doubling.
public struct BankerPress: Codable, Hashable, Sendable {
    public var hole: Int
    public var opponentID: String
    public var golferPressed: Bool
    public var bankerPressed: Bool

    public init(hole: Int, opponentID: String, golferPressed: Bool = false, bankerPressed: Bool = false) {
        self.hole = hole
        self.opponentID = opponentID
        self.golferPressed = golferPressed
        self.bankerPressed = bankerPressed
    }
}

public struct BankerConfig: Codable, Hashable, Sendable {
    /// Rotation order the banker role passes through, one hole at a time
    /// (wraps around for rounds longer than the player count).
    public var playerOrder: [String]
    /// Floor every player's personal price is clamped to, agreed before
    /// the round starts.
    public var minimumBet: Double
    /// Each player's own price for their individual match against the
    /// banker, whenever they're not the one banking. Falls back to
    /// `minimumBet` for a player with no entry.
    public var playerBets: [String: Double]
    /// Optional ceiling the banker sets on how high a single match's bet
    /// can escalate via presses. `nil` means no cap.
    public var bankerMaxBet: Double?
    public var useNetScore: Bool
    /// If true, a hole where either player in a match makes birdie or
    /// better automatically doubles that match's bet.
    public var autoDoubleOnBirdie: Bool
    /// Press calls, keyed by hole + opponent (a banker's match against
    /// each opponent presses independently).
    public var presses: [BankerPress]

    public init(
        playerOrder: [String],
        minimumBet: Double = 1,
        playerBets: [String: Double] = [:],
        bankerMaxBet: Double? = nil,
        useNetScore: Bool = false,
        autoDoubleOnBirdie: Bool = false,
        presses: [BankerPress] = []
    ) {
        self.playerOrder = playerOrder
        self.minimumBet = minimumBet
        self.playerBets = playerBets
        self.bankerMaxBet = bankerMaxBet
        self.useNetScore = useNetScore
        self.autoDoubleOnBirdie = autoDoubleOnBirdie
        self.presses = presses
    }

    /// A player's personal price, floored to the round's minimum bet.
    public func price(for playerID: String) -> Double {
        max(playerBets[playerID] ?? minimumBet, minimumBet)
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
    public var amount: Double
}

public struct BankerHoleResult: Identifiable, Sendable {
    public var id: Int { hole }
    public var hole: Int
    public var banker: String
    public var outcomes: [BankerHoleOutcome]
}

public struct BankerResult: Sendable {
    public var holeResults: [BankerHoleResult]
    public var payouts: [PlayerMoneyResult]
}

/// Banker: one player banks each hole (rotating through the group) and
/// plays a separate 1-on-1 match against every other player for that hole.
/// Each opponent wagers their own price (never below the round's minimum
/// bet); either the opponent or the banker can press that specific match
/// to double it, and if both press it quadruples. A birdie or better by
/// either player in the match can also auto-double it. The banker can cap
/// how high any single match is allowed to escalate.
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

        func isBirdieOrBetter(_ playerID: String, hole: Int) -> Bool {
            guard let gross = context.grossStrokes(player: playerID, hole: hole),
                  let par = context.course.hole(hole)?.par else { return false }
            return gross <= par - 1
        }

        func betAmount(banker: String, opponent: String, hole: Int) -> Double {
            var amount = config.price(for: opponent)
            let press = config.presses.first { $0.hole == hole && $0.opponentID == opponent }
            if press?.golferPressed == true { amount *= 2 }
            if press?.bankerPressed == true { amount *= 2 }
            if config.autoDoubleOnBirdie, isBirdieOrBetter(banker, hole: hole) || isBirdieOrBetter(opponent, hole: hole) {
                amount *= 2
            }
            if let cap = config.bankerMaxBet {
                amount = min(amount, cap)
            }
            return amount
        }

        for hole in completeHoles {
            let bankerIndex = (hole - 1) % config.playerOrder.count
            let banker = config.playerOrder[bankerIndex]
            let opponents = config.playerOrder.filter { $0 != banker }

            guard let bankerScore = score(banker, hole: hole) else { continue }
            var outcomes: [BankerHoleOutcome] = []
            for opponent in opponents {
                guard let opponentScore = score(opponent, hole: hole) else { continue }
                let amount = betAmount(banker: banker, opponent: opponent, hole: hole)
                if bankerScore < opponentScore {
                    net[banker, default: 0] += amount
                    net[opponent, default: 0] -= amount
                    outcomes.append(BankerHoleOutcome(opponentID: opponent, result: .bankerWon, amount: amount))
                } else if opponentScore < bankerScore {
                    net[banker, default: 0] -= amount
                    net[opponent, default: 0] += amount
                    outcomes.append(BankerHoleOutcome(opponentID: opponent, result: .opponentWon, amount: amount))
                } else {
                    outcomes.append(BankerHoleOutcome(opponentID: opponent, result: .push, amount: amount))
                }
            }
            holeResults.append(BankerHoleResult(hole: hole, banker: banker, outcomes: outcomes))
        }

        let payouts = config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return BankerResult(holeResults: holeResults, payouts: payouts)
    }
}
