import Foundation
import FirebaseFirestore

/// Owns the live list of friend groups the signed-in user belongs to, plus
/// group membership mutations (invite by email, add/remove guest players).
@MainActor
final class GroupService: ObservableObject {
    @Published var groups: [FriendGroup] = []
    @Published var errorMessage: String?

    private let db = Firestore.firestore()
    private var listener: ListenerRegistration?

    func startListening(uid: String) {
        listener?.remove()
        listener = db.collection("groups")
            .whereField("memberUIDs", arrayContains: uid)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                self.groups = snapshot?.documents.compactMap { try? $0.data(as: FriendGroup.self) } ?? []
            }
    }

    /// Listens to a single group document (used by the group detail screen
    /// so member/guest changes reflect live without re-querying the list).
    func startListeningSingleGroup(groupID: String) {
        listener?.remove()
        listener = db.collection("groups").document(groupID)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                guard let group = try? snapshot?.data(as: FriendGroup.self) else { return }
                self.groups = [group]
            }
    }

    func stopListening() {
        listener?.remove()
        listener = nil
    }

    @discardableResult
    func createGroup(name: String, owner: AppUser) async throws -> String {
        guard let uid = owner.id else { throw AuthError.notSignedIn }
        let group = FriendGroup(
            name: name,
            ownerUID: uid,
            memberUIDs: [uid],
            memberNames: [uid: owner.displayName],
            guestPlayers: [],
            createdAt: Timestamp(date: Date())
        )
        let ref = try db.collection("groups").addDocument(from: group)
        return ref.documentID
    }

    func addGuestPlayer(groupID: String, name: String) async throws {
        let guest = GuestPlayer(name: name)
        let data = try FirestoreEncoder().encode(guest)
        try await db.collection("groups").document(groupID).updateData([
            "guestPlayers": FieldValue.arrayUnion([data]),
        ])
    }

    func removeGuestPlayer(groupID: String, guest: GuestPlayer) async throws {
        let data = try FirestoreEncoder().encode(guest)
        try await db.collection("groups").document(groupID).updateData([
            "guestPlayers": FieldValue.arrayRemove([data]),
        ])
    }

    /// Invites an existing GolfBet user into the group by their account
    /// email. There's no invite/accept flow yet — this adds them directly,
    /// which is fine for a trusted friend group.
    func addMember(groupID: String, email: String) async throws {
        let snapshot = try await db.collection("users")
            .whereField("email", isEqualTo: email.lowercased())
            .limit(to: 1)
            .getDocuments()
        guard let doc = snapshot.documents.first,
              let user = try? doc.data(as: AppUser.self),
              let uid = user.id else {
            throw AuthError.message("No GolfBet account found for \(email).")
        }
        try await db.collection("groups").document(groupID).updateData([
            "memberUIDs": FieldValue.arrayUnion([uid]),
            "memberNames.\(uid)": user.displayName,
        ])
    }
}
