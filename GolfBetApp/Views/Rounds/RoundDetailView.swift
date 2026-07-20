import SwiftUI

/// Container for an in-progress or completed round: live scorecard entry,
/// running per-game leaderboard, and the final money settlement — all
/// backed by the same live Firestore listener so every player's device
/// stays in sync as scores are entered.
struct RoundDetailView: View {
    let groupID: String
    let roundID: String

    @StateObject private var roundService = RoundService()
    @State private var selectedTab: Tab = .scorecard

    enum Tab: Hashable {
        case scorecard
        case leaderboard
        case settlement
    }

    var body: some View {
        Group {
            if let round = roundService.round {
                VStack(spacing: 0) {
                    Picker("View", selection: $selectedTab) {
                        Text("Scorecard").tag(Tab.scorecard)
                        Text("Leaderboard").tag(Tab.leaderboard)
                        Text("Settle Up").tag(Tab.settlement)
                    }
                    .pickerStyle(.segmented)
                    .padding()

                    switch selectedTab {
                    case .scorecard:
                        ScorecardView(groupID: groupID, roundID: roundID, round: round, roundService: roundService)
                    case .leaderboard:
                        LeaderboardView(round: round)
                    case .settlement:
                        SettlementView(groupID: groupID, roundID: roundID, round: round, roundService: roundService)
                    }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(roundService.round?.courseName ?? "Round")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            roundService.startListening(groupID: groupID, roundID: roundID)
        }
        .onDisappear {
            roundService.stopListening()
        }
    }
}
