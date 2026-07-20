import Foundation

/// Everything a game engine needs to compute results: the course, the
/// players in the round, and whatever strokes have been entered so far.
/// Engines are pure functions over this snapshot, so they can be called
/// after every hole to show live, in-progress results, or once at the end
/// for the final settlement.
public struct RoundContext: Sendable {
    public let course: CourseInfo
    public let players: [RoundPlayer]
    public let strokes: [StrokeEntry]

    private let strokesByPlayerAndHole: [String: [Int: Int]]

    public init(course: CourseInfo, players: [RoundPlayer], strokes: [StrokeEntry]) {
        self.course = course
        self.players = players
        self.strokes = strokes

        var lookup: [String: [Int: Int]] = [:]
        for entry in strokes {
            lookup[entry.playerID, default: [:]][entry.hole] = entry.strokes
        }
        self.strokesByPlayerAndHole = lookup
    }

    public func player(_ id: String) -> RoundPlayer? {
        players.first { $0.id == id }
    }

    public func grossStrokes(player playerID: String, hole: Int) -> Int? {
        strokesByPlayerAndHole[playerID]?[hole]
    }

    /// Handicap strokes this player receives on this hole, based on their
    /// course handicap and the hole's stroke index. Supports course
    /// handicaps above 18 (an extra stroke on the hardest holes) up to 54.
    public func strokesReceived(player playerID: String, hole: Int) -> Int {
        guard let player = player(playerID), let holeInfo = course.hole(hole) else { return 0 }
        let handicap = player.courseHandicap
        guard handicap > 0, holeInfo.strokeIndex > 0 else { return 0 }
        var received = 0
        var threshold = holeInfo.strokeIndex
        while handicap >= threshold {
            received += 1
            threshold += 18
        }
        return received
    }

    public func netStrokes(player playerID: String, hole: Int) -> Int? {
        guard let gross = grossStrokes(player: playerID, hole: hole) else { return nil }
        return gross - strokesReceived(player: playerID, hole: hole)
    }

    /// Hole numbers, in order, for which every player in `playerIDs` has a
    /// recorded score. Used so games only score holes that are fully
    /// entered rather than treating a missing score as a zero.
    public func completeHoles(for playerIDs: [String]) -> [Int] {
        course.holes
            .map { $0.number }
            .filter { hole in playerIDs.allSatisfy { grossStrokes(player: $0, hole: hole) != nil } }
            .sorted()
    }
}
