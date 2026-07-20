import Foundation

/// A participant in a single round. Not every player has an app account —
/// guests are identified by a locally generated id.
public struct RoundPlayer: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public var name: String
    /// Strokes this player receives for the round, already adjusted for the
    /// course/tee (i.e. "course handicap", not the raw handicap index).
    public var courseHandicap: Int

    public init(id: String, name: String, courseHandicap: Int = 0) {
        self.id = id
        self.name = name
        self.courseHandicap = courseHandicap
    }
}
