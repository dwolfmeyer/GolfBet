import Foundation

/// Head-to-head (match play) stroke allocation: only the *difference*
/// between two players' course handicaps matters, not either one's
/// absolute number. The higher-handicap player gets a stroke on each of
/// the hardest holes (lowest stroke index) up to that difference — e.g. a
/// 19 playing a 15 (difference of 4) gets a stroke on the 4 hardest holes.
/// Returns 0 for the lower-handicap player, or for a difference smaller
/// than the hole's stroke index.
public func matchPlayStrokes(playerHandicap: Int, opponentHandicap: Int, holeStrokeIndex: Int) -> Int {
    let diff = playerHandicap - opponentHandicap
    guard diff > 0, holeStrokeIndex > 0 else { return 0 }
    var received = 0
    var threshold = holeStrokeIndex
    while diff >= threshold {
        received += 1
        threshold += 18
    }
    return received
}
