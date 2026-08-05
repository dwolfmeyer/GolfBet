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

    /// Who banks each hole that can currently be determined — hole 1 is
    /// whoever was picked, later holes are whoever won the previous hole
    /// outright. `nil` for a hole whose previous hole isn't fully scored
    /// yet, so there's nothing to determine it from.
    private var banker: String? {
        BankerEngine.bankerSequence(context: round.roundContext, config: config)[hole]
    }
    private var holeStrokeIndex: Int? { round.holes.first { $0.number == hole }?.strokeIndex }

    private func opponents(for banker: String) -> [String] {
        config.playerOrder.filter { $0 != banker }
    }

    /// Is every opponent's match on this hole currently banker-pressed?
    /// The banker press is a single action against the whole field, so it
    /// reads (and sets) as one on/off state across every match at once,
    /// rather than per opponent like the golfer's own press.
    private func isBankerPressed(banker: String) -> Bool {
        let opps = opponents(for: banker)
        return !opps.isEmpty && opps.allSatisfy { opponent in
            config.presses.first { $0.hole == hole && $0.opponentID == opponent }?.bankerPressed ?? false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let banker {
                ForEach(opponents(for: banker), id: \.self) { opponent in
                    opponentRow(opponent, banker: banker)
                }
            }
        }
        .cardBackground()
    }

    @ViewBuilder
    private var header: some View {
        HStack(spacing: 8) {
            if hole == 1 {
                Picker("Banker", selection: firstHoleBankerBinding()) {
                    ForEach(config.playerOrder, id: \.self) { pid in
                        Text(round.playerName(for: pid)).tag(pid)
                    }
                }
                .pickerStyle(.menu)
                .font(.headline)
            } else if let banker {
                Label("Banker: \(round.playerName(for: banker))", systemImage: "dollarsign.circle.fill")
                    .font(.headline)
            } else {
                Text("Banker: not determined yet — finish hole \(hole - 1) first")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let banker {
                Button("Banker Press") { toggleBankerPress(banker: banker) }
                    .buttonStyle(.bordered)
                    .tint(isBankerPressed(banker: banker) ? .red : .secondary)
                    .font(.caption)
                HStack(spacing: 4) {
                    Text("Max").font(.caption).foregroundStyle(.secondary)
                    TextField("0", value: maxBetBinding(), format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 50)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                }
            }
        }
    }

    /// One quick-update line per opponent: name (+ a pop indicator if
    /// either player gets a match-play stroke here), their editable bet
    /// for this hole, and a press button for just their own match — the
    /// banker's press (which doubles everyone at once) lives in the
    /// header above instead.
    private func opponentRow(_ opponent: String, banker: String) -> some View {
        let golferPressed = config.presses.first { $0.hole == hole && $0.opponentID == opponent }?.golferPressed ?? false
        return HStack(spacing: 8) {
            strokeBadge(banker: banker, opponent: opponent)
            Text(round.playerName(for: opponent))
                .lineLimit(1)
            Spacer()
            TextField("", value: betBinding(for: opponent), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 50)
                .textFieldStyle(.roundedBorder)
            Button("Press") { toggleGolferPress(opponent: opponent) }
                .buttonStyle(.bordered)
                .tint(golferPressed ? .orange : .secondary)
                .font(.caption)
        }
    }

    @ViewBuilder
    private func strokeBadge(banker: String, opponent: String) -> some View {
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

    private func firstHoleBankerBinding() -> Binding<String> {
        Binding(
            get: { config.firstHoleBankerID ?? config.playerOrder.first ?? "" },
            set: { newValue in
                var newConfig = config
                newConfig.firstHoleBankerID = newValue
                push(newConfig)
            }
        )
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

    private func pressIndex(_ newConfig: inout BankerConfig, opponent: String) -> Int {
        if let idx = newConfig.presses.firstIndex(where: { $0.hole == hole && $0.opponentID == opponent }) {
            return idx
        }
        newConfig.presses.append(BankerPress(hole: hole, opponentID: opponent))
        return newConfig.presses.count - 1
    }

    private func toggleGolferPress(opponent: String) {
        var newConfig = config
        let idx = pressIndex(&newConfig, opponent: opponent)
        newConfig.presses[idx].golferPressed.toggle()
        push(newConfig)
    }

    /// Doubles (or un-doubles) every opponent's match on this hole at once.
    private func toggleBankerPress(banker: String) {
        var newConfig = config
        let turningOn = !isBankerPressed(banker: banker)
        for opponent in opponents(for: banker) {
            let idx = pressIndex(&newConfig, opponent: opponent)
            newConfig.presses[idx].bankerPressed = turningOn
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
