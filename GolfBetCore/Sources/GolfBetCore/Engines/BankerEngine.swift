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
    /// Every player who takes a turn banking. Who actually banks a given
    /// hole is *not* a fixed rotation through this list — see
    /// `BankerEngine.bankerSequence`.
    public var playerOrder: [String]
    /// Who banks hole 1, chosen manually (there's no previous hole to base
    /// it on). Falls back to `playerOrder.first` if unset. Every hole
    /// after that is determined by the previous hole's outright low score.
    public var firstHoleBankerID: String?
    /// Floor every price is clamped to, agreed before the round starts.
    public var minimumBet: Double
    /// Each golfer's own price for their match against the banker on a
    /// given hole, keyed by `"<hole>_<playerID>"`. Set live, hole by hole,
    /// by the golfer themself. Falls back to `minimumBet`.
    public var holeBets: [String: Double]
    /// The banker's proposed ceiling for a hole (applies to every match on
    /// that hole equally), keyed by `"<hole>"`. Bounds a golfer's own
    /// price-and-press, but not the banker's own press or an auto-double —
    /// the banker can always choose to press past their own number.
    public var holeMaxBets: [String: Double]
    public var useNetScore: Bool
    /// If true, a hole where either player in a match makes birdie or
    /// better automatically doubles that match's bet.
    public var autoDoubleOnBirdie: Bool
    /// Press calls, keyed by hole + opponent (a banker's match against
    /// each opponent presses independently).
    public var presses: [BankerPress]

    public init(
        playerOrder: [String],
        firstHoleBankerID: String? = nil,
        minimumBet: Double = 1,
        holeBets: [String: Double] = [:],
        holeMaxBets: [String: Double] = [:],
        useNetScore: Bool = false,
        autoDoubleOnBirdie: Bool = false,
        presses: [BankerPress] = []
    ) {
        self.playerOrder = playerOrder
        self.firstHoleBankerID = firstHoleBankerID
        self.minimumBet = minimumBet
        self.holeBets = holeBets
        self.holeMaxBets = holeMaxBets
        self.useNetScore = useNetScore
        self.autoDoubleOnBirdie = autoDoubleOnBirdie
        self.presses = presses
    }

    public static func holeBetKey(hole: Int, playerID: String) -> String { "\(hole)_\(playerID)" }
    public static func holeMaxKey(hole: Int) -> String { "\(hole)" }

    /// A golfer's own price for their match on this hole, floored to the
    /// round's minimum bet.
    public func price(hole: Int, playerID: String) -> Double {
        max(holeBets[Self.holeBetKey(hole: hole, playerID: playerID)] ?? minimumBet, minimumBet)
    }

    public func maxBet(hole: Int) -> Double? {
        holeMaxBets[Self.holeMaxKey(hole: hole)]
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

/// Banker: one player banks each hole and plays a separate 1-on-1 match
/// against every other player for that hole. Each match is priced per
/// hole — the golfer sets their own price (never below the round's
/// minimum bet) and the banker can propose a ceiling for the hole. Either
/// side can press their specific match to double it; if both press it
/// quadruples, and the banker's own press always applies on top of their
/// own cap. A birdie or better by either player in the match can also
/// auto-double it.
///
/// When `useNetScore` is on, strokes are allocated match-play style: only
/// the *difference* between the banker's and that specific opponent's
/// course handicap matters for their head-to-head match, not either
/// player's absolute handicap (see `matchPlayStrokes`).
public enum BankerEngine {
    /// Who banks each hole. Hole 1 is `config.firstHoleBankerID` (or the
    /// first player, if that was never set — there's no previous hole to
    /// derive it from). After that, the banker for a hole is whoever had
    /// the single lowest gross score on the *previous* hole.
    ///
    /// A tie for lowest is resolved two ways:
    /// - If the outgoing banker was one of the tied players, they keep the
    ///   role outright — a tie can't cost them the bank.
    /// - Otherwise (a group of non-bankers tied *and* beat the banker),
    ///   the role goes to whichever of those tied players had the better
    ///   (lower) score on the hole before that, looking back another hole
    ///   at a time until the tie among just that group breaks. E.g. Dave
    ///   banks hole 3 and loses it to Joe and Sam tying at 4; Joe shot a 4
    ///   on hole 2 and Sam a 5, so Joe banks hole 4. If it's still tied
    ///   after running out of earlier holes to check, it falls to
    ///   whichever of them comes first in `playerOrder`.
    ///
    /// Only includes holes that can currently be determined — stops once
    /// it reaches a hole whose previous hole isn't fully scored yet.
    public static func bankerSequence(context: RoundContext, config: BankerConfig) -> [Int: String] {
        guard !config.playerOrder.isEmpty else { return [:] }
        let holeNumbers = context.course.holes.map(\.number).sorted()
        guard let firstHole = holeNumbers.first else { return [:] }

        var result: [Int: String] = [:]
        var current = config.firstHoleBankerID ?? config.playerOrder[0]
        result[firstHole] = current

        let complete = Set(context.completeHoles(for: config.playerOrder))
        for hole in holeNumbers where hole > firstHole {
            let previous = hole - 1
            guard complete.contains(previous) else { break }
            let scores = config.playerOrder.map { (id: $0, score: context.grossStrokes(player: $0, hole: previous)!) }
            let minScore = scores.map(\.score).min()!
            let lowest = scores.filter { $0.score == minScore }.map(\.id)

            if lowest.count == 1 {
                current = lowest[0]
            } else if !lowest.contains(current) {
                current = resolveTie(among: lowest, tiedOnHole: previous, context: context)
            }
            // else: the banker was part of the tie, so they stay — no change.
            result[hole] = current
        }
        return result
    }

    /// Breaks a tie among `players` (who all matched the lowest score on
    /// `tiedOnHole`) by comparing just their own scores on the hole
    /// before that, and the hole before that, until one of them comes out
    /// ahead. Falls back to the first of `players` (in `playerOrder`
    /// order) if it's still tied once there are no more holes to check.
    private static func resolveTie(among players: [String], tiedOnHole: Int, context: RoundContext) -> String {
        var candidates = players
        var checkHole = tiedOnHole - 1
        while candidates.count > 1, checkHole >= 1 {
            let scores = candidates.compactMap { id in
                context.grossStrokes(player: id, hole: checkHole).map { (id: id, score: $0) }
            }
            guard scores.count == candidates.count, let minScore = scores.map(\.score).min() else { break }
            candidates = scores.filter { $0.score == minScore }.map(\.id)
            checkHole -= 1
        }
        return candidates.first ?? players[0]
    }

    public static func compute(context: RoundContext, config: BankerConfig) -> BankerResult {
        guard config.playerOrder.count >= 2 else {
            return BankerResult(holeResults: [], payouts: config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: 0) })
        }

        var net: [String: Double] = Dictionary(uniqueKeysWithValues: config.playerOrder.map { ($0, 0) })
        var holeResults: [BankerHoleResult] = []
        let completeHoles = context.completeHoles(for: config.playerOrder)
        let bankerByHole = bankerSequence(context: context, config: config)

        func matchScore(_ playerID: String, against opponentID: String, hole: Int) -> Int? {
            guard let gross = context.grossStrokes(player: playerID, hole: hole) else { return nil }
            guard config.useNetScore,
                  let player = context.player(playerID),
                  let opponent = context.player(opponentID),
                  let strokeIndex = context.course.hole(hole)?.strokeIndex else { return gross }
            let strokes = matchPlayStrokes(playerHandicap: player.courseHandicap, opponentHandicap: opponent.courseHandicap, holeStrokeIndex: strokeIndex)
            return gross - strokes
        }

        func isBirdieOrBetter(_ playerID: String, hole: Int) -> Bool {
            guard let gross = context.grossStrokes(player: playerID, hole: hole),
                  let par = context.course.hole(hole)?.par else { return false }
            return gross <= par - 1
        }

        func betAmount(banker: String, opponent: String, hole: Int) -> Double {
            var amount = config.price(hole: hole, playerID: opponent)
            let press = config.presses.first { $0.hole == hole && $0.opponentID == opponent }
            if press?.golferPressed == true { amount *= 2 }
            if let cap = config.maxBet(hole: hole) {
                amount = min(amount, cap)
            }
            if press?.bankerPressed == true { amount *= 2 }
            if config.autoDoubleOnBirdie, isBirdieOrBetter(banker, hole: hole) || isBirdieOrBetter(opponent, hole: hole) {
                amount *= 2
            }
            return amount
        }

        for hole in completeHoles {
            guard let banker = bankerByHole[hole] else { continue }
            let opponents = config.playerOrder.filter { $0 != banker }

            var outcomes: [BankerHoleOutcome] = []
            for opponent in opponents {
                guard let bankerScore = matchScore(banker, against: opponent, hole: hole),
                      let opponentScore = matchScore(opponent, against: banker, hole: hole) else { continue }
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
            if !outcomes.isEmpty {
                holeResults.append(BankerHoleResult(hole: hole, banker: banker, outcomes: outcomes))
            }
        }

        let payouts = config.playerOrder.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return BankerResult(holeResults: holeResults, payouts: payouts)
    }

    /// Which player — if either — receives a match-play stroke on this
    /// hole for this specific banker/opponent pairing, based on the gap
    /// between their course handicaps and the hole's real stroke index.
    /// Returns `nil` when neither does (handicaps equal, or the gap is
    /// smaller than the hole's index). Purely a display helper — doesn't
    /// require any strokes to be entered yet.
    public static func strokeAdvantage(banker: RoundPlayer, opponent: RoundPlayer, holeStrokeIndex: Int) -> String? {
        if matchPlayStrokes(playerHandicap: banker.courseHandicap, opponentHandicap: opponent.courseHandicap, holeStrokeIndex: holeStrokeIndex) > 0 {
            return banker.id
        }
        if matchPlayStrokes(playerHandicap: opponent.courseHandicap, opponentHandicap: banker.courseHandicap, holeStrokeIndex: holeStrokeIndex) > 0 {
            return opponent.id
        }
        return nil
    }
}
