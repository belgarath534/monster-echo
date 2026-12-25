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
    /// Upgrades bought with skill points.
    public private(set) var attackUps = 0
    public private(set) var healthUps = 0

    public init(name: String = "", element: Element, level: Int = 1) {
        self.element = element
        self.level = max(1, level)
        self.name = element.speciesName
        rename(name)
    }

    // Monsters saved before 0.2.1 have no upgrades yet.
    private enum CodingKeys: String, CodingKey { case name, element, level, attackUps, healthUps }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        element = try c.decode(Element.self, forKey: .element)
        level = try c.decode(Int.self, forKey: .level)
        attackUps = try c.decodeIfPresent(Int.self, forKey: .attackUps) ?? 0
        healthUps = try c.decodeIfPresent(Int.self, forKey: .healthUps) ?? 0
    }

    public static let healthPerUp = 4
    public static let attackPercentPerUp = 4

    public var maxHP: Int { 45 + 5 * level + Self.healthPerUp * healthUps }
    var strength: Double { Double(10 + 2 * level) }
    var attack: Double { strength * (1 + Double(Self.attackPercentPerUp * attackUps) / 100) }

    /// One for every level gained, until they're spent.
    public var skillPoints: Int { max(0, level - 1 - attackUps - healthUps) }

    public enum Skill: CaseIterable, Sendable { case attack, health }

    /// False if there are no points left.
    @discardableResult
    public mutating func upgrade(_ skill: Skill) -> Bool {
        guard skillPoints > 0 else { return false }
        switch skill {
        case .attack: attackUps += 1
        case .health: healthUps += 1
        }
        return true
    }

    /// An empty name goes back to the kind of monster it is.
    public mutating func rename(_ new: String) {
        let clean = new.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        name = clean.isEmpty ? element.speciesName : String(clean.prefix(Self.nameLimit))
    }

    public mutating func levelUp() { level += 1 }
}
