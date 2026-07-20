import Foundation

/// Per-hole award winners. Unlike the other games, Bingo Bango Bongo isn't
/// derived from strokes — each category is an on-course observation
/// (first ball on the green, closest to the pin once everyone's on, first
/// ball in the hole) entered directly by whoever is scoring. A category
/// left `nil` simply wasn't recorded for that hole and awards no point.
public struct BingoBangoBongoHoleAwards: Codable, Hashable, Sendable, Identifiable {
    public var id: Int { hole }
    public var hole: Int
    public var bingoPlayerID: String?
    public var bangoPlayerID: String?
    public var bongoPlayerID: String?

    public init(hole: Int, bingoPlayerID: String? = nil, bangoPlayerID: String? = nil, bongoPlayerID: String? = nil) {
        self.hole = hole
        self.bingoPlayerID = bingoPlayerID
        self.bangoPlayerID = bangoPlayerID
        self.bongoPlayerID = bongoPlayerID
    }
}

public struct BingoBangoBongoConfig: Codable, Hashable, Sendable {
    public var playerIDs: [String]
    public var pointValue: Double
    public var awards: [BingoBangoBongoHoleAwards]

    public init(playerIDs: [String], pointValue: Double = 1, awards: [BingoBangoBongoHoleAwards] = []) {
        self.playerIDs = playerIDs
        self.pointValue = pointValue
        self.awards = awards
    }
}

public struct BingoBangoBongoResult: Sendable {
    public var pointsByPlayer: [String: Int]
    public var payouts: [PlayerMoneyResult]
}

/// Each point (bingo/bango/bongo) is worth `pointValue`, paid to the
/// point-winner by every other player in the game.
public enum BingoBangoBongoEngine {
    public static func compute(config: BingoBangoBongoConfig) -> BingoBangoBongoResult {
        var net: [String: Double] = Dictionary(uniqueKeysWithValues: config.playerIDs.map { ($0, 0) })
        var points: [String: Int] = Dictionary(uniqueKeysWithValues: config.playerIDs.map { ($0, 0) })

        for award in config.awards {
            for winner in [award.bingoPlayerID, award.bangoPlayerID, award.bongoPlayerID] {
                guard let winner, config.playerIDs.contains(winner) else { continue }
                points[winner, default: 0] += 1
                let others = config.playerIDs.filter { $0 != winner }
                applyPairwise(winners: [winner], losers: others, unitAmount: config.pointValue, into: &net)
            }
        }

        let payouts = config.playerIDs.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return BingoBangoBongoResult(pointsByPlayer: points, payouts: payouts)
    }
}
