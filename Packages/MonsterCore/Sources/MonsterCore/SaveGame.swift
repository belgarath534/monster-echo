import Foundation

/// Everything that's saved.
public struct SaveGame: Codable, Equatable, Sendable {
    public private(set) var monsters: [Monster] = []
    /// Which of your monsters fights.
    public private(set) var active = 0
    /// Waiting to be hatched.
    public private(set) var egg: Egg?
    public private(set) var wins = 0
    public private(set) var losses = 0
    /// Losses in a row, up to the next level they teach.
    private var lossStreak = 0
    public static let lossesForLevel = 2
    private var placeWins: [String: Int] = [:]
    private var bossesBeaten: [String] = []

    public init() {}

    // MARK: Loading, also from build 1, which had a single monster

    private enum Keys: String, CodingKey { case monsters, active, egg, wins, losses, placeWins, bossesBeaten, lossStreak, monster }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        monsters = try c.decodeIfPresent([Monster].self, forKey: .monsters)
            ?? c.decodeIfPresent(Monster.self, forKey: .monster).map { [$0] } ?? []
        active = try c.decodeIfPresent(Int.self, forKey: .active) ?? 0
        if !monsters.indices.contains(active) { active = 0 }
        egg = try c.decodeIfPresent(Egg.self, forKey: .egg)
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        lossStreak = try c.decodeIfPresent(Int.self, forKey: .lossStreak) ?? 0
        placeWins = try c.decodeIfPresent([String: Int].self, forKey: .placeWins) ?? [:]
        bossesBeaten = try c.decodeIfPresent([String].self, forKey: .bossesBeaten) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(monsters, forKey: .monsters)
        try c.encode(active, forKey: .active)
        try c.encodeIfPresent(egg, forKey: .egg)
        try c.encode(wins, forKey: .wins)
        try c.encode(losses, forKey: .losses)
        try c.encode(lossStreak, forKey: .lossStreak)
        try c.encode(placeWins, forKey: .placeWins)
        try c.encode(bossesBeaten, forKey: .bossesBeaten)
    }

    // MARK: Your monsters

    public var monster: Monster? { monsters.indices.contains(active) ? monsters[active] : nil }

    public mutating func choose(_ index: Int) {
        if monsters.indices.contains(index) { active = index }
    }

    public mutating func giveFirstEgg<R: RandomNumberGenerator>(using rng: inout R) {
        if monsters.isEmpty && egg == nil { egg = Egg(element: Element.allCases.randomElement(using: &rng)!, level: 1) }
    }

    @discardableResult
    public mutating func upgrade(_ skill: Monster.Skill) -> Bool {
        monsters.indices.contains(active) && monsters[active].upgrade(skill)
    }

    public mutating func keep(_ found: Egg) { egg = found }

    /// Hatches the egg you have. The new monster is last in the list. It only fights right away if it's your first.
    public mutating func hatch() -> Monster? {
        guard let egg else { return nil }
        let new = Monster(element: egg.element, level: egg.level)
        monsters.append(new)
        self.egg = nil
        return new
    }

    public mutating func renameNewest(_ name: String) {
        if !monsters.isEmpty { monsters[monsters.count - 1].rename(name) }
    }

    // MARK: Places

    public func isOpen(_ place: Place) -> Bool { place.previous.map(hasBeatenBoss) ?? true }
    public func hasBeatenBoss(_ place: Place) -> Bool { bossesBeaten.contains(place.rawValue) }
    public func wins(in place: Place) -> Int { placeWins[place.rawValue] ?? 0 }
    public func bossIsReady(in place: Place) -> Bool { wins(in: place) >= Place.winsForBoss }

    public func explore<R: RandomNumberGenerator>(_ place: Place, using rng: inout R) -> Find {
        let roll = Double.random(in: 0..<1, using: &rng)
        if roll < 0.2 { return .quiet(place.quietMoments.randomElement(using: &rng)!) }
        // No eggs until you've won a fight.
        if roll < 0.35 && wins > 0 {
            return .egg(Egg(element: eggElement(place, using: &rng), level: place.levels.lowerBound))
        }
        return .wild(wild(in: place, using: &rng))
    }

    /// A kind you have the fewest of, so you don't keep hatching the same one.
    private func eggElement<R: RandomNumberGenerator>(_ place: Place, using rng: inout R) -> Element {
        func owned(_ e: Element) -> Int { monsters.filter { $0.element == e }.count }
        let fewest = Element.allCases.map(owned).min()!
        let choices = Element.allCases.filter { owned($0) == fewest }
        return choices.contains(place.element) ? place.element : choices.randomElement(using: &rng)!
    }

    private func localElement<R: RandomNumberGenerator>(_ place: Place, using rng: inout R) -> Element {
        Double.random(in: 0..<1, using: &rng) < 0.5 ? place.element : Element.allCases.randomElement(using: &rng)!
    }

    /// About as strong as your monster, as far as this place goes. Until your first win, never the type that beats yours.
    func wild<R: RandomNumberGenerator>(in place: Place, using rng: inout R) -> Monster {
        let mine = monster ?? Monster(element: place.element)
        var element = localElement(place, using: &rng)
        // The type that beats yours shows up less, wherever you are.
        if element.beats == mine.element { element = localElement(place, using: &rng) }
        if wins == 0 && element.beats == mine.element { element = mine.element }
        let level = min(max(mine.level, place.levels.lowerBound), place.levels.upperBound)
        return Monster(element: element, level: level)
    }

    /// Saves how a battle went. Says which place just opened, if one did.
    @discardableResult
    public mutating func record(_ outcome: Battle.Outcome, in place: Place, boss: Bool) -> Place? {
        guard outcome == .won else {
            losses += 1
            lossStreak += 1
            // Losing teaches too, so nobody gets stuck.
            if lossStreak >= Self.lossesForLevel {
                lossStreak = 0
                if monsters.indices.contains(active) { monsters[active].levelUp() }
            }
            return nil
        }
        wins += 1
        lossStreak = 0
        placeWins[place.rawValue, default: 0] += 1
        if monsters.indices.contains(active) { monsters[active].levelUp() }
        guard boss, !hasBeatenBoss(place) else { return nil }
        bossesBeaten.append(place.rawValue)
        return Place.allCases.first { $0.previous == place }
    }
}
