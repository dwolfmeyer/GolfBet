import Foundation

public enum NassauFormat: String, Codable, Hashable, Sendable {
    /// Whoever wins more holes in the segment wins the segment's bet.
    case matchPlay
    /// Whoever has the lower total (best-ball) strokes over the segment
    /// wins the segment's bet.
    case strokePlay
}

public struct NassauPress: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    /// Hole the press starts on. The press covers the rest of whichever
    /// 9 that hole falls in (front: startHole...9, back: startHole...18).
    public var startHole: Int
    public var amount: Double

    public init(id: String = UUID().uuidString, startHole: Int, amount: Double) {
        self.id = id
        self.startHole = startHole
        self.amount = amount
    }
}

public struct NassauConfig: Codable, Hashable, Sendable {
    public var teamA: [String]
    public var teamB: [String]
    public var frontBet: Double
    public var backBet: Double
    public var totalBet: Double
    public var format: NassauFormat
    public var useNetScore: Bool
    public var presses: [NassauPress]

    public init(
        teamA: [String],
        teamB: [String],
        frontBet: Double = 5,
        backBet: Double = 5,
        totalBet: Double = 5,
        format: NassauFormat = .matchPlay,
        useNetScore: Bool = true,
        presses: [NassauPress] = []
    ) {
        self.teamA = teamA
        self.teamB = teamB
        self.frontBet = frontBet
        self.backBet = backBet
        self.totalBet = totalBet
        self.format = format
        self.useNetScore = useNetScore
        self.presses = presses
    }
}

public enum NassauSegmentWinner: Codable, Hashable, Sendable {
    case teamA
    case teamB
    case push
}

public struct NassauSegmentResult: Identifiable, Sendable {
    public var id: String
    public var label: String
    public var holes: [Int]
    public var isComplete: Bool
    public var winner: NassauSegmentWinner?
    public var amount: Double
}

public struct NassauResult: Sendable {
    public var segments: [NassauSegmentResult]
    public var payouts: [PlayerMoneyResult]
}

public enum NassauEngine {
    public static func compute(context: RoundContext, config: NassauConfig) -> NassauResult {
        let allPlayers = config.teamA + config.teamB
        let holeCount = context.course.holeCount
        let frontHoles = Array(1...min(9, holeCount))
        let backHoles = holeCount > 9 ? Array(10...holeCount) : []
        let totalHoles = Array(1...holeCount)

        var segments: [NassauSegmentResult] = []
        segments.append(makeSegment(id: "front", label: "Front 9", holes: frontHoles, amount: config.frontBet, context: context, config: config))
        if !backHoles.isEmpty {
            segments.append(makeSegment(id: "back", label: "Back 9", holes: backHoles, amount: config.backBet, context: context, config: config))
        }
        segments.append(makeSegment(id: "total", label: "Total 18", holes: totalHoles, amount: config.totalBet, context: context, config: config))

        for press in config.presses {
            let segmentHoles: [Int]
            let label: String
            if press.startHole <= 9 {
                segmentHoles = Array(press.startHole...min(9, holeCount))
                label = "Press (F, from #\(press.startHole))"
            } else {
                segmentHoles = Array(press.startHole...holeCount)
                label = "Press (B, from #\(press.startHole))"
            }
            segments.append(makeSegment(id: "press-\(press.id)", label: label, holes: segmentHoles, amount: press.amount, context: context, config: config))
        }

        var net: [String: Double] = Dictionary(uniqueKeysWithValues: allPlayers.map { ($0, 0) })
        for segment in segments {
            guard let winner = segment.winner, winner != .push, segment.amount != 0 else { continue }
            let winningTeam = winner == .teamA ? config.teamA : config.teamB
            let losingTeam = winner == .teamA ? config.teamB : config.teamA
            guard !winningTeam.isEmpty, !losingTeam.isEmpty else { continue }
            let gainPerWinner = segment.amount / Double(winningTeam.count)
            let lossPerLoser = segment.amount / Double(losingTeam.count)
            for pid in winningTeam { net[pid, default: 0] += gainPerWinner }
            for pid in losingTeam { net[pid, default: 0] -= lossPerLoser }
        }

        let payouts = allPlayers.map { PlayerMoneyResult(playerID: $0, amount: roundedCents(net[$0] ?? 0)) }
        return NassauResult(segments: segments, payouts: payouts)
    }

    private static func bestBallNetScore(team: [String], hole: Int, context: RoundContext, useNet: Bool) -> Int? {
        let scores = team.compactMap { pid -> Int? in
            useNet ? context.netStrokes(player: pid, hole: hole) : context.grossStrokes(player: pid, hole: hole)
        }
        guard scores.count == team.count, !scores.isEmpty else { return nil }
        return scores.min()
    }

    private static func makeSegment(
        id: String,
        label: String,
        holes: [Int],
        amount: Double,
        context: RoundContext,
        config: NassauConfig
    ) -> NassauSegmentResult {
        let allPlayers = config.teamA + config.teamB
        let completeHoles = context.completeHoles(for: allPlayers).filter { holes.contains($0) }
        let isComplete = completeHoles.count == holes.count && !holes.isEmpty

        guard isComplete else {
            return NassauSegmentResult(id: id, label: label, holes: holes, isComplete: false, winner: nil, amount: amount)
        }

        switch config.format {
        case .matchPlay:
            var aHolesWon = 0
            var bHolesWon = 0
            for hole in holes {
                guard let aScore = bestBallNetScore(team: config.teamA, hole: hole, context: context, useNet: config.useNetScore),
                      let bScore = bestBallNetScore(team: config.teamB, hole: hole, context: context, useNet: config.useNetScore) else { continue }
                if aScore < bScore { aHolesWon += 1 }
                else if bScore < aScore { bHolesWon += 1 }
            }
            let winner: NassauSegmentWinner = aHolesWon == bHolesWon ? .push : (aHolesWon > bHolesWon ? .teamA : .teamB)
            return NassauSegmentResult(id: id, label: label, holes: holes, isComplete: true, winner: winner, amount: amount)
        case .strokePlay:
            let aTotal = holes.compactMap { bestBallNetScore(team: config.teamA, hole: $0, context: context, useNet: config.useNetScore) }.reduce(0, +)
            let bTotal = holes.compactMap { bestBallNetScore(team: config.teamB, hole: $0, context: context, useNet: config.useNetScore) }.reduce(0, +)
            let winner: NassauSegmentWinner = aTotal == bTotal ? .push : (aTotal < bTotal ? .teamA : .teamB)
            return NassauSegmentResult(id: id, label: label, holes: holes, isComplete: true, winner: winner, amount: amount)
        }
    }
}
