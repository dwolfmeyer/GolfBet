import FirebaseFirestore
import GolfBetCore

/// Firestore document for a single round. Lives at
/// `groups/{groupID}/rounds/{roundID}`.
///
/// Strokes are stored as a flat `[String: Int]` map (key: "playerID_hHole")
/// rather than an array so a single stroke entry can be written with a
/// targeted dot-path field update (`strokes.p1_h4`) instead of reading,
/// mutating, and rewriting the whole array on every tap — important since
/// this is the field every player's device writes to most often during a
/// round.
// Note: not Hashable — FirebaseFirestore.Timestamp (createdAt/playedAt) is
// an NSObject subclass, not Swift Hashable.
struct RoundDocument: Codable, Identifiable {
    @DocumentID var id: String?
    var groupID: String
    var courseName: String
    var holes: [HoleInfo]
    var players: [RoundPlayer]
    var games: [GameInstance]
    var strokes: [String: Int]
    var createdByUID: String
    var createdAt: Timestamp?
    var playedAt: Timestamp
    var isComplete: Bool

    static func strokeKey(playerID: String, hole: Int) -> String {
        "\(playerID)_h\(hole)"
    }

    var course: CourseInfo {
        CourseInfo(name: courseName, holes: holes)
    }

    var strokeEntries: [StrokeEntry] {
        strokes.compactMap { key, value in
            let parts = key.components(separatedBy: "_h")
            guard parts.count == 2, let hole = Int(parts[1]) else { return nil }
            return StrokeEntry(playerID: parts[0], hole: hole, strokes: value)
        }
    }

    var roundContext: RoundContext {
        RoundContext(course: course, players: players, strokes: strokeEntries)
    }

    func playerName(for id: String) -> String {
        players.first { $0.id == id }?.name ?? "Unknown"
    }
}
