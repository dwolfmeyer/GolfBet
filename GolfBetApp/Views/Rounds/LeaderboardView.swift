import SwiftUI
import GolfBetCore

/// Running results for every configured game, recomputed live from
/// whatever strokes have been entered so far via the same pure engines
/// used for the final settlement.
struct LeaderboardView: View {
    let round: RoundDocument

    private var context: RoundContext { round.roundContext }

    var body: some View {
        List {
            if round.games.isEmpty {
                Text("No games configured for this round.")
                    .foregroundStyle(.secondary)
            }
            ForEach(round.games) { instance in
                Section(instance.type.displayName) {
                    GameLeaderboardSection(instance: instance, round: round, context: context)
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

private struct GameLeaderboardSection: View {
    let instance: GameInstance
    let round: RoundDocument
    let context: RoundContext

    var body: some View {
        switch instance.type {
        case .skins:
            if let config = instance.skinsConfig {
                let result = SkinsEngine.compute(context: context, config: config)
                PayoutRows(payouts: result.payouts, round: round)
                Text(skinsSummary(config: config, result: result))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .nassau:
            if let config = instance.nassauConfig {
                let result = NassauEngine.compute(context: context, config: config)
                PayoutRows(payouts: result.payouts, round: round)
                ForEach(result.segments) { segment in
                    HStack {
                        Text(segment.label).font(.caption)
                        Spacer()
                        segmentStatus(segment)
                    }
                }
            }
        case .wolf:
            if let config = instance.wolfConfig, config.playerOrder.count == 4 {
                let result = WolfEngine.compute(context: context, config: config)
                PayoutRows(payouts: result.payouts, round: round)
            } else {
                Text("Wolf needs exactly 4 players.").font(.caption).foregroundStyle(.orange)
            }
        case .banker:
            if let config = instance.bankerConfig {
                let result = BankerEngine.compute(context: context, config: config)
                PayoutRows(payouts: result.payouts, round: round)
            }
        case .vegas:
            if let config = instance.vegasConfig, config.teamA.count == 2, config.teamB.count == 2 {
                let result = VegasEngine.compute(context: context, config: config)
                PayoutRows(payouts: result.payouts, round: round)
            } else {
                Text("Vegas needs 2 players per team.").font(.caption).foregroundStyle(.orange)
            }
        case .bingoBangoBongo:
            if let config = instance.bingoBangoBongoConfig {
                let result = BingoBangoBongoEngine.compute(config: config)
                PayoutRows(payouts: result.payouts, round: round)
                Text(bbbSummary(config: config, result: result))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func skinsSummary(config: SkinsConfig, result: SkinsResult) -> String {
        "Skins won: " + config.playerIDs
            .map { "\(round.playerName(for: $0)) \(result.skinsWonCount[$0] ?? 0)" }
            .joined(separator: ", ")
    }

    private func bbbSummary(config: BingoBangoBongoConfig, result: BingoBangoBongoResult) -> String {
        "Points: " + config.playerIDs
            .map { "\(round.playerName(for: $0)) \(result.pointsByPlayer[$0] ?? 0)" }
            .joined(separator: ", ")
    }

    private func segmentStatus(_ segment: NassauSegmentResult) -> some View {
        Text(segmentStatusText(segment))
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func segmentStatusText(_ segment: NassauSegmentResult) -> String {
        guard segment.isComplete else { return "In progress" }
        let amount = segment.amount.formatted(.currency(code: "USD"))
        switch segment.winner {
        case .teamA: return "Team A +\(amount)"
        case .teamB: return "Team B +\(amount)"
        case .push, .none: return "Push"
        }
    }
}

private struct PayoutRows: View {
    let payouts: [PlayerMoneyResult]
    let round: RoundDocument

    var body: some View {
        ForEach(payouts.sorted { $0.amount > $1.amount }, id: \.playerID) { payout in
            HStack {
                Text(round.playerName(for: payout.playerID))
                Spacer()
                Text(payout.amount, format: .currency(code: "USD"))
                    .foregroundStyle(payout.amount > 0 ? .green : (payout.amount < 0 ? .red : .secondary))
                    .fontWeight(.medium)
            }
        }
    }
}
