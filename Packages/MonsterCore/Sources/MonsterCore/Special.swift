import Foundation

/// Moves Coach Vera teaches. A monster knows one at a time, and it uses 2 energy.
public enum Special: String, Codable, CaseIterable, Sendable {
    case lullaby, drain, doubleEcho, thunderclap

    public static let energy = 2
    public static let price = 150

    public var name: String {
        switch self {
        case .lullaby: return "Lullaby"
        case .drain: return "Drain"
        case .doubleEcho: return "Double Echo"
        case .thunderclap: return "Thunderclap"
        }
    }

    public var about: String {
        switch self {
        case .lullaby: return "A soft hit, and the other monster falls asleep and misses its turn."
        case .drain: return "A good hit, and you get back half of the damage as health."
        case .doubleEcho: return "Hits, and then the echo hits too."
        case .thunderclap: return "A hit that can't be blocked, and it takes away all the other monster's energy."
        }
    }

    var power: Double {
        switch self {
        case .lullaby: return 7
        case .drain: return 14
        case .doubleEcho: return 10
        case .thunderclap: return 15
        }
    }
}
