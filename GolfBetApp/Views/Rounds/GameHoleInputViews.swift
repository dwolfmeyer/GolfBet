import SwiftUI
import GolfBetCore

/// Dispatches to the right per-hole input card for a configured game.
/// Skins and Vegas need nothing beyond raw strokes, so they render nothing
/// here.
struct GameHoleInputView: View {
    let instance: GameInstance
    let hole: Int
    let round: RoundDocument
    let groupID: String
    let roundID: String
    @ObservedObject var roundService: RoundService

    var body: some View {
        switch instance.type {
        case .wolf:
            if let config = instance.wolfConfig, config.playerOrder.count == 4 {
                WolfHoleCard(config: config, instance: instance, hole: hole, round: round, groupID: groupID, roundID: roundID, roundService: roundService)
            }
        case .banker:
            if let config = instance.bankerConfig {
                BankerHoleCard(config: config, instance: instance, hole: hole, round: round, groupID: groupID, roundID: roundID, roundService: roundService)
            }
        case .bingoBangoBongo:
            if let config = instance.bingoBangoBongoConfig {
                BBBHoleCard(config: config, instance: instance, hole: hole, round: round, groupID: groupID, roundID: roundID, roundService: roundService)
            }
        case .nassau:
            if let config = instance.nassauConfig {
                NassauPressCard(config: config, instance: instance, hole: hole, round: round, groupID: groupID, roundID: roundID, roundService: roundService)
            }
        case .skins, .vegas:
            EmptyView()
        }
    }
}

private struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding()
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

private extension View {
    func cardBackground() -> some View { modifier(CardBackground()) }
}

struct WolfHoleCard: View {
    let config: WolfConfig
    let instance: GameInstance
    let hole: Int
    let round: RoundDocument
    let groupID: String
    let roundID: String
    @ObservedObject var roundService: RoundService

    private var wolf: String { config.playerOrder[(hole - 1) % 4] }
    private var others: [String] { config.playerOrder.filter { $0 != wolf } }
    private var hasDecision: Bool { config.decisions.contains { $0.hole == hole } }
    private var currentPartner: String? { config.decisions.first { $0.hole == hole }?.partnerID }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Wolf: \(round.playerName(for: wolf))", systemImage: "pawprint.fill").font(.headline)
            Picker("Partner", selection: Binding(
                get: { hasDecision ? (currentPartner ?? "lone") : "undecided" },
                set: { newValue in setPartner(newValue == "lone" ? nil : newValue) }
            )) {
                if !hasDecision {
                    Text("Choose…").tag("undecided")
                }
                Text("Lone Wolf").tag("lone")
                ForEach(others, id: \.self) { id in
                    Text(round.playerName(for: id)).tag(id)
                }
            }
            .pickerStyle(.menu)
        }
        .cardBackground()
    }

    private func setPartner(_ partnerID: String?) {
        var newConfig = config
        newConfig.decisions.removeAll { $0.hole == hole }
        newConfig.decisions.append(WolfHoleDecision(hole: hole, partnerID: partnerID))
        var updated = instance
        updated.wolfConfig = newConfig
        Task {
            try? await roundService.updateGames(groupID: groupID, roundID: roundID, games: updatedGames(round.games, replacing: updated))
        }
    }
}

struct BankerHoleCard: View {
    let config: BankerConfig
    let instance: GameInstance
    let hole: Int
    let round: RoundDocument
    let groupID: String
    let roundID: String
    @ObservedObject var roundService: RoundService

    private var banker: String { config.playerOrder[(hole - 1) % config.playerOrder.count] }
    private var opponents: [String] { config.playerOrder.filter { $0 != banker } }

    /// Amounts as actually computed by the engine (reflects presses, a
    /// birdie auto-double, and the banker's cap) once the hole's scores
    /// are in; falls back to the opponent's plain price before that.
    private var computedAmounts: [String: Double] {
        let outcomes = BankerEngine.compute(context: round.roundContext, config: config)
            .holeResults.first { $0.hole == hole }?.outcomes ?? []
        return Dictionary(uniqueKeysWithValues: outcomes.map { ($0.opponentID, $0.amount) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Banker: \(round.playerName(for: banker))", systemImage: "dollarsign.circle.fill")
                .font(.headline)
            ForEach(opponents, id: \.self) { opponent in
                opponentRow(opponent)
                if opponent != opponents.last {
                    Divider()
                }
            }
        }
        .cardBackground()
    }

    private func opponentRow(_ opponent: String) -> some View {
        let press = config.presses.first { $0.hole == hole && $0.opponentID == opponent }
        let amount = computedAmounts[opponent] ?? config.price(for: opponent)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(round.playerName(for: opponent))
                Spacer()
                Text(amount, format: .currency(code: "USD")).font(.subheadline.bold())
            }
            HStack(spacing: 8) {
                Toggle("Golfer Press", isOn: Binding(
                    get: { press?.golferPressed ?? false },
                    set: { _ in togglePress(opponent: opponent, golfer: true) }
                ))
                .toggleStyle(.button)
                .font(.caption)

                Toggle("Banker Press", isOn: Binding(
                    get: { press?.bankerPressed ?? false },
                    set: { _ in togglePress(opponent: opponent, golfer: false) }
                ))
                .toggleStyle(.button)
                .font(.caption)
            }
        }
    }

    private func togglePress(opponent: String, golfer: Bool) {
        var newConfig = config
        if let idx = newConfig.presses.firstIndex(where: { $0.hole == hole && $0.opponentID == opponent }) {
            if golfer { newConfig.presses[idx].golferPressed.toggle() } else { newConfig.presses[idx].bankerPressed.toggle() }
        } else {
            var press = BankerPress(hole: hole, opponentID: opponent)
            if golfer { press.golferPressed = true } else { press.bankerPressed = true }
            newConfig.presses.append(press)
        }
        var updated = instance
        updated.bankerConfig = newConfig
        Task {
            try? await roundService.updateGames(groupID: groupID, roundID: roundID, games: updatedGames(round.games, replacing: updated))
        }
    }
}

struct BBBHoleCard: View {
    let config: BingoBangoBongoConfig
    let instance: GameInstance
    let hole: Int
    let round: RoundDocument
    let groupID: String
    let roundID: String
    @ObservedObject var roundService: RoundService

    private var awards: BingoBangoBongoHoleAwards {
        config.awards.first { $0.hole == hole } ?? BingoBangoBongoHoleAwards(hole: hole)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bingo Bango Bongo").font(.headline)
            categoryPicker("Bingo (first on green)", selection: awards.bingoPlayerID) { setAward(\.bingoPlayerID, $0) }
            categoryPicker("Bango (closest once all on)", selection: awards.bangoPlayerID) { setAward(\.bangoPlayerID, $0) }
            categoryPicker("Bongo (first in the hole)", selection: awards.bongoPlayerID) { setAward(\.bongoPlayerID, $0) }
        }
        .cardBackground()
    }

    private func categoryPicker(_ title: String, selection: String?, onSelect: @escaping (String?) -> Void) -> some View {
        Picker(title, selection: Binding(
            get: { selection ?? "none" },
            set: { onSelect($0 == "none" ? nil : $0) }
        )) {
            Text("—").tag("none")
            ForEach(config.playerIDs, id: \.self) { id in
                Text(round.playerName(for: id)).tag(id)
            }
        }
        .font(.subheadline)
    }

    private func setAward(_ keyPath: WritableKeyPath<BingoBangoBongoHoleAwards, String?>, _ value: String?) {
        var newAwards = awards
        newAwards[keyPath: keyPath] = value
        var newConfig = config
        newConfig.awards.removeAll { $0.hole == hole }
        newConfig.awards.append(newAwards)
        var updated = instance
        updated.bingoBangoBongoConfig = newConfig
        Task {
            try? await roundService.updateGames(groupID: groupID, roundID: roundID, games: updatedGames(round.games, replacing: updated))
        }
    }
}

struct NassauPressCard: View {
    let config: NassauConfig
    let instance: GameInstance
    let hole: Int
    let round: RoundDocument
    let groupID: String
    let roundID: String
    @ObservedObject var roundService: RoundService

    @State private var amount: Double = 5

    private var alreadyPressed: Bool { config.presses.contains { $0.startHole == hole } }

    var body: some View {
        HStack {
            Label("Nassau Press", systemImage: "plus.circle")
            Spacer()
            if alreadyPressed {
                Text("Started here").font(.caption).foregroundStyle(.secondary)
            } else {
                TextField("$", value: $amount, format: .number)
                    .keyboardType(.decimalPad)
                    .frame(width: 44)
                    .textFieldStyle(.roundedBorder)
                Button("Press") { addPress() }
                    .buttonStyle(.bordered)
            }
        }
        .cardBackground()
    }

    private func addPress() {
        var newConfig = config
        newConfig.presses.append(NassauPress(startHole: hole, amount: amount))
        var updated = instance
        updated.nassauConfig = newConfig
        Task {
            try? await roundService.updateGames(groupID: groupID, roundID: roundID, games: updatedGames(round.games, replacing: updated))
        }
    }
}
