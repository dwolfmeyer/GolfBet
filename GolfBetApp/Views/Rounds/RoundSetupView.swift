import SwiftUI
import GolfBetCore

struct RoundSetupView: View {
    let group: FriendGroup

    @EnvironmentObject private var authService: AuthService
    @StateObject private var roundService = RoundService()

    @State private var courseName = "My Course"
    @State private var holeCount = 18
    @State private var holes: [HoleInfo] = CourseInfo.defaultCourse(holeCount: 18).holes
    @State private var isEditingCard = false
    @State private var isPresentingCourseSearch = false
    @State private var playedAt = Date()

    // Players, kept as an ordered array (not a Set) so selection order can
    // double as rotation order for Wolf/Banker.
    @State private var orderedPlayerIDs: [String] = []
    @State private var handicaps: [String: Int] = [:]

    @State private var selectedGameTypes: Set<GameType> = []
    @State private var skinsDraft = SkinsDraft()
    @State private var nassauDraft = NassauDraft()
    @State private var wolfDraft = WolfDraft()
    @State private var bankerDraft = BankerDraft()
    @State private var vegasDraft = VegasDraft()
    @State private var bbbDraft = BBBDraft()

    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var createdRoundID: String?
    @State private var didCreateRound = false

    var body: some View {
        Form {
            courseSection
            playersSection
            gamesSection

            Section {
                Button {
                    Task { await startRound() }
                } label: {
                    if isSubmitting {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text("Start Round").frame(maxWidth: .infinity).bold()
                    }
                }
                .disabled(!canStart || isSubmitting)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red).font(.footnote)
                }
            }
        }
        .navigationTitle("New Round")
        .navigationDestination(isPresented: $didCreateRound) {
            RoundDetailView(groupID: group.id ?? "", roundID: createdRoundID ?? "")
        }
        .sheet(isPresented: $isPresentingCourseSearch) {
            CourseSearchSheet(courseName: $courseName, holes: $holes, holeCount: $holeCount)
        }
    }

    /// Only regenerates a placeholder scorecard when the *user* taps 9/18
    /// directly — setting `holeCount` any other way (e.g. importing a real
    /// course, which sets `holes` itself) must not clobber real data.
    private var holeCountBinding: Binding<Int> {
        Binding(
            get: { holeCount },
            set: { newValue in
                holeCount = newValue
                holes = CourseInfo.defaultCourse(holeCount: newValue).holes
            }
        )
    }

    // MARK: Course

    private var courseSection: some View {
        Section("Course") {
            Button {
                isPresentingCourseSearch = true
            } label: {
                Label("Import Real Course", systemImage: "magnifyingglass")
            }
            TextField("Course name", text: $courseName)
            DatePicker("Date", selection: $playedAt, displayedComponents: .date)
            Picker("Holes", selection: holeCountBinding) {
                Text("9").tag(9)
                Text("18").tag(18)
            }
            .pickerStyle(.segmented)
            DisclosureGroup("Edit Scorecard (par & handicap)", isExpanded: $isEditingCard) {
                ForEach(holes.indices, id: \.self) { index in
                    HStack {
                        Text("Hole \(holes[index].number)").frame(width: 70, alignment: .leading)
                        Stepper("Par \(holes[index].par)", value: $holes[index].par, in: 3...5)
                        Stepper("SI \(holes[index].strokeIndex)", value: $holes[index].strokeIndex, in: 1...holeCount)
                    }
                    .font(.caption)
                }
            }
        }
    }

    // MARK: Players

    private var playersSection: some View {
        Section("Players (\(orderedPlayerIDs.count))") {
            ForEach(group.memberUIDs, id: \.self) { uid in
                playerRow(id: uid, name: group.memberNames[uid] ?? "Member")
            }
            ForEach(group.guestPlayers) { guest in
                playerRow(id: guest.id, name: guest.name)
            }
            Text("Tap to select. First tap order sets the Wolf/Banker rotation.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func playerRow(id: String, name: String) -> some View {
        let isSelected = orderedPlayerIDs.contains(id)
        return Button {
            togglePlayer(id)
        } label: {
            HStack {
                Text(name)
                Spacer()
                if isSelected, let position = orderedPlayerIDs.firstIndex(of: id) {
                    Text("#\(position + 1)").foregroundStyle(.secondary).font(.caption)
                }
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? .green : .secondary)
                if isSelected {
                    Stepper("HC \(handicaps[id] ?? 0)", value: Binding(
                        get: { handicaps[id] ?? 0 },
                        set: { handicaps[id] = $0 }
                    ), in: 0...36)
                    .fixedSize()
                    .font(.caption)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func togglePlayer(_ id: String) {
        if let index = orderedPlayerIDs.firstIndex(of: id) {
            orderedPlayerIDs.remove(at: index)
        } else {
            orderedPlayerIDs.append(id)
            if handicaps[id] == nil { handicaps[id] = 0 }
        }
    }

    // MARK: Games

    private var gamesSection: some View {
        Section("Games") {
            ForEach(GameType.allCases) { type in
                Toggle(type.displayName, isOn: Binding(
                    get: { selectedGameTypes.contains(type) },
                    set: { isOn in
                        if isOn { selectedGameTypes.insert(type) } else { selectedGameTypes.remove(type) }
                    }
                ))
            }

            if selectedGameTypes.contains(.skins) {
                SkinsConfigView(draft: $skinsDraft)
            }
            if selectedGameTypes.contains(.nassau) {
                TeamGameConfigView(title: "Nassau", playerIDs: orderedPlayerIDs, nameFor: nameFor, teamA: $nassauDraft.teamA, teamB: $nassauDraft.teamB) {
                    NassauConfigView(draft: $nassauDraft)
                }
            }
            if selectedGameTypes.contains(.wolf) {
                if orderedPlayerIDs.count != 4 {
                    Text("Wolf needs exactly 4 players selected.").font(.caption).foregroundStyle(.orange)
                } else {
                    WolfConfigView(draft: $wolfDraft)
                }
            }
            if selectedGameTypes.contains(.banker) {
                if orderedPlayerIDs.count < 3 {
                    Text("Banker needs at least 3 players selected.").font(.caption).foregroundStyle(.orange)
                } else {
                    BankerConfigView(draft: $bankerDraft)
                }
            }
            if selectedGameTypes.contains(.vegas) {
                if orderedPlayerIDs.count != 4 {
                    Text("Vegas needs exactly 4 players selected.").font(.caption).foregroundStyle(.orange)
                } else {
                    TeamGameConfigView(title: "Vegas", playerIDs: orderedPlayerIDs, nameFor: nameFor, teamA: $vegasDraft.teamA, teamB: $vegasDraft.teamB) {
                        VegasConfigView(draft: $vegasDraft)
                    }
                }
            }
            if selectedGameTypes.contains(.bingoBangoBongo) {
                BBBConfigView(draft: $bbbDraft)
            }
        }
    }

    private func nameFor(_ id: String) -> String {
        group.displayName(for: id)
    }

    private var canStart: Bool {
        guard orderedPlayerIDs.count >= 2, !selectedGameTypes.isEmpty else { return false }
        if selectedGameTypes.contains(.wolf), orderedPlayerIDs.count != 4 { return false }
        if selectedGameTypes.contains(.vegas), orderedPlayerIDs.count != 4 { return false }
        if selectedGameTypes.contains(.banker), orderedPlayerIDs.count < 3 { return false }
        if selectedGameTypes.contains(.nassau), (nassauDraft.teamA.isEmpty || nassauDraft.teamB.isEmpty) { return false }
        if selectedGameTypes.contains(.vegas), (vegasDraft.teamA.count != 2 || vegasDraft.teamB.count != 2) { return false }
        return true
    }

    private func startRound() async {
        guard let uid = authService.uid, let groupID = group.id else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        errorMessage = nil

        let course = CourseInfo(name: courseName.isEmpty ? "Course" : courseName, holes: holes)
        let players = orderedPlayerIDs.map { RoundPlayer(id: $0, name: nameFor($0), courseHandicap: handicaps[$0] ?? 0) }

        var games: [GameInstance] = []
        if selectedGameTypes.contains(.skins) {
            games.append(GameInstance(skinsConfig: SkinsConfig(
                playerIDs: orderedPlayerIDs,
                betPerSkin: skinsDraft.betPerSkin,
                useNetScore: skinsDraft.useNetScore,
                carryOverOnTie: skinsDraft.carryOverOnTie
            )))
        }
        if selectedGameTypes.contains(.nassau) {
            games.append(GameInstance(nassauConfig: NassauConfig(
                teamA: Array(nassauDraft.teamA),
                teamB: Array(nassauDraft.teamB),
                frontBet: nassauDraft.frontBet,
                backBet: nassauDraft.backBet,
                totalBet: nassauDraft.totalBet,
                format: nassauDraft.format,
                useNetScore: nassauDraft.useNetScore
            )))
        }
        if selectedGameTypes.contains(.wolf), orderedPlayerIDs.count == 4 {
            games.append(GameInstance(wolfConfig: WolfConfig(
                playerOrder: orderedPlayerIDs,
                betPerHole: wolfDraft.betPerHole,
                loneWolfMultiplier: wolfDraft.loneWolfMultiplier,
                useNetScore: wolfDraft.useNetScore
            )))
        }
        if selectedGameTypes.contains(.banker), orderedPlayerIDs.count >= 3 {
            games.append(GameInstance(bankerConfig: BankerConfig(
                playerOrder: orderedPlayerIDs,
                minimumBet: bankerDraft.minimumBet,
                useNetScore: bankerDraft.useNetScore,
                autoDoubleOnBirdie: bankerDraft.autoDoubleOnBirdie
            )))
        }
        if selectedGameTypes.contains(.vegas), orderedPlayerIDs.count == 4 {
            games.append(GameInstance(vegasConfig: VegasConfig(
                teamA: Array(vegasDraft.teamA),
                teamB: Array(vegasDraft.teamB),
                pointValue: vegasDraft.pointValue,
                useNetScore: vegasDraft.useNetScore,
                useFlipRule: vegasDraft.useFlipRule
            )))
        }
        if selectedGameTypes.contains(.bingoBangoBongo) {
            games.append(GameInstance(bingoBangoBongoConfig: BingoBangoBongoConfig(
                playerIDs: orderedPlayerIDs,
                pointValue: bbbDraft.pointValue
            )))
        }

        do {
            let roundID = try await roundService.createRound(
                groupID: groupID,
                course: course,
                players: players,
                games: games,
                createdByUID: uid,
                playedAt: playedAt
            )
            createdRoundID = roundID
            didCreateRound = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Draft config types (UI-editable, converted to GolfBetCore configs at submit)

struct SkinsDraft {
    var betPerSkin: Double = 5
    var useNetScore = false
    var carryOverOnTie = true
}

struct NassauDraft {
    var teamA: Set<String> = []
    var teamB: Set<String> = []
    var frontBet: Double = 5
    var backBet: Double = 5
    var totalBet: Double = 5
    var format: NassauFormat = .matchPlay
    var useNetScore = true
}

struct WolfDraft {
    var betPerHole: Double = 2
    var loneWolfMultiplier: Double = 2
    var useNetScore = false
}

struct BankerDraft {
    /// Floor every hole's bet is clamped to. Actual bets — both the
    /// banker's per-hole max and each golfer's own price — are set live,
    /// hole by hole, from the scorecard rather than here.
    var minimumBet: Double = 1
    var useNetScore = false
    var autoDoubleOnBirdie = false
}

struct VegasDraft {
    var teamA: Set<String> = []
    var teamB: Set<String> = []
    var pointValue: Double = 1
    var useNetScore = true
    var useFlipRule = false
}

struct BBBDraft {
    var pointValue: Double = 1
}

// MARK: - Per-game config editors

private struct SkinsConfigView: View {
    @Binding var draft: SkinsDraft
    var body: some View {
        Group {
            CurrencyField("$ per skin", value: $draft.betPerSkin)
            Toggle("Use net score (handicap)", isOn: $draft.useNetScore)
            Toggle("Ties carry over", isOn: $draft.carryOverOnTie)
        }
    }
}

private struct NassauConfigView: View {
    @Binding var draft: NassauDraft
    var body: some View {
        Group {
            CurrencyField("Front 9 bet", value: $draft.frontBet)
            CurrencyField("Back 9 bet", value: $draft.backBet)
            CurrencyField("Total 18 bet", value: $draft.totalBet)
            Picker("Format", selection: $draft.format) {
                Text("Match Play").tag(NassauFormat.matchPlay)
                Text("Stroke Play").tag(NassauFormat.strokePlay)
            }
            Toggle("Use net score (handicap)", isOn: $draft.useNetScore)
        }
    }
}

private struct WolfConfigView: View {
    @Binding var draft: WolfDraft
    var body: some View {
        Group {
            CurrencyField("$ per hole", value: $draft.betPerHole)
            CurrencyField("Lone wolf multiplier", value: $draft.loneWolfMultiplier)
            Toggle("Use net score (handicap)", isOn: $draft.useNetScore)
        }
    }
}

private struct BankerConfigView: View {
    @Binding var draft: BankerDraft

    var body: some View {
        Group {
            CurrencyField("Minimum bet", value: $draft.minimumBet)
            Toggle("Use net score (handicap)", isOn: $draft.useNetScore)
            Toggle("Auto-double on birdie", isOn: $draft.autoDoubleOnBirdie)
            Text("The banker's max and each golfer's own price are set live, hole by hole, from the scorecard.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct VegasConfigView: View {
    @Binding var draft: VegasDraft
    var body: some View {
        Group {
            CurrencyField("$ per point", value: $draft.pointValue)
            Toggle("Use net score (handicap)", isOn: $draft.useNetScore)
            Toggle("Flip rule on blow-up holes", isOn: $draft.useFlipRule)
        }
    }
}

private struct BBBConfigView: View {
    @Binding var draft: BBBDraft
    var body: some View {
        CurrencyField("$ per point", value: $draft.pointValue)
    }
}

/// Lets the player pool for a game be split into Team A / Team B via a
/// per-player segmented picker, then shows that game's other settings.
private struct TeamGameConfigView<Config: View>: View {
    let title: String
    let playerIDs: [String]
    let nameFor: (String) -> String
    @Binding var teamA: Set<String>
    @Binding var teamB: Set<String>
    @ViewBuilder var config: () -> Config

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(title) Teams").font(.caption).foregroundStyle(.secondary)
            ForEach(playerIDs, id: \.self) { id in
                HStack {
                    Text(nameFor(id))
                    Spacer()
                    Picker("", selection: teamBinding(for: id)) {
                        Text("A").tag(1)
                        Text("B").tag(2)
                        Text("-").tag(0)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 140)
                }
            }
            config()
        }
    }

    private func teamBinding(for id: String) -> Binding<Int> {
        Binding(
            get: {
                if teamA.contains(id) { return 1 }
                if teamB.contains(id) { return 2 }
                return 0
            },
            set: { newValue in
                teamA.remove(id)
                teamB.remove(id)
                if newValue == 1 { teamA.insert(id) }
                if newValue == 2 { teamB.insert(id) }
            }
        )
    }
}

private struct CurrencyField: View {
    let title: String
    @Binding var value: Double

    init(_ title: String, value: Binding<Double>) {
        self.title = title
        self._value = value
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("", value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 70)
        }
    }
}
