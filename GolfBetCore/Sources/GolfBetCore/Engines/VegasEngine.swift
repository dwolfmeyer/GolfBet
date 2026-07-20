import Foundation

public struct VegasConfig: Codable, Hashable, Sendable {
    /// Exactly 2 players per team.
    public var teamA: [String]
    public var teamB: [String]
    public var pointValue: Double
    public var useNetScore: Bool
    /// "Flip" house rule: if enabled, a team that blows up a hole (their
    /// worse score is `flipBogeysThreshold` or more over par) has its own
    /// two-digit number flipped to put the bad score in the tens digit
    /// instead of the good one, inflating their number as a penalty for
    /// the blow-up hole. This is a common but not universal house rule —
    /// confirm the exact trigger with your group before relying on it.
    public var useFlipRule: Bool
    public var flipBogeysThreshold: Int

    public init(
        teamA: [String],
        teamB: [String],
        pointValue: Double = 1,
        useNetScore: Bool = true,
        useFlipRule: Bool = false,
        flipBogeysThreshold: Int = 3
    ) {
        self.teamA = teamA
        self.teamB = teamB
        self.pointValue = pointValue
        self.useNetScore = useNetScore
        self.useFlipRule = useFlipRule
        self.flipBogeysThreshold = flipBogeysThreshold
    }
}

public enum VegasHoleWinner: Codable, Hashable, Sendable {
    case teamA
    case teamB
    case push
}

public struct VegasHoleResult: Identifiable, Sendable {
    public var id: Int { hole }
    public var hole: Int
    public var teamANumber: Int
    public var teamBNumber: Int
    public var teamAFlipped: Bool
    public var teamBFlipped: Bool
    public var pointDifference: Int
    public var winner: VegasHoleWinner
}

public struct VegasResult: Sendable {
    public var holeResults: [VegasHoleResult]
    public var payouts: [PlayerMoneyResult]
}

/// Vegas/Daytona: two 2-player teams. Each hole, a team's two scores
/// combine into a two-digit number (better score as the tens digit, so
/// lower is better), the teams' numbers are compared, and the losing team
/// pays the winning team the point difference times `pointValue`.
public enum VegasEngine {
    public static func compute(context: RoundContext, config: VegasConfig) -> VegasResult {
        guard config.teamA.count == 2, config.teamB.count == 2 else {
            let all = config.teamA + config.teamB
            return VegasResult(holeResults: [], payouts: all.map { PlayerMoneyResult(playerID: $0, amount: 0) })
        }

        let allPlayers = config.teamA + config.teamB
        var net: [String: Double] = Dictionary(uniqueKeysWithValues: allPlayers.map { ($0, 0) })
        var holeResults: [VegasHoleResult] = []
        let completeHoles = context.completeHoles(for: allPlayers)

        func score(_ playerID: String, hole: Int) -> Int? {
            config.useNetScore
                ? context.netStrokes(player: playerID, hole: hole)
                : context.grossStrokes(player: playerID, hole: hole)
        }

        for hole in completeHoles {
            guard let par = context.course.hole(hole)?.par else { continue }
            let aScores = config.teamA.compactMap { score($0, hole: hole) }
            let bScores = config.teamB.compactMap { score($0, hole: hole) }
            guard aScores.count == 2, bScores.count == 2 else { continue }

            let (aNumber, aFlipped) = teamNumber(scores: aScores, par: par, config: config)
            let (bNumber, bFlipped) = teamNumber(scores: bScores, par: par, config: config)

            let winner: VegasHoleWinner
            let diff = abs(aNumber - bNumber)
            if aNumber == bNumber {
                winner = .push
            } else if aNumber < bNumber {
                winner = .teamA
                for pid in config.teamA { net[pid, default: 0] += config.pointValue * Double(diff) / 2 }
                for pid in config.teamB { net[pid, default: 0] -= config.pointValue * Double(diff) / 2 }
            } else {
                winner = .teamB
                for pid in config.teamB { net[pid, default: 0] += config.pointValue * Double(diff) / 2 }
                for pid in config.teamA { net[pid, default: 0] -= config.pointValue * Double(diff) / 2 }
            }

            holeResults.append(VegasHoleResult(
                hole: hole,
                teamANumber: aNumber,
                teamBNumber: bNumber,
                teamAFlipped: aFlipped,
                teamBFlipped: bFlipped,
                pointDifference: diff,
                winner: winner
            ))
        }

        let payouts = allPlayers.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return VegasResult(holeResults: holeResults, payouts: payouts)
    }

    private static func teamNumber(scores: [Int], par: Int, config: VegasConfig) -> (number: Int, flipped: Bool) {
        let low = scores.min()!
        let high = scores.max()!
        let normal = low * 10 + high
        guard config.useFlipRule, high - par >= config.flipBogeysThreshold, low != high else {
            return (normal, false)
        }
        return (high * 10 + low, true)
    }
}
