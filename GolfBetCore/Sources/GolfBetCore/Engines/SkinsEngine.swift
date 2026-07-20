import Foundation

public struct SkinsConfig: Codable, Hashable, Sendable {
    public var playerIDs: [String]
    public var betPerSkin: Double
    public var useNetScore: Bool
    public var carryOverOnTie: Bool

    public init(playerIDs: [String], betPerSkin: Double = 5, useNetScore: Bool = false, carryOverOnTie: Bool = true) {
        self.playerIDs = playerIDs
        self.betPerSkin = betPerSkin
        self.useNetScore = useNetScore
        self.carryOverOnTie = carryOverOnTie
    }
}

public enum SkinHoleOutcome: Codable, Hashable, Sendable {
    /// A single player had the outright lowest score. `skinsValue` is how
    /// many skins were on the line (1, or more if prior holes carried over).
    case won(playerID: String, skinsValue: Int)
    /// Two or more players tied for lowest; no one won this hole.
    case tied
}

public struct SkinsResult: Sendable {
    public var holeOutcomes: [Int: SkinHoleOutcome]
    public var skinsWonCount: [String: Int]
    public var payouts: [PlayerMoneyResult]
}

/// Classic skins game: lowest score on a hole wins the skin. Ties (by
/// default) carry the skin's value to the next hole. Everyone antes
/// `betPerSkin` into the pot each hole; the skin winner takes the pot.
public enum SkinsEngine {
    public static func compute(context: RoundContext, config: SkinsConfig) -> SkinsResult {
        let playerIDs = config.playerIDs
        let holes = context.completeHoles(for: playerIDs)
        var holeOutcomes: [Int: SkinHoleOutcome] = [:]
        var skinsWonCount: [String: Int] = [:]
        var net: [String: Double] = Dictionary(uniqueKeysWithValues: playerIDs.map { ($0, 0) })
        var carry = 1

        for hole in holes {
            let scores: [(id: String, score: Int)] = playerIDs.compactMap { pid in
                let score = config.useNetScore
                    ? context.netStrokes(player: pid, hole: hole)
                    : context.grossStrokes(player: pid, hole: hole)
                guard let score else { return nil }
                return (pid, score)
            }
            guard scores.count == playerIDs.count, let minScore = scores.map(\.score).min() else { continue }
            let lowest = scores.filter { $0.score == minScore }

            if lowest.count == 1 {
                let winner = lowest[0].id
                holeOutcomes[hole] = .won(playerID: winner, skinsValue: carry)
                skinsWonCount[winner, default: 0] += carry
                for pid in playerIDs {
                    let ante = config.betPerSkin * Double(carry)
                    net[pid, default: 0] += (pid == winner) ? ante * Double(playerIDs.count - 1) : -ante
                }
                carry = 1
            } else {
                holeOutcomes[hole] = .tied
                carry = config.carryOverOnTie ? carry + 1 : 1
            }
        }

        let payouts = playerIDs.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return SkinsResult(holeOutcomes: holeOutcomes, skinsWonCount: skinsWonCount, payouts: payouts)
    }
}
