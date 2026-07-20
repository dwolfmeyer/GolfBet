import Foundation

/// One player's gross strokes on one hole.
public struct StrokeEntry: Codable, Hashable, Sendable {
    public var playerID: String
    public var hole: Int
    public var strokes: Int

    public init(playerID: String, hole: Int, strokes: Int) {
        self.playerID = playerID
        self.hole = hole
        self.strokes = strokes
    }
}
