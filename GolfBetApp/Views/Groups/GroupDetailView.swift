import SwiftUI
import GolfBetCore

struct GroupDetailView: View {
    let groupID: String

    @StateObject private var groupService = GroupService()
    @StateObject private var roundService = RoundService()
    @State private var rounds: [RoundDocument] = []
    @State private var isPresentingInvite = false
    @State private var isPresentingAddGuest = false
    @State private var isLoadingRounds = false

    var body: some View {
        Group {
            if let liveGroup = groupService.groups.first {
                content(for: liveGroup)
            } else {
                ProgressView()
            }
        }
        .task {
            groupService.startListeningSingleGroup(groupID: groupID)
            await loadRounds()
        }
        .onDisappear {
            groupService.stopListening()
        }
    }

    @ViewBuilder
    private func content(for liveGroup: FriendGroup) -> some View {
        List {
            Section("Players") {
                ForEach(liveGroup.memberUIDs, id: \.self) { uid in
                    Label(liveGroup.memberNames[uid] ?? "Member", systemImage: "person.fill")
                }
                ForEach(liveGroup.guestPlayers) { guest in
                    Label(guest.name, systemImage: "person.fill.questionmark")
                }
                Button {
                    isPresentingInvite = true
                } label: {
                    Label("Invite Member by Email", systemImage: "envelope")
                }
                Button {
                    isPresentingAddGuest = true
                } label: {
                    Label("Add Guest Player", systemImage: "person.badge.plus")
                }
            }

            Section("Rounds") {
                NavigationLink {
                    RoundSetupView(group: liveGroup)
                } label: {
                    Label("Start New Round", systemImage: "flag.fill")
                        .font(.headline)
                }

                if isLoadingRounds {
                    ProgressView()
                } else if rounds.isEmpty {
                    Text("No rounds played yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(rounds) { round in
                        NavigationLink {
                            RoundDetailView(groupID: groupID, roundID: round.id ?? "")
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(round.courseName).font(.subheadline.weight(.medium))
                                Text(round.playedAt.dateValue().formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(liveGroup.name)
        .sheet(isPresented: $isPresentingInvite) {
            InviteMemberSheet(groupService: groupService, groupID: groupID)
        }
        .sheet(isPresented: $isPresentingAddGuest) {
            AddGuestSheet(groupService: groupService, groupID: groupID)
        }
    }

    private func loadRounds() async {
        isLoadingRounds = true
        defer { isLoadingRounds = false }
        rounds = (try? await roundService.listRounds(groupID: groupID)) ?? []
    }
}

private struct InviteMemberSheet: View {
    @ObservedObject var groupService: GroupService
    let groupID: String
    @Environment(\.dismiss) private var dismiss

    @State private var email = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Email", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("They need to have already created a GolfBet account with this email.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Invite Member")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task { await submit() }
                    }
                    .disabled(email.trimmingCharacters(in: .whitespaces).isEmpty || isSubmitting)
                }
            }
        }
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await groupService.addMember(groupID: groupID, email: email.trimmingCharacters(in: .whitespaces).lowercased())
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct AddGuestSheet: View {
    @ObservedObject var groupService: GroupService
    let groupID: String
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Guest name", text: $name)
                Text("Use this for golf buddies who don't have the app. You can still enter their scores and settle up with them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("Add Guest Player")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task { await submit() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || isSubmitting)
                }
            }
        }
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await groupService.addGuestPlayer(groupID: groupID, name: name.trimmingCharacters(in: .whitespaces))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
