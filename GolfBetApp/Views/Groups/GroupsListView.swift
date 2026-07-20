import SwiftUI

struct GroupsListView: View {
    @EnvironmentObject private var authService: AuthService
    @StateObject private var groupService = GroupService()
    @State private var isPresentingCreateGroup = false

    var body: some View {
        NavigationStack {
            Group {
                if groupService.groups.isEmpty {
                    ContentUnavailableView(
                        "No Groups Yet",
                        systemImage: "person.3",
                        description: Text("Create a group with your regular golf buddies to start tracking games.")
                    )
                } else {
                    List(groupService.groups) { group in
                        NavigationLink(value: group.id ?? "") {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.name).font(.headline)
                                Text("\(group.allPlayerIDs.count) player\(group.allPlayerIDs.count == 1 ? "" : "s")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Groups")
            .navigationDestination(for: String.self) { groupID in
                GroupDetailView(groupID: groupID)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isPresentingCreateGroup = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $isPresentingCreateGroup) {
                CreateGroupSheet(groupService: groupService)
            }
            .onAppear {
                if let uid = authService.uid {
                    groupService.startListening(uid: uid)
                }
            }
            .onDisappear {
                groupService.stopListening()
            }
        }
    }
}

private struct CreateGroupSheet: View {
    @EnvironmentObject private var authService: AuthService
    @ObservedObject var groupService: GroupService
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Group name (e.g. Saturday Crew)", text: $name)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("New Group")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task { await create() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || isSubmitting)
                }
            }
        }
    }

    private func create() async {
        guard let user = authService.currentUser else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await groupService.createGroup(name: name.trimmingCharacters(in: .whitespaces), owner: user)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
