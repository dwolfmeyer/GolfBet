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

    var body: some View {
        HStack {
            Label("Banker: \(round.playerName(for: banker))", systemImage: "dollarsign.circle.fill")
            Spacer()
            Toggle(isOn: Binding(
                get: { config.doubledHoles.contains(hole) },
                set: { toggleDouble($0) }
            )) {
                Text("2x")
            }
            .toggleStyle(.button)
        }
        .cardBackground()
    }

    private func toggleDouble(_ isOn: Bool) {
        var newConfig = config
        if isOn { newConfig.doubledHoles.insert(hole) } else { newConfig.doubledHoles.remove(hole) }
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
