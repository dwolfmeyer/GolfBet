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
    private var holeStrokeIndex: Int? { round.holes.first { $0.number == hole }?.strokeIndex }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Banker: \(round.playerName(for: banker))", systemImage: "dollarsign.circle.fill")
                    .font(.headline)
                Spacer()
                HStack(spacing: 4) {
                    Text("Max").font(.caption).foregroundStyle(.secondary)
                    TextField("0", value: maxBetBinding(), format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 40)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                }
            }
            ForEach(opponents, id: \.self) { opponent in
                opponentRow(opponent)
            }
        }
        .cardBackground()
    }

    /// One quick-update line per opponent: name (+ a pop dot if either
    /// player gets a match-play stroke here), their editable bet for this
    /// hole, and a press button that cycles none -> golfer press (2x) ->
    /// both pressed (4x) -> none.
    private func opponentRow(_ opponent: String) -> some View {
        let press = config.presses.first { $0.hole == hole && $0.opponentID == opponent }
        let state = pressState(press)
        return HStack(spacing: 8) {
            strokeBadge(for: opponent)
            Text(round.playerName(for: opponent))
                .lineLimit(1)
            Spacer()
            TextField("", value: betBinding(for: opponent), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 46)
                .textFieldStyle(.roundedBorder)
            Button(state.label) { cyclePress(opponent: opponent) }
                .buttonStyle(.bordered)
                .tint(state.tint)
                .font(.caption)
        }
    }

    @ViewBuilder
    private func strokeBadge(for opponent: String) -> some View {
        if config.useNetScore, let strokeIndex = holeStrokeIndex,
           let bankerPlayer = round.players.first(where: { $0.id == banker }),
           let opponentPlayer = round.players.first(where: { $0.id == opponent }),
           let advantage = BankerEngine.strokeAdvantage(banker: bankerPlayer, opponent: opponentPlayer, holeStrokeIndex: strokeIndex) {
            if advantage == opponent {
                Circle().fill(.pink).frame(width: 7, height: 7)
            } else {
                Text("B+1").font(.caption2.bold()).foregroundStyle(.pink)
            }
        }
    }

    private enum PressState {
        case none, golfer, both

        var label: String {
            switch self {
            case .none: return "Press"
            case .golfer: return "2x"
            case .both: return "4x"
            }
        }
        var tint: Color {
            switch self {
            case .none: return .secondary
            case .golfer: return .orange
            case .both: return .red
            }
        }
    }

    private func pressState(_ press: BankerPress?) -> PressState {
        guard let press else { return .none }
        if press.golferPressed && press.bankerPressed { return .both }
        if press.golferPressed || press.bankerPressed { return .golfer }
        return .none
    }

    private func maxBetBinding() -> Binding<Double> {
        Binding(
            get: { config.maxBet(hole: hole) ?? 0 },
            set: { newValue in
                var newConfig = config
                if newValue > 0 {
                    newConfig.holeMaxBets[BankerConfig.holeMaxKey(hole: hole)] = newValue
                } else {
                    newConfig.holeMaxBets.removeValue(forKey: BankerConfig.holeMaxKey(hole: hole))
                }
                push(newConfig)
            }
        )
    }

    private func betBinding(for opponent: String) -> Binding<Double> {
        Binding(
            get: { config.price(hole: hole, playerID: opponent) },
            set: { newValue in
                var newConfig = config
                newConfig.holeBets[BankerConfig.holeBetKey(hole: hole, playerID: opponent)] = newValue
                push(newConfig)
            }
        )
    }

    private func cyclePress(opponent: String) {
        var newConfig = config
        if let idx = newConfig.presses.firstIndex(where: { $0.hole == hole && $0.opponentID == opponent }) {
            switch pressState(newConfig.presses[idx]) {
            case .none:
                newConfig.presses[idx].golferPressed = true
            case .golfer:
                newConfig.presses[idx].bankerPressed = true
            case .both:
                newConfig.presses.remove(at: idx)
            }
        } else {
            newConfig.presses.append(BankerPress(hole: hole, opponentID: opponent, golferPressed: true))
        }
        push(newConfig)
    }

    private func push(_ newConfig: BankerConfig) {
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
