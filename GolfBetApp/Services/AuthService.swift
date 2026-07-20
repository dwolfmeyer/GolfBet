import Foundation
import FirebaseAuth
import FirebaseFirestore

enum AuthError: LocalizedError {
    case notSignedIn
    case message(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "You need to sign in first."
        case .message(let text): return text
        }
    }
}

/// Wraps FirebaseAuth + the `users/{uid}` profile document. Published state
/// drives which root screen (auth vs. main app) is shown.
@MainActor
final class AuthService: ObservableObject {
    @Published private(set) var currentUser: AppUser?
    @Published private(set) var isLoading = true

    private var authHandle: AuthStateDidChangeListenerHandle?
    private let db = Firestore.firestore()

    var uid: String? { Auth.auth().currentUser?.uid }
    var isSignedIn: Bool { currentUser != nil }

    init() {
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, firebaseUser in
            guard let self else { return }
            Task { await self.handleAuthChange(firebaseUser) }
        }
    }

    deinit {
        if let authHandle {
            Auth.auth().removeStateDidChangeListener(authHandle)
        }
    }

    private func handleAuthChange(_ firebaseUser: FirebaseAuth.User?) async {
        guard let firebaseUser else {
            currentUser = nil
            isLoading = false
            return
        }
        do {
            let snapshot = try await db.collection("users").document(firebaseUser.uid).getDocument()
            if let user = try? snapshot.data(as: AppUser.self) {
                currentUser = user
            } else {
                // First sign-in: profile doc doesn't exist yet.
                let profile = AppUser(
                    id: firebaseUser.uid,
                    displayName: firebaseUser.displayName ?? firebaseUser.email ?? "Golfer",
                    email: firebaseUser.email ?? "",
                    createdAt: Timestamp(date: Date())
                )
                try db.collection("users").document(firebaseUser.uid).setData(from: profile, merge: true)
                currentUser = profile
            }
        } catch {
            currentUser = nil
        }
        isLoading = false
    }

    func signUp(email: String, password: String, displayName: String) async throws {
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        let changeRequest = result.user.createProfileChangeRequest()
        changeRequest.displayName = displayName
        try await changeRequest.commitChanges()

        let profile = AppUser(id: result.user.uid, displayName: displayName, email: email, createdAt: Timestamp(date: Date()))
        try db.collection("users").document(result.user.uid).setData(from: profile, merge: true)
        currentUser = profile
    }

    func signIn(email: String, password: String) async throws {
        _ = try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func signOut() throws {
        try Auth.auth().signOut()
    }
}
