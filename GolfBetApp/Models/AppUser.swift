import FirebaseFirestore

// Note: not Hashable — FirebaseFirestore.Timestamp is an NSObject subclass,
// not Swift Hashable, so a stored Timestamp? would break synthesis.
struct AppUser: Codable, Identifiable {
    @DocumentID var id: String?
    var displayName: String
    var email: String
    var createdAt: Timestamp?
}
