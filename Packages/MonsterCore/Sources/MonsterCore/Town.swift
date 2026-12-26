import Foundation

/// The people in town. Each wants things you find outside, and tells you a little more every time you help.
public enum Neighbor: String, Codable, CaseIterable, Sendable {
    case granny, tobin, vera, reed, ash, nobody

    public enum Want: Equatable, Sendable {
        case loot(Loot, Int)
        case monster(Species)
    }

    public var name: String {
        switch self {
        case .granny: return "Granny Moss"
        case .tobin: return "Tobin"
        case .vera: return "Coach Vera"
        case .reed: return "Captain Reed"
        case .ash: return "Old Ash"
        case .nobody: return "Nobody"
        }
    }

    public var house: String {
        switch self {
        case .granny: return "Granny Moss's Cottage"
        case .tobin: return "Tobin's House"
        case .vera: return "Coach Vera's Gym"
        case .reed: return "Captain Reed's Boathouse"
        case .ash: return "Old Ash's Cabin"
        case .nobody: return "The Empty House"
        }
    }

    public var inside: String {
        switch self {
        case .granny: return "It smells like soup. Something in the pot is purring."
        case .tobin: return "Toys everywhere. Tobin runs up to you, already talking."
        case .vera: return "Old trophies, and a punching bag shaped like a Cindermaw. She looks your monster up and down."
        case .reed: return "Ropes, bells and fishing nets. The Captain doesn't turn around. He heard you coming."
        case .ash: return "Lanterns and old pickaxes. Ash is polishing a stone that glows."
        case .nobody: return "Dust. One chair. You say hello, and your voice doesn't come back."
        }
    }

    public var chat: [String] {
        switch self {
        case .granny:
            return ["\"Sit, dear. No, not there. That's not a chair.\"",
                    "\"Your monster is too thin. They're all too thin.\"",
                    "\"I had a Barkhound once. Ate the door. Lovely boy.\""]
        case .tobin:
            return ["\"Do you think a Slagback could beat a hundred Drizzlits? I think about it every day.\"",
                    "\"I can do a Cavecap impression!\" He burps. It's really good.",
                    "\"When I grow up I'm going to be a monster.\""]
        case .vera:
            return ["\"I was champion for eleven years. Then my knees resigned.\"",
                    "\"Block, then hit. Block, then hit. You'd be amazed how many people skip the first part.\"",
                    "\"Has Kevin told you about his monster yet? Don't laugh. He's sensitive.\""]
        case .reed:
            return ["\"Don't fish at night. Not because of the monsters. Because of what sings back.\"",
                    "\"A good captain listens to the water. A great one doesn't answer it.\"",
                    "\"I lost my boat in a bet with a Reedsnapper.\""]
        case .ash:
            return ["\"Forty years in the caves. You stop being scared of the dark. It starts being scared of you.\"",
                    "\"Count your floors on the way down. Then count them on the way up. If it's not the same, run.\"",
                    "\"Slagbacks aren't slow. They're just not in a hurry.\""]
        case .nobody:
            return ["You knock on the wall. No sound at all.",
                    "There's a row of empty jars on the shelf. One of them is missing.",
                    "Somebody carved a line into the floor for every day. There are thousands."]
        }
    }

    /// What they want next, by how many times you've helped. It starts over at the end.
    func want(after favors: Int) -> Want? {
        switch self {
        case .granny: return .loot(.whisperLeaf, 2)
        case .reed: return .loot(.moonPearl, 2)
        case .ash: return .loot(.emberStone, 2)
        case .tobin:
            let list: [Species] = [.barkhound, .sparkit, .voltgill, .slagback, .cavecap]
            return favors < list.count ? .monster(list[favors]) : nil
        case .vera, .nobody: return nil
        }
    }

    /// Told one at a time, one for every favor.
    var secrets: [String] {
        switch self {
        case .granny:
            return ["\"Everything alive has an echo, dear. It's how the world remembers you.\"",
                    "\"There was a man who sold his echo. I can't remember his name. Nobody can. That's what it cost him.\"",
                    "\"He lived in the empty house. I still leave soup there. It's always gone in the morning.\""]
        case .tobin:
            return ["\"WOW. It looked right at me!\"",
                    "\"The humming man gave me a jar once. I opened it. For a whole day I couldn't hear my mom.\"",
                    "\"He asked me what my echo sounds like. I said I don't know. He said, don't ever sell it.\"",
                    "\"I heard somebody counting in the empty house. They were counting backwards.\"",
                    "\"You showed me ALL of them. You're my hero. Don't tell my mom, she thinks it's her.\""]
        case .reed:
            return ["\"There's a spot on the lake with no echo. I drop my anchor anywhere but there.\"",
                    "\"I lowered a bell into it once, ringing. The deeper it went, the quieter it got. The rope came up cut.\"",
                    "\"Something down there collects sounds. And it's getting better at using them.\""]
        case .ash:
            return ["\"The dungeon? We never dug it. We broke through a wall, and the stairs were already there.\"",
                    "\"The deeper you go, the more it echoes. Like something's down there saying it all back.\"",
                    "\"I got to a door once. I heard my own voice behind it, saying something I hadn't said yet.\""]
        case .vera, .nobody:
            return []
        }
    }
}

extension SaveGame {
    public func favors(for n: Neighbor) -> Int { helped[n.rawValue] ?? 0 }
    public func want(of n: Neighbor) -> Neighbor.Want? { n.want(after: favors(for: n)) }

    public func canHelp(_ n: Neighbor) -> Bool {
        switch want(of: n) {
        case .loot(let l, let count): return has(l) >= count
        case .monster(let s): return monsters.contains { $0.species == s }
        case nil: return false
        }
    }

    /// Gives them what they want. Says what you get, and a secret if there's one left.
    public mutating func help(_ n: Neighbor) -> String? {
        guard canHelp(n), let want = want(of: n) else { return nil }
        if case .loot(let l, let count) = want { drop(l, count) }
        let before = favors(for: n)
        helped[n.rawValue] = before + 1
        let thanks: String
        switch n {
        case .granny:
            pickUp(.megaPotion)
            thanks = "She pours you a Mega Potion from the soup pot."
        case .tobin:
            earn(coins: 60, orbs: 1)
            thanks = "He gives you his whole piggy bank. 60 coins, and an orb he found under his bed."
        case .reed:
            pickUp(.luckyChime)
            thanks = "He takes a Lucky Chime off the wall and hands it to you."
        case .ash:
            earn(orbs: 2)
            thanks = "He rolls you 2 orbs across the table."
        case .vera, .nobody:
            thanks = ""
        }
        return before < n.secrets.count ? thanks + " Then, quietly: " + n.secrets[before] : thanks
    }
}

// Things only one neighbor does.
extension SaveGame {
    /// The empty house is locked until night.
    public static func isLocked(_ n: Neighbor, night: Bool) -> Bool { n == .nobody && !night }

    /// Coach Vera teaches your fighter a special move. It replaces the one it knows.
    public mutating func learn(_ special: Special) -> Bool {
        guard coins >= Special.price, let m = monster, m.special != special else { return false }
        pay(Special.price)
        teach(special)
        return true
    }

    /// The monster Tobin wants to swap, at the level of the one he gets. It changes after every swap and every few wins.
    public func swapOffer(for index: Int) -> Monster? {
        guard monsters.indices.contains(index) else { return nil }
        var rng = SeededRandom(arenaSeed &+ UInt64(swaps) &* 104_729 &+ UInt64(wins / 8) &* 1_299_709)
        let kinds = Species.allCases.filter { !$0.isHybrid }
        return Monster(species: kinds.randomElement(using: &rng)!, level: monsters[index].level,
                       sex: Monster.Sex.allCases.randomElement(using: &rng)!, isRare: Int.random(in: 0..<12, using: &rng) == 0)
    }

    /// Your fighter stays with you. Any other monster can go.
    public func canSwap(_ index: Int) -> Bool { monsters.indices.contains(index) && index != active }

    public mutating func swap(_ index: Int) -> Monster? {
        guard canSwap(index), let new = swapOffer(for: index) else { return nil }
        trade(index, for: new)
        return new
    }
}

/// Somebody to fight in the arena.
public struct Trainer: Equatable, Sendable {
    public let name: String
    public let hello: String
    public let goodbye: String
    public let monster: Monster
    /// What they say its level is, if that's not quite true.
    public let claim: String?

    public static func isChampion(_ rank: Int) -> Bool { rank % 5 == 0 }
    static let kevinRank = 3

    private static let names = ["Rosa", "Big Dmitri", "Yuki", "Pepper", "Bruno", "Zahra", "Finn", "Lady Crumb", "Mateus", "Ivy",
                                "Knuckles", "Old Bea", "Santi", "Wren", "Doctor Pickle", "Amara", "Tank", "Little Joe"]
    private static let titles = ["the Unheard", "the Loud", "of the Deep", "Two-Echoes", "the Patient", "Thunderstep"]
    private static let hellos = [
        "\"I've been waiting all day for somebody to beat.\"",
        "\"My mom is in the crowd, so please lose nicely.\"",
        "\"You smell like the woods. Did you sleep there?\"",
        "\"I don't lose. I sometimes finish second.\"",
        "\"Your monster's cute. Mine isn't.\"",
        "\"I've practiced this speech for a week and I forgot it. Fight!\"",
        "\"No hard feelings. Well. Some hard feelings.\"",
        "\"I bet my boots on this. They're good boots.\"",
    ]
    private static let goodbyes = [
        "\"What? No. Again. No! Ugh. Good fight.\"",
        "\"Okay, I'm telling everybody you cheated.\"",
        "\"Your monster's amazing. Can I pet it?\"",
        "\"There go my boots.\"",
        "\"I let you win. I didn't. But that's what I'll say.\"",
        "\"Wow. Remember my name, because I'm going to remember yours.\"",
    ]

    /// Always the same person for the same rank and save.
    static func at(rank: Int, seed: UInt64) -> Trainer {
        if rank == kevinRank {
            return Trainer(name: "Kevin",
                           hello: "\"Tremble! My monster is level FIVE BILLION. It has eaten the sun. Twice.\"",
                           goodbye: "\"Okay, it's level 1. I found it this morning. Please don't tell anyone.\"",
                           monster: Monster(name: "Destroyer", species: .thornling, level: 1), claim: "5 billion")
        }
        var rng = SeededRandom(seed &+ UInt64(rank) &* 7919)
        let champion = isChampion(rank)
        let level = 1 + rank * 5 / 4 + (champion ? 1 : 0)
        let kinds = Species.allCases.filter { !$0.isHybrid || rank >= 10 }
        let person = names.randomElement(using: &rng)!
        return Trainer(name: champion ? "\(person) \(titles.randomElement(using: &rng)!)" : person,
                       hello: champion ? "\"So you're the one they're all whispering about. Let's hear you.\"" : hellos.randomElement(using: &rng)!,
                       goodbye: champion ? "\"The crowd's yours now. Listen to it. You earned that.\"" : goodbyes.randomElement(using: &rng)!,
                       monster: Monster(species: kinds.randomElement(using: &rng)!, level: level,
                                        sex: Monster.Sex.allCases.randomElement(using: &rng)!).trained(level - 1).geared(rank / 10),
                       claim: nil)
    }
}
