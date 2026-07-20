import Foundation

/// One configured game within a round. Exactly one of the `*Config`
/// properties is populated, matching `type`. Modeled this way (rather than
/// a Swift enum with associated values) so it round-trips cleanly through
/// Firestore's Codable support as a plain document.
public struct GameInstance: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var type: GameType
    public var skinsConfig: SkinsConfig?
    public var nassauConfig: NassauConfig?
    public var wolfConfig: WolfConfig?
    public var bankerConfig: BankerConfig?
    public var vegasConfig: VegasConfig?
    public var bingoBangoBongoConfig: BingoBangoBongoConfig?

    public init(id: String = UUID().uuidString, skinsConfig: SkinsConfig) {
        self.id = id
        self.type = .skins
        self.skinsConfig = skinsConfig
    }

    public init(id: String = UUID().uuidString, nassauConfig: NassauConfig) {
        self.id = id
        self.type = .nassau
        self.nassauConfig = nassauConfig
    }

    public init(id: String = UUID().uuidString, wolfConfig: WolfConfig) {
        self.id = id
        self.type = .wolf
        self.wolfConfig = wolfConfig
    }

    public init(id: String = UUID().uuidString, bankerConfig: BankerConfig) {
        self.id = id
        self.type = .banker
        self.bankerConfig = bankerConfig
    }

    public init(id: String = UUID().uuidString, vegasConfig: VegasConfig) {
        self.id = id
        self.type = .vegas
        self.vegasConfig = vegasConfig
    }

    public init(id: String = UUID().uuidString, bingoBangoBongoConfig: BingoBangoBongoConfig) {
        self.id = id
        self.type = .bingoBangoBongo
        self.bingoBangoBongoConfig = bingoBangoBongoConfig
    }
}

/// Single entry point the app layer uses to turn a configured game plus
/// the current scorecard into dollar payouts, without needing to know
/// which concrete engine backs each game type.
public enum GameEngineRouter {
    public static func payouts(for instance: GameInstance, context: RoundContext) -> [PlayerMoneyResult] {
        switch instance.type {
        case .skins:
            guard let config = instance.skinsConfig else { return [] }
            return SkinsEngine.compute(context: context, config: config).payouts
        case .nassau:
            guard let config = instance.nassauConfig else { return [] }
            return NassauEngine.compute(context: context, config: config).payouts
        case .wolf:
            guard let config = instance.wolfConfig else { return [] }
            return WolfEngine.compute(context: context, config: config).payouts
        case .banker:
            guard let config = instance.bankerConfig else { return [] }
            return BankerEngine.compute(context: context, config: config).payouts
        case .vegas:
            guard let config = instance.vegasConfig else { return [] }
            return VegasEngine.compute(context: context, config: config).payouts
        case .bingoBangoBongo:
            guard let config = instance.bingoBangoBongoConfig else { return [] }
            return BingoBangoBongoEngine.compute(config: config).payouts
        }
    }

    /// Convenience for the settlement screen: nets every game instance's
    /// payouts and reduces to the minimal set of who-pays-whom transactions.
    public static func settleRound(games: [GameInstance], context: RoundContext) -> (net: [String: Double], transactions: [Transaction]) {
        let allPayouts = games.map { payouts(for: $0, context: context) }
        let net = SettlementCalculator.netAmounts(gamePayouts: allPayouts)
        let transactions = SettlementCalculator.minimalTransactions(net: net)
        return (net, transactions)
    }
}
