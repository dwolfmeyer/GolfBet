import SwiftUI
import GolfBetCore

struct ScorecardView: View {
    let groupID: String
    let roundID: String
    let round: RoundDocument
    @ObservedObject var roundService: RoundService

    @State private var currentHole = 1

    private var holeInfo: HoleInfo? { round.holes.first { $0.number == currentHole } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                holeHeader

                VStack(spacing: 4) {
                    ForEach(round.players) { player in
                        StrokeEntryRow(
                            playerName: player.name,
                            par: holeInfo?.par ?? 4,
                            value: round.strokes[RoundDocument.strokeKey(playerID: player.id, hole: currentHole)],
                            onChange: { newValue in
                                Task {
                                    try? await roundService.setStroke(
                                        groupID: groupID,
                                        roundID: roundID,
                                        playerID: player.id,
                                        hole: currentHole,
                                        strokes: newValue
                                    )
                                }
                            }
                        )
                        if player.id != round.players.last?.id {
                            Divider()
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)

                ForEach(round.games) { instance in
                    GameHoleInputView(
                        instance: instance,
                        hole: currentHole,
                        round: round,
                        groupID: groupID,
                        roundID: roundID,
                        roundService: roundService
                    )
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
        }
    }

    private var holeHeader: some View {
        HStack {
            Button {
                if currentHole > 1 { currentHole -= 1 }
            } label: {
                Image(systemName: "chevron.left.circle.fill").font(.title)
            }
            .disabled(currentHole <= 1)

            Spacer()

            VStack {
                Text("Hole \(currentHole)").font(.title2.bold())
                if let holeInfo {
                    Text("Par \(holeInfo.par) · Handicap \(holeInfo.strokeIndex)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                if currentHole < round.holes.count { currentHole += 1 }
            } label: {
                Image(systemName: "chevron.right.circle.fill").font(.title)
            }
            .disabled(currentHole >= round.holes.count)
        }
        .padding(.horizontal)
    }
}

struct StrokeEntryRow: View {
    let playerName: String
    let par: Int
    let value: Int?
    let onChange: (Int?) -> Void

    var body: some View {
        HStack {
            Text(playerName)
                .lineLimit(1)
            Spacer()
            if let value {
                Button {
                    onChange(max(value - 1, 1))
                } label: {
                    Image(systemName: "minus.circle.fill").font(.title3)
                }
                .buttonStyle(.plain)

                Text("\(value)")
                    .font(.title3.bold())
                    .frame(width: 30)

                Button {
                    onChange(value + 1)
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title3)
                }
                .buttonStyle(.plain)
            } else {
                Button("Enter") {
                    onChange(par)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
    }
}
