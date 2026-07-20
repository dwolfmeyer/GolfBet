import Foundation

/// Who the wolf picked as a partner on a given hole, or `nil` to go lone wolf.
/// This is a live in-round decision (not derived from strokes), so it's fed
/// in as input rather than computed.
public struct WolfHoleDecision: Codable, Hashable, Sendable {
    public var hole: Int
    public var partnerID: String?

    public init(hole: Int, partnerID: String?) {
        self.hole = hole
        self.partnerID = partnerID
    }
}

public struct WolfConfig: Codable, Hashable, Sendable {
    /// Exactly 4 players, in tee-off/wolf rotation order.
    public var playerOrder: [String]
    public var betPerHole: Double
    public var loneWolfMultiplier: Double
    public var useNetScore: Bool
    public var decisions: [WolfHoleDecision]

    public init(
        playerOrder: [String],
        betPerHole: Double = 2,
        loneWolfMultiplier: Double = 2,
        useNetScore: Bool = false,
        decisions: [WolfHoleDecision] = []
    ) {
        self.playerOrder = playerOrder
        self.betPerHole = betPerHole
        self.loneWolfMultiplier = loneWolfMultiplier
        self.useNetScore = useNetScore
        self.decisions = decisions
    }
}

public enum WolfHoleOutcome: Codable, Hashable, Sendable {
    case win(winners: [String], losers: [String], isLoneWolf: Bool)
    case push
}

public struct WolfHoleResult: Identifiable, Sendable {
    public var id: Int { hole }
    public var hole: Int
    public var wolf: String
    public var partner: String?
    public var outcome: WolfHoleOutcome
}

public struct WolfResult: Sendable {
    public var holeResults: [WolfHoleResult]
    public var payouts: [PlayerMoneyResult]
}

/// Wolf: the wolf rotates every hole through a fixed 4-player order. After
/// watching tee shots the wolf either picks a partner (2v2, best ball) or
/// goes it alone against the other three (best ball of the three), for a
/// bigger multiplier. Money moves pairwise between every winner and every
/// loser, so a 2v2 win is worth 2x betPerHole to each winner and a lone
/// wolf win is worth 3x betPerHole*multiplier to the wolf.
public enum WolfEngine {
    public static func compute(context: RoundContext, config: WolfConfig) -> WolfResult {
        guard config.playerOrder.count == 4 else {
            return WolfResult(holeResults: [], payouts: config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: 0) })
        }

        var net: [String: Double] = Dictionary(uniqueKeysWithValues: config.playerOrder.map { ($0, 0) })
        var holeResults: [WolfHoleResult] = []
        let decisionsByHole = Dictionary(uniqueKeysWithValues: config.decisions.map { ($0.hole, $0) })
        let completeHoles = context.completeHoles(for: config.playerOrder)

        func score(_ playerID: String, hole: Int) -> Int? {
            config.useNetScore
                ? context.netStrokes(player: playerID, hole: hole)
                : context.grossStrokes(player: playerID, hole: hole)
        }

        for hole in completeHoles {
            guard let decision = decisionsByHole[hole] else { continue }
            let wolfIndex = (hole - 1) % 4
            let wolf = config.playerOrder[wolfIndex]
            let others = config.playerOrder.filter { $0 != wolf }

            if let partner = decision.partnerID, others.contains(partner) {
                let teammates = [wolf, partner]
                let opponents = others.filter { $0 != partner }
                let teamScores = teammates.compactMap { score($0, hole: hole) }
                let oppScores = opponents.compactMap { score($0, hole: hole) }
                guard teamScores.count == 2, oppScores.count == 2,
                      let teamBest = teamScores.min(), let oppBest = oppScores.min() else { continue }

                if teamBest == oppBest {
                    holeResults.append(WolfHoleResult(hole: hole, wolf: wolf, partner: partner, outcome: .push))
                } else {
                    let winners = teamBest < oppBest ? teammates : opponents
                    let losers = teamBest < oppBest ? opponents : teammates
                    applyPairwise(winners: winners, losers: losers, unitAmount: config.betPerHole, into: &net)
                    holeResults.append(WolfHoleResult(hole: hole, wolf: wolf, partner: partner, outcome: .win(winners: winners, losers: losers, isLoneWolf: false)))
                }
            } else {
                let oppScores = others.compactMap { score($0, hole: hole) }
                guard let wolfScore = score(wolf, hole: hole), oppScores.count == 3, let oppBest = oppScores.min() else { continue }

                if wolfScore == oppBest {
                    holeResults.append(WolfHoleResult(hole: hole, wolf: wolf, partner: nil, outcome: .push))
                } else {
                    let winners = wolfScore < oppBest ? [wolf] : others
                    let losers = wolfScore < oppBest ? others : [wolf]
                    applyPairwise(winners: winners, losers: losers, unitAmount: config.betPerHole * config.loneWolfMultiplier, into: &net)
                    holeResults.append(WolfHoleResult(hole: hole, wolf: wolf, partner: nil, outcome: .win(winners: winners, losers: losers, isLoneWolf: true)))
                }
            }
        }

        let payouts = config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return WolfResult(holeResults: holeResults, payouts: payouts)
    }
}

/// Every winner collects `unitAmount` from every loser (so a 2-winner,
/// 2-loser hole is worth 2x unitAmount to each winner).
func applyPairwise(winners: [String], losers: [String], unitAmount: Double, into net: inout [String: Double]) {
    for winner in winners {
        net[winner, default: 0] += unitAmount * Double(losers.count)
    }
    for loser in losers {
        net[loser, default: 0] -= unitAmount * Double(winners.count)
    }
}
