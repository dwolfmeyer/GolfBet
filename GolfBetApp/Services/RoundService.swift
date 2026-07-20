import Foundation
import FirebaseFirestore
import GolfBetCore

/// Owns a single round's live document plus every mutation the scorecard
/// and game-setup screens need. Strokes are written as targeted field
/// updates so simultaneous edits from different players' phones merge
/// instead of racing on a whole-document write.
@MainActor
final class RoundService: ObservableObject {
    @Published var round: RoundDocument?
    @Published var errorMessage: String?

    private let db = Firestore.firestore()
    private var listener: ListenerRegistration?

    private func roundRef(groupID: String, roundID: String) -> DocumentReference {
        db.collection("groups").document(groupID).collection("rounds").document(roundID)
    }

    @discardableResult
    func createRound(
        groupID: String,
        course: CourseInfo,
        players: [RoundPlayer],
        games: [GameInstance],
        createdByUID: String,
        playedAt: Date
    ) async throws -> String {
        let doc = RoundDocument(
            groupID: groupID,
            courseName: course.name,
            holes: course.holes,
            players: players,
            games: games,
            strokes: [:],
            createdByUID: createdByUID,
            createdAt: Timestamp(date: Date()),
            playedAt: Timestamp(date: playedAt),
            isComplete: false
        )
        let ref = try db.collection("groups").document(groupID).collection("rounds").addDocument(from: doc)
        return ref.documentID
    }

    func startListening(groupID: String, roundID: String) {
        listener?.remove()
        listener = roundRef(groupID: groupID, roundID: roundID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                self.round = try? snapshot?.data(as: RoundDocument.self)
            }
    }

    func stopListening() {
        listener?.remove()
        listener = nil
        round = nil
    }

    func setStroke(groupID: String, roundID: String, playerID: String, hole: Int, strokes: Int?) async throws {
        let key = RoundDocument.strokeKey(playerID: playerID, hole: hole)
        let field = "strokes.\(key)"
        if let strokes {
            try await roundRef(groupID: groupID, roundID: roundID).updateData([field: strokes])
        } else {
            try await roundRef(groupID: groupID, roundID: roundID).updateData([field: FieldValue.delete()])
        }
    }

    /// Rewrites the full `games` array. Used for setup-time config changes
    /// (bet amounts, teams) and for the live in-round decisions each game
    /// carries in its own config (Wolf partner picks, BBB awards, Banker
    /// doubles, Nassau presses) — those change far less often than raw
    /// strokes, so a whole-array rewrite is fine here.
    func updateGames(groupID: String, roundID: String, games: [GameInstance]) async throws {
        let encoded = try games.map { try FirestoreEncoder().encode($0) }
        try await roundRef(groupID: groupID, roundID: roundID).updateData(["games": encoded])
    }

    func markComplete(groupID: String, roundID: String, isComplete: Bool = true) async throws {
        try await roundRef(groupID: groupID, roundID: roundID).updateData(["isComplete": isComplete])
    }

    func listRounds(groupID: String) async throws -> [RoundDocument] {
        let snapshot = try await db.collection("groups").document(groupID).collection("rounds")
            .order(by: "playedAt", descending: true)
            .getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: RoundDocument.self) }
    }
}
