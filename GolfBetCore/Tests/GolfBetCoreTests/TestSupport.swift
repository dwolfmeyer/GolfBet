import Foundation
@testable import GolfBetCore

/// A course with sequential par-4 holes and stroke index equal to hole
/// number, so tests don't have to think about handicap allocation unless
/// they're specifically testing it.
func makeCourse(holeCount: Int, par: Int = 4) -> CourseInfo {
    let holes = (1...holeCount).map { HoleInfo(number: $0, par: par, strokeIndex: $0) }
    return CourseInfo(name: "Test Course", holes: holes)
}

/// Builds StrokeEntry values from `["playerID": [hole1Score, hole2Score, ...]]`.
func makeStrokes(_ scores: [String: [Int]]) -> [StrokeEntry] {
    var entries: [StrokeEntry] = []
    for (player, holeScores) in scores {
        for (index, strokes) in holeScores.enumerated() {
            entries.append(StrokeEntry(playerID: player, hole: index + 1, strokes: strokes))
        }
    }
    return entries
}

func makePlayers(_ ids: [String], courseHandicap: Int = 0) -> [RoundPlayer] {
    ids.map { RoundPlayer(id: $0, name: $0, courseHandicap: courseHandicap) }
}

func payout(_ results: [PlayerMoneyResult], _ playerID: String) -> Double {
    results.first { $0.playerID == playerID }?.amount ?? 0
}
