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
    case thornling, barkhound, sparkit, drizzlit, twigglet, mossbear
    case hootle, pollenpuff, cinderhare, lanternmoth, puddlefrog, rainstag
    case brinkle, voltgill, reedsnapper, mistwraith, shellback, glimmereel
    case honkfin, pikefang, lilyghoul, bogbeetle, stormgull, steamcrab
    case cindermaw, slagback, cavecap, ashwing, magmole, emberwyrm
    case coalhog, sootling, crystalk, rootgolem, dripfang, newtling
    case gloomworm
    case steamhorn, bogmaw, blazebloom

    public enum Need: Sendable { case night, rain }

    private struct Facts {
        let element: Element
        let home: Place?
        let needs: Need?
        let about: String
    }

    private static func facts(_ s: Species) -> Facts {
        switch s {
        case .thornling: return Facts(element: .plant, home: .woods, needs: nil, about: "A creaky little bramble that never stops asking questions.")
        case .barkhound: return Facts(element: .plant, home: .woods, needs: nil, about: "A big dog made of wood. Its howl carries for miles.")
        case .sparkit: return Facts(element: .fire, home: .woods, needs: nil, about: "A fox with a burning tail and a worse temper.")
        case .drizzlit: return Facts(element: .water, home: .woods, needs: .rain, about: "Sings in the rain, and only in the rain.")
        case .twigglet: return Facts(element: .plant, home: .woods, needs: nil, about: "Looks like a stick. Talks like it's had ten coffees.")
        case .mossbear: return Facts(element: .plant, home: .woods, needs: nil, about: "Hugs trees. Hugs you, if you're not careful.")
        case .hootle: return Facts(element: .plant, home: .woods, needs: .night, about: "It knows who. It won't tell you who.")
        case .pollenpuff: return Facts(element: .plant, home: .woods, needs: nil, about: "Round, fluffy, and allergic to itself.")
        case .cinderhare: return Facts(element: .fire, home: .woods, needs: nil, about: "Thumps when it's angry. It's always angry.")
        case .lanternmoth: return Facts(element: .fire, home: .woods, needs: .night, about: "The only moth that brings its own light.")
        case .puddlefrog: return Facts(element: .water, home: .woods, needs: nil, about: "One ribbit, but it's a really big one.")
        case .rainstag: return Facts(element: .water, home: .woods, needs: .rain, about: "When it calls, the rain falls harder.")
        case .brinkle: return Facts(element: .water, home: .lake, needs: nil, about: "Mostly bubbles. The rest is attitude.")
        case .voltgill: return Facts(element: .water, home: .lake, needs: nil, about: "An electric fish. Don't pet it.")
        case .reedsnapper: return Facts(element: .plant, home: .lake, needs: nil, about: "You'll hear its jaw before you hear anything else.")
        case .mistwraith: return Facts(element: .water, home: .lake, needs: .night, about: "It drifts over the lake at night, looking for someone.")
        case .shellback: return Facts(element: .water, home: .lake, needs: nil, about: "Three hundred years old, and still not in a hurry.")
        case .glimmereel: return Facts(element: .water, home: .lake, needs: .night, about: "Hums the same tune as the bottom of the lake.")
        case .honkfin: return Facts(element: .water, home: .lake, needs: nil, about: "HONK. That's the whole monster.")
        case .pikefang: return Facts(element: .water, home: .lake, needs: nil, about: "All teeth, and it wants you to know.")
        case .lilyghoul: return Facts(element: .plant, home: .lake, needs: .night, about: "A water lily that cries like a violin.")
        case .bogbeetle: return Facts(element: .plant, home: .lake, needs: nil, about: "Its wings are so loud it can't hear you scream.")
        case .stormgull: return Facts(element: .water, home: .lake, needs: .rain, about: "Laughs right before the lightning.")
        case .steamcrab: return Facts(element: .fire, home: .lake, needs: nil, about: "Always boiling. Never dinner.")
        case .cindermaw: return Facts(element: .fire, home: .caves, needs: nil, about: "Its roar is hot enough to feel.")
        case .slagback: return Facts(element: .fire, home: .caves, needs: nil, about: "Older than the caves. Slower, too.")
        case .cavecap: return Facts(element: .plant, home: .caves, needs: nil, about: "A fat mushroom that burps when it's angry.")
        case .ashwing: return Facts(element: .fire, home: .caves, needs: .night, about: "A giant bat. At night the caves belong to it.")
        case .magmole: return Facts(element: .fire, home: .caves, needs: nil, about: "Digs all day and complains about it.")
        case .emberwyrm: return Facts(element: .fire, home: .caves, needs: nil, about: "If you can hear the rattle, back up.")
        case .coalhog: return Facts(element: .fire, home: .caves, needs: nil, about: "Charges first. Thinks never.")
        case .sootling: return Facts(element: .fire, home: .caves, needs: nil, about: "Hides your things and laughs about it.")
        case .crystalk: return Facts(element: .plant, home: .caves, needs: nil, about: "A spider grown out of crystal. It rings when it walks.")
        case .rootgolem: return Facts(element: .plant, home: .caves, needs: nil, about: "It was a tree. Then it had enough.")
        case .dripfang: return Facts(element: .water, home: .caves, needs: nil, about: "Drip. Drip. Drip. Snap.")
        case .newtling: return Facts(element: .water, home: .caves, needs: nil, about: "Squeaks when it's happy, and it's always happy.")
        case .gloomworm: return Facts(element: .plant, home: .caves, needs: .night, about: "You don't find it. You realize you're standing on it.")
        case .steamhorn: return Facts(element: .fire, home: nil, needs: nil, about: "Fire and water that somehow got along.")
        case .bogmaw: return Facts(element: .water, home: nil, needs: nil, about: "Water and plant. Smells like it sounds.")
        case .blazebloom: return Facts(element: .plant, home: nil, needs: nil, about: "Fire and plant. It should have burned up. It didn't.")
        }
    }

    public var name: String { rawValue.capitalized }
    public var element: Element { Self.facts(self).element }
    /// Where it lives. Hybrids only come from breeding, the merchant's jars, or deep in the dungeon.
    public var home: Place? { Self.facts(self).home }
    /// Only comes out at night or in the rain.
    public var needs: Need? { Self.facts(self).needs }
    public var about: String { Self.facts(self).about }
    public var isHybrid: Bool { home == nil }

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
