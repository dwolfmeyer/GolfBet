import GolfBetCore

/// Returns `games` with the entry matching `updated.id` replaced. Used by
/// every per-hole game input card to write back a mutated config (a Wolf
/// partner pick, a Banker double, a BBB award, a Nassau press) as part of
/// the round's `games` array.
func updatedGames(_ games: [GameInstance], replacing updated: GameInstance) -> [GameInstance] {
    games.map { $0.id == updated.id ? updated : $0 }
}
