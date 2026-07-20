import Foundation

public enum GameType: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case skins
    case nassau
    case wolf
    case banker
    case vegas
    case bingoBangoBongo

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .skins: return "Skins"
        case .nassau: return "Nassau"
        case .wolf: return "Wolf"
        case .banker: return "Banker"
        case .vegas: return "Vegas"
        case .bingoBangoBongo: return "Bingo Bango Bongo"
        }
    }

    /// Exact player count required, if the game has a fixed format.
    public var requiredPlayerCount: Int? {
        switch self {
        case .wolf: return 4
        case .vegas: return 4
        default: return nil
        }
    }

    public var minimumPlayerCount: Int {
        switch self {
        case .skins, .bingoBangoBongo: return 2
        case .nassau: return 2
        case .banker: return 3
        case .wolf, .vegas: return 4
        }
    }
}
