import SwiftUI
import GolfBetCore

struct SettlementView: View {
    let groupID: String
    let roundID: String
    let round: RoundDocument
    @ObservedObject var roundService: RoundService

    @State private var isUpdatingComplete = false

    private var outcome: (net: [String: Double], transactions: [Transaction]) {
        GameEngineRouter.settleRound(games: round.games, context: round.roundContext)
    }

    private var summaryText: String {
        var lines = ["GolfBet — \(round.courseName)"]
        for player in round.players.sorted(by: { (outcome.net[$0.id] ?? 0) > (outcome.net[$1.id] ?? 0) }) {
            let amount = outcome.net[player.id] ?? 0
            lines.append("\(player.name): \(amount >= 0 ? "+" : "")\(String(format: "%.2f", amount))")
        }
        lines.append("")
        for tx in outcome.transactions {
            lines.append("\(round.playerName(for: tx.fromPlayerID)) pays \(round.playerName(for: tx.toPlayerID)) \(String(format: "%.2f", tx.amount))")
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        List {
            Section("Net Result") {
                ForEach(round.players.sorted { (outcome.net[$0.id] ?? 0) > (outcome.net[$1.id] ?? 0) }) { player in
                    HStack {
                        Text(player.name)
                        Spacer()
                        Text(outcome.net[player.id] ?? 0, format: .currency(code: "USD"))
                            .fontWeight(.semibold)
                            .foregroundStyle((outcome.net[player.id] ?? 0) > 0 ? .green : ((outcome.net[player.id] ?? 0) < 0 ? .red : .secondary))
                    }
                }
            }

            Section("Who Pays Whom") {
                if outcome.transactions.isEmpty {
                    Text("Everyone's settled up.").foregroundStyle(.secondary)
                } else {
                    ForEach(outcome.transactions) { tx in
                        HStack {
                            Text(round.playerName(for: tx.fromPlayerID))
                            Image(systemName: "arrow.right")
                                .foregroundStyle(.secondary)
                            Text(round.playerName(for: tx.toPlayerID))
                            Spacer()
                            Text(tx.amount, format: .currency(code: "USD")).fontWeight(.semibold)
                        }
                    }
                }
            }

            Section {
                ShareLink(item: summaryText) {
                    Label("Share Summary", systemImage: "square.and.arrow.up")
                }
                Button {
                    Task { await toggleComplete() }
                } label: {
                    if isUpdatingComplete {
                        ProgressView()
                    } else {
                        Label(round.isComplete ? "Reopen Round" : "Mark Round Complete", systemImage: round.isComplete ? "arrow.uturn.backward" : "checkmark.circle")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func toggleComplete() async {
        isUpdatingComplete = true
        defer { isUpdatingComplete = false }
        try? await roundService.markComplete(groupID: groupID, roundID: roundID, isComplete: !round.isComplete)
    }
}
