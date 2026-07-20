import FirebaseFirestore

/// A player without an app account. Identified by a stable locally
/// generated id so they can still be referenced from round/game configs
/// exactly like a signed-in member.
struct GuestPlayer: Codable, Identifiable, Hashable {
    var id: String
    var name: String

    init(id: String = UUID().uuidString, name: String) {
        self.id = id
        self.name = name
    }
}

// Note: not Hashable — FirebaseFirestore.Timestamp (createdAt) is an
// NSObject subclass, not Swift Hashable. Navigate by group id (String)
// instead of passing the value itself where Hashable would be required.
struct FriendGroup: Codable, Identifiable {
    @DocumentID var id: String?
    var name: String
    var ownerUID: String
    var memberUIDs: [String]
    /// uid -> display name, denormalized so member lists render without an
    /// extra round-trip per member.
    var memberNames: [String: String]
    var guestPlayers: [GuestPlayer]
    var createdAt: Timestamp?

    /// All player ids this group can field for a round: app members + guests.
    var allPlayerIDs: [String] {
        memberUIDs + guestPlayers.map(\.id)
    }

    func displayName(for playerID: String) -> String {
        if let name = memberNames[playerID] { return name }
        if let guest = guestPlayers.first(where: { $0.id == playerID }) { return guest.name }
        return "Unknown"
    }
}
