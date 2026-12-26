import Foundation

/// Somewhere to explore. Beating a place's boss opens the next one.
public enum Place: String, Codable, CaseIterable, Sendable {
    case woods, lake, caves

    public var name: String {
        switch self {
        case .woods: return "Whispering Woods"
        case .lake: return "Moonlit Lake"
        case .caves: return "Ember Caves"
        }
    }

    /// Most monsters and eggs here are this element.
    public var element: Element {
        switch self {
        case .woods: return .plant
        case .lake: return .water
        case .caves: return .fire
        }
    }

    /// How strong the wild monsters are.
    public var levels: ClosedRange<Int> {
        switch self {
        case .woods: return 1...5
        case .lake: return 5...10
        case .caves: return 10...15
        }
    }

    /// The boss is an evolved one of these.
    public var bossSpecies: Species { .first(of: element) }
    public var boss: Monster { Monster(name: "Elder \(bossSpecies.name)", species: bossSpecies, level: levels.upperBound) }
    /// Songs get longer the further you go.
    var songLength: Int { 3 + Place.allCases.firstIndex(of: self)! }
    public var hasRain: Bool { self != .caves }

    /// The kinds that are out right now.
    public func species(in weather: Weather) -> [Species] {
        Species.allCases.filter { $0.home == self && weather.allows($0) }
    }

    /// Fights to win here before the boss shows itself.
    public static let winsForBoss = 3

    public var previous: Place? {
        let all = Self.allCases
        let i = all.firstIndex(of: self)!
        return i == 0 ? nil : all[i - 1]
    }

    public var arrival: String {
        switch self {
        case .woods: return "Tall trees close in around you. The leaves sound like whispers."
        case .lake: return "Moonlight, small waves, and something swimming out there in the dark."
        case .caves: return "Hot air rolls out of the caves. Lava bubbles far below."
        }
    }

    var quietMoments: [String] {
        switch self {
        case .woods:
            return ["A branch snaps behind you. Nothing there.",
                    "You find big claw marks on a tree. Really big.",
                    "The whispering stops for a second. Then it starts again."]
        case .lake:
            return ["Something splashes, far out on the water.",
                    "You find wet footprints that stop at the water's edge.",
                    "The frogs all go quiet at once."]
        case .caves:
            return ["The ground shakes a little, then settles.",
                    "You find an old eggshell, still warm.",
                    "A deep growl echoes, but you can't tell from where."]
        }
    }
}

/// What it's like outside.
public struct Weather: Equatable, Sendable {
    public var night: Bool
    public var rain: Bool
    public init(night: Bool = false, rain: Bool = false) {
        self.night = night
        self.rain = rain
    }

    func allows(_ s: Species) -> Bool {
        switch s.needs {
        case .night: return night
        case .rain: return rain
        case nil: return true
        }
    }
}

public struct Egg: Codable, Equatable, Sendable {
    /// Already decided, but nobody knows until it hatches.
    let monster: Monster

    init(_ monster: Monster) { self.monster = monster }

    private enum Keys: String, CodingKey { case monster, element, level }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        if let m = try c.decodeIfPresent(Monster.self, forKey: .monster) {
            monster = m
        } else {   // before 0.6
            monster = Monster(species: .first(of: try c.decode(Element.self, forKey: .element)), level: try c.decode(Int.self, forKey: .level))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(monster, forKey: .monster)
    }
}

/// What happens when you explore.
public enum Find: Equatable, Sendable {
    case wild(Monster)
    case egg(Egg)
    case loot(Loot)
    case chest
    case merchant
    case quiet(String)
}

/// Where a fight happens.
public enum Venue: Equatable, Sendable {
    case place(Place, boss: Bool)
    case dungeon(floor: Int)
    case arena(rank: Int)
    case quietMan
}
