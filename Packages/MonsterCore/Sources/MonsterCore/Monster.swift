import Foundation

public struct Monster: Codable, Equatable, Sendable {
    public enum Sex: String, Codable, CaseIterable, Sendable { case female, male }

    /// How grown up it is. Evolves by itself at the right level.
    public enum Stage: Int, Sendable {
        case young, grown, elder
        static let grownLevel = 8, elderLevel = 20
    }

    public static let nameLimit = 20
    public static let healthPerUp = 4
    public static let attackPercentPerUp = 4
    public static let healthPerArmor = 5
    public static let forgeLimit = 10
    static let generationLimit = 5

    public private(set) var name: String
    public let species: Species
    public private(set) var level: Int
    public internal(set) var sex: Sex
    public let isRare: Bool
    /// Bought with skill points.
    public private(set) var attackUps = 0
    public private(set) var healthUps = 0
    /// Gear, 0 when it has none.
    public private(set) var claws = 0
    public private(set) var armor = 0
    /// Power moves made stronger by the blacksmith.
    public private(set) var powerUps = 0
    /// 0 for a wild monster, 1 for its babies, 2 for theirs.
    public let generation: Int
    /// A second power move from the other parent.
    public let second: Element?
    /// The other parent, heard in its cry.
    public let cryMix: Species?
    /// Taught by Coach Vera.
    public internal(set) var special: Special?
    /// Its echo was stolen: no cry, and no power moves, until it comes home.
    public internal(set) var isSilent = false

    public init(name: String = "", species: Species, level: Int = 1, sex: Sex = .female, isRare: Bool = false,
                generation: Int = 0, second: Element? = nil, cryMix: Species? = nil) {
        self.name = species.name
        self.species = species
        self.level = max(1, level)
        self.sex = sex
        self.isRare = isRare
        self.generation = min(generation, Self.generationLimit)
        self.second = second
        self.cryMix = cryMix
        rename(name)
    }

    // MARK: Loading, also from older versions

    private enum CodingKeys: String, CodingKey {
        case name, species, level, sex, isRare, attackUps, healthUps, claws, armor, powerUps, generation, second, cryMix, special, isSilent
    }
    private enum OldKeys: String, CodingKey { case element }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        level = try c.decode(Int.self, forKey: .level)
        if let known = try c.decodeIfPresent(Species.self, forKey: .species) {
            species = known
        } else {
            species = .first(of: try decoder.container(keyedBy: OldKeys.self).decode(Element.self, forKey: .element))
        }
        func number(_ key: CodingKeys) throws -> Int { try c.decodeIfPresent(Int.self, forKey: key) ?? 0 }
        sex = try c.decodeIfPresent(Sex.self, forKey: .sex) ?? .female
        isRare = try c.decodeIfPresent(Bool.self, forKey: .isRare) ?? false
        attackUps = try number(.attackUps)
        healthUps = try number(.healthUps)
        claws = try number(.claws)
        armor = try number(.armor)
        powerUps = try number(.powerUps)
        generation = try number(.generation)
        second = try c.decodeIfPresent(Element.self, forKey: .second)
        cryMix = try c.decodeIfPresent(Species.self, forKey: .cryMix)
        special = try c.decodeIfPresent(Special.self, forKey: .special)
        isSilent = try c.decodeIfPresent(Bool.self, forKey: .isSilent) ?? false
    }

    // MARK: How strong it is

    public var element: Element { species.element }
    public var stage: Stage { level >= Stage.elderLevel ? .elder : level >= Stage.grownLevel ? .grown : .young }

    public var maxHP: Int {
        45 + 5 * level + Self.healthPerUp * healthUps + Self.healthPerArmor * armor + 10 * stage.rawValue + 6 * generation
    }
    var strength: Double { Double(10 + 2 * level) }
    var attack: Double {
        let percent = Self.attackPercentPerUp * (attackUps + claws) + 5 * (stage.rawValue + generation) + (isRare ? 10 : 0)
        return strength * (1 + Double(percent) / 100)
    }
    var powerBonus: Double { 1 + 0.05 * Double(powerUps) }

    /// "Rare young female Thornling"
    public var kind: String {
        let age = stage == .young ? "young " : stage == .elder ? "elder " : ""
        return "\(isSilent ? "silent " : "")\(isRare ? "rare " : "")\(age)\(sex.rawValue) \(species.name)"
    }

    // MARK: Changing it

    /// An empty name goes back to the kind of monster it is.
    public mutating func rename(_ new: String) {
        let clean = new.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        name = clean.isEmpty ? species.name : String(clean.prefix(Self.nameLimit))
    }

    public mutating func levelUp() { level += 1 }
    mutating func levelDown() { level = max(1, level - 1) }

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

    public enum Gear: CaseIterable, Sendable { case claws, armor, power }

    public func forged(_ gear: Gear) -> Int {
        switch gear {
        case .claws: return claws
        case .armor: return armor
        case .power: return powerUps
        }
    }

    mutating func improve(_ gear: Gear) {
        switch gear {
        case .claws: claws += 1
        case .armor: armor += 1
        case .power: powerUps += 1
        }
    }

    /// Wild monsters in the dungeon have spent some of their points too.
    func trained(_ times: Int) -> Monster {
        var m = self
        for i in 0..<times { m.upgrade(i % 2 == 0 ? .attack : .health) }
        return m
    }

    func geared(_ times: Int) -> Monster {
        var m = self
        for _ in 0..<min(times, Self.forgeLimit) { Gear.allCases.forEach { m.improve($0) } }
        return m
    }
}
