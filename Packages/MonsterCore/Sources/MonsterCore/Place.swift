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

    public var boss: Monster { Monster(name: "Elder \(element.speciesName)", element: element, level: levels.upperBound) }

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

public struct Egg: Codable, Equatable, Sendable {
    public let element: Element
    public let level: Int
}

/// What happens when you explore.
public enum Find: Equatable, Sendable {
    case wild(Monster)
    case egg(Egg)
    case quiet(String)
}
