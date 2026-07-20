import Foundation

/// A player's net dollar result from a single game. Positive means they
/// won money, negative means they owe it. Every engine's payouts sum to
/// (approximately) zero across all players.
public struct PlayerMoneyResult: Codable, Hashable, Sendable {
    public var playerID: String
    public var amount: Double

    public init(playerID: String, amount: Double) {
        self.playerID = playerID
        self.amount = amount
    }
}

/// Rounds to the nearest cent to avoid floating point noise like
/// 4.999999999999999 showing up in the UI.
public func roundedCents(_ value: Double) -> Double {
    (value * 100).rounded() / 100
}
