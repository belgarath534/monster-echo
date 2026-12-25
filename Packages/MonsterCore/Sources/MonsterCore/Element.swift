import Foundation

public enum Element: String, Codable, CaseIterable, Sendable {
    case fire, water, plant

    /// Water beats fire, fire beats plant, plant beats water.
    public var beats: Element {
        switch self {
        case .fire: return .plant
        case .water: return .fire
        case .plant: return .water
        }
    }

    public func multiplier(against other: Element) -> Double {
        if beats == other { return 1.15 }
        if other.beats == self { return 0.88 }
        return 1
    }

    public var powerMoveName: String {
        switch self {
        case .fire: return "Fireball"
        case .water: return "Water Blast"
        case .plant: return "Vine Whip"
        }
    }
}

/// The kinds of monster. The name is also the name of its cry: cry_thornling.wav.
public enum Species: String, Codable, CaseIterable, Sendable {
    case thornling, barkhound, sparkit, drizzlit
    case brinkle, voltgill, reedsnapper, mistwraith
    case cindermaw, slagback, cavecap, ashwing
    case steamhorn, bogmaw, blazebloom

    public enum Need: Sendable { case night, rain }

    public var name: String { rawValue.capitalized }

    public var element: Element {
        switch self {
        case .sparkit, .cindermaw, .slagback, .ashwing, .steamhorn: return .fire
        case .drizzlit, .brinkle, .voltgill, .mistwraith, .bogmaw: return .water
        case .thornling, .barkhound, .reedsnapper, .cavecap, .blazebloom: return .plant
        }
    }

    /// Where it lives. Hybrids only come from breeding, or from deep in the dungeon.
    public var home: Place? {
        switch self {
        case .thornling, .barkhound, .sparkit, .drizzlit: return .woods
        case .brinkle, .voltgill, .reedsnapper, .mistwraith: return .lake
        case .cindermaw, .slagback, .cavecap, .ashwing: return .caves
        case .steamhorn, .bogmaw, .blazebloom: return nil
        }
    }

    public var isHybrid: Bool { home == nil }

    /// Only comes out at night or in the rain.
    public var needs: Need? {
        switch self {
        case .drizzlit: return .rain
        case .mistwraith, .ashwing: return .night
        default: return nil
        }
    }

    public var about: String {
        switch self {
        case .thornling: return "A creaky little bramble that never stops asking questions."
        case .barkhound: return "A big dog made of wood. Its howl carries for miles."
        case .sparkit: return "A fox with a burning tail and a worse temper."
        case .drizzlit: return "Sings in the rain, and only in the rain."
        case .brinkle: return "Mostly bubbles. The rest is attitude."
        case .voltgill: return "An electric fish. Don't pet it."
        case .reedsnapper: return "You'll hear its jaw before you hear anything else."
        case .mistwraith: return "It drifts over the lake at night, looking for someone."
        case .cindermaw: return "Its roar is hot enough to feel."
        case .slagback: return "Older than the caves. Slower, too."
        case .cavecap: return "A fat mushroom that burps when it's angry."
        case .ashwing: return "A giant bat. At night the caves belong to it."
        case .steamhorn: return "Fire and water that somehow got along."
        case .bogmaw: return "Water and plant. Smells like it sounds."
        case .blazebloom: return "Fire and plant. It should have burned up. It didn't."
        }
    }

    /// The one that hatches in saves from before 0.6, when an element had a single kind.
    static func first(of element: Element) -> Species {
        switch element {
        case .fire: return .cindermaw
        case .water: return .brinkle
        case .plant: return .thornling
        }
    }

    static func hybrid(_ a: Element, _ b: Element) -> Species? {
        switch Set([a, b]) {
        case [.fire, .water]: return .steamhorn
        case [.water, .plant]: return .bogmaw
        case [.fire, .plant]: return .blazebloom
        default: return nil
        }
    }
}
