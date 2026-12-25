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
        if beats == other { return 1.2 }
        if other.beats == self { return 0.85 }
        return 1
    }

    /// The kind of monster that hatches from this element.
    public var speciesName: String {
        switch self {
        case .fire: return "Cindermaw"
        case .water: return "Brinkle"
        case .plant: return "Thornling"
        }
    }

    public var powerMoveName: String {
        switch self {
        case .fire: return "Fireball"
        case .water: return "Water Blast"
        case .plant: return "Vine Whip"
        }
    }
}

public struct Monster: Codable, Equatable, Sendable {
    public static let nameLimit = 20

    public private(set) var name: String
    public let element: Element
    public private(set) var level: Int

    public init(name: String = "", element: Element, level: Int = 1) {
        self.element = element
        self.level = max(1, level)
        self.name = element.speciesName
        rename(name)
    }

    public var maxHP: Int { 45 + 5 * level }
    var strength: Double { Double(10 + 2 * level) }

    /// An empty name goes back to the kind of monster it is.
    public mutating func rename(_ new: String) {
        let clean = new.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        name = clean.isEmpty ? element.speciesName : String(clean.prefix(Self.nameLimit))
    }

    public mutating func levelUp() { level += 1 }
}

/// Everything that's saved.
public struct SaveGame: Codable, Equatable, Sendable {
    public var monster: Monster?
    public var wins = 0
    public var losses = 0

    public init() {}

    /// The next wild monster. The first one is never strong against yours.
    public func nextWild<R: RandomNumberGenerator>(using rng: inout R) -> Monster? {
        guard let mine = monster else { return nil }
        let choices = Element.allCases.filter { wins > 0 || $0.beats != mine.element }
        return Monster(element: choices.randomElement(using: &rng)!, level: mine.level)
    }

    public mutating func record(_ outcome: Battle.Outcome) {
        switch outcome {
        case .won:
            wins += 1
            monster?.levelUp()
        case .lost:
            losses += 1
        }
    }
}
