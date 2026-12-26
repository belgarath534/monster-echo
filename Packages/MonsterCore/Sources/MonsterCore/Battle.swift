import Foundation

public enum Move: String, CaseIterable, Codable, Sendable {
    case strike, power, second, block, special
}

public enum Side: String, Codable, Sendable {
    case mine, wild
    var other: Side { self == .mine ? .wild : .mine }
}

/// Every sound the battle can ask for. The app decides which file it is.
public enum Sound: Equatable, Sendable {
    case cry(Monster)
    case attack(Element)
    case hit, faint, potion
}

/// One moment of a battle: a sound, then what's said, and how both monsters are doing after it.
public struct Beat: Equatable, Sendable {
    public let sound: Sound?
    /// Where the sound comes from: your monster is on the left, the wild one on the right. nil is the middle.
    public let side: Side?
    public let text: String
    public let mineHP: Int
    public let wildHP: Int
}

public struct Battle: Sendable {
    public enum Outcome: String, Codable, Sendable { case won, lost }

    struct Fighter: Sendable {
        let monster: Monster
        var hp: Int
        var energy = Battle.startEnergy
        var blocking = false
        /// Blocked last turn: the next attack is stronger.
        var charged = false
        /// Asleep or lost in smoke: misses its next turn.
        var dazed = false
        var asleep = false
        init(_ m: Monster) { monster = m; hp = m.maxHP }
    }

    public static let startEnergy = 2
    public static let maxEnergy = 3
    /// Ordinary wild monsters hit a touch softer than yours. Bosses don't.
    static let wildDamage = 0.955
    public static let potionPercent = 50
    static let blockedDamage = 0.25
    static let chargedDamage = 1.4

    private(set) var mine: Fighter
    private(set) var wild: Fighter
    private var rng: AnyRandom
    public private(set) var outcome: Outcome?
    /// A place's boss: has its own name and isn't "the wild" anything.
    public let isBoss: Bool
    /// The other monster belongs to somebody in the arena.
    public let trainer: Trainer?
    /// The shrine's blessing.
    public let isBlessed: Bool
    static let blessing = 1.15
    /// You noticed that the wild monster is a rare one.
    public private(set) var spottedRare = false
    public private(set) var hasGuessedRare = false

    public init(mine: Monster, trainer: Trainer, isChampion: Bool, isBlessed: Bool = false, rng: any RandomNumberGenerator & Sendable = SystemRandomNumberGenerator()) {
        self.init(mine: mine, wild: trainer.monster, isBoss: isChampion, trainer: trainer, isBlessed: isBlessed, rng: rng)
    }

    public init(mine: Monster, wild: Monster, isBoss: Bool = false, trainer: Trainer? = nil, isBlessed: Bool = false, rng: any RandomNumberGenerator & Sendable = SystemRandomNumberGenerator()) {
        self.mine = Fighter(mine)
        self.wild = Fighter(wild)
        self.isBoss = isBoss
        self.trainer = trainer
        self.isBlessed = isBlessed
        self.rng = AnyRandom(rng)
    }

    public var myMonster: Monster { mine.monster }
    public var wildMonster: Monster { wild.monster }
    public var myHP: Int { mine.hp }
    public var wildHP: Int { wild.hp }
    public var myEnergy: Int { mine.energy }
    public var isCharged: Bool { mine.charged }
    /// "Wild Brinkle", or just the boss's name.
    public var wildTitle: String {
        if let trainer { return "\(trainer.name)'s \(wild.monster.name)" }
        return isBoss ? wild.monster.name : "Wild \(wild.monster.name)"
    }

    public var status: String {
        "\(mine.monster.name): \(mine.hp) of \(mine.monster.maxHP) health, \(mine.energy) energy. "
            + "\(wildTitle): \(wild.hp) of \(wild.monster.maxHP) health."
    }

    /// Said whenever it's your turn, so you always know how both are doing.
    public var turnCall: String { "Your turn. \(mine.monster.name) \(mine.hp), \(trainer != nil ? wild.monster.name : isBoss ? "boss" : "wild") \(wild.hp)." }

    public func opening() -> [Beat] {
        let kind = "\(wild.monster.element.rawValue) monster, level \(trainer?.claim ?? String(wild.monster.level))."
        let entrance = trainer.map { "\($0.name) sends out \(wild.monster.name)! It's a \(kind)" }
        return [
            beat(.cry(wild.monster), .wild,
                 entrance ?? (isBoss ? "\(wild.monster.name) is here! The boss is a \(kind)" : "A wild \(wild.monster.name)! It's a \(kind)")),
            beat(.cry(mine.monster), .mine, "Go, \(mine.monster.name)!"),
        ]
    }

    /// Plays your move and then the wild monster's. Choosing the power move with no energy costs nothing.
    public mutating func take(_ move: Move) -> [Beat] {
        guard outcome == nil else { return [] }
        if move == .second && mine.monster.second == nil { return [] }
        if mine.monster.isSilent && (move == .power || move == .second || (move == .special && mine.monster.special != nil)) {
            return [beat(nil, nil, "\(mine.monster.name) tries, but no sound comes out. Without its echo it has no power moves.")]
        }
        if move == .special {
            guard let special = mine.monster.special else { return [] }
            if mine.energy < Special.energy {
                return [beat(nil, nil, "\(special.name) needs \(Special.energy) energy. You have \(mine.energy).")]
            }
        }
        if (move == .power || move == .second) && mine.energy == 0 {
            return [beat(nil, nil, "No energy left. Strike, or block to get some back.")]
        }
        var beats = act(move, by: .mine)
        if outcome == nil { beats += act(wildMove(), by: .wild) }
        return beats
    }

    /// Gives back part of your health. Takes your turn.
    /// Uses something you found. It doesn't take your turn. Empty if it's not for battles.
    public mutating func use(_ loot: Loot) -> [Beat] {
        guard outcome == nil else { return [] }
        let name = mine.monster.name
        switch loot {
        case .energyBerry:
            mine.energy = Self.maxEnergy
            return [beat(.potion, .mine, "\(name) eats the Energy Berry. Full energy! Still your turn.")]
        case .hotPepper:
            mine.charged = true
            return [beat(.potion, .mine, "\(name) eats the Hot Pepper. The next attack is charged! Still your turn.")]
        case .smokePuff:
            wild.dazed = true
            return [beat(.potion, .wild, "Smoke everywhere! \(title(.wild)) can't see you. Still your turn.")]
        case .megaPotion:
            mine.hp = mine.monster.maxHP
            return [beat(.potion, .mine, "\(name) drinks the Mega Potion. Full health! Still your turn.")]
        default:
            return []
        }
    }

    public mutating func drinkPotion() -> [Beat] {
        guard outcome == nil else { return [] }
        let healed = min(mine.monster.maxHP - mine.hp, mine.monster.maxHP * Self.potionPercent / 100)
        mine.hp += healed
        mine.blocking = false
        return [beat(.potion, .mine, "\(mine.monster.name) drinks a potion. \(healed) health back.")] + act(wildMove(), by: .wild)
    }

    /// You say the wild monster is a rare one. You get one guess, and a wrong one lets it attack.
    public mutating func callRare() -> [Beat] {
        guard outcome == nil, trainer == nil, !hasGuessedRare else { return [] }
        hasGuessedRare = true
        if wild.monster.isRare {
            spottedRare = true
            return [beat(.cry(wild.monster), .wild, "Yes! It's a rare \(wild.monster.species.name)! Win, and you get its egg.")]
        }
        return [beat(nil, .wild, "No, just an ordinary \(wild.monster.species.name). It doesn't wait for you.")] + act(wildMove(), by: .wild)
    }

    // MARK: Rules

    private subscript(side: Side) -> Fighter {
        get { side == .mine ? mine : wild }
        set { if side == .mine { mine = newValue } else { wild = newValue } }
    }

    private func title(_ side: Side) -> String {
        side == .mine ? mine.monster.name : isBoss || trainer != nil ? wildTitle : "The wild \(wild.monster.name)"
    }

    private func beat(_ sound: Sound?, _ side: Side?, _ text: String) -> Beat {
        Beat(sound: sound, side: side, text: text, mineHP: mine.hp, wildHP: wild.hp)
    }

    private mutating func act(_ move: Move, by side: Side) -> [Beat] {
        let me = self[side].monster
        if self[side].dazed {
            self[side].dazed = false
            let asleep = self[side].asleep
            self[side].asleep = false
            return [beat(nil, side, asleep ? "\(title(side)) is fast asleep." : "\(title(side)) swings at the smoke and misses.")]
        }
        self[side].blocking = false      // a block lasts until your next turn
        switch move {
        case .block:
            self[side].blocking = true
            self[side].energy = min(Self.maxEnergy, self[side].energy + 1)
            self[side].charged = true
            return [beat(nil, side, "\(title(side)) blocks and charges up.")]
        case .strike:
            return attack(from: side, power: 10, multiplier: 1, sound: .hit, name: "strikes")
        case .special:
            guard let special = me.special else { return [] }
            self[side].energy -= Special.energy
            return perform(special, by: side)
        case .power, .second:
            let element = move == .second ? me.second ?? me.element : me.element
            self[side].energy -= 1
            return attack(from: side, power: 13 * me.powerBonus,
                          multiplier: element.multiplier(against: self[side.other].monster.element),
                          sound: .attack(element), name: "uses \(element.powerMoveName)")
        }
    }

    private mutating func perform(_ special: Special, by side: Side) -> [Beat] {
        let target = side.other, charged = self[side].charged, before = self[target].hp
        if special == .thunderclap { self[target].blocking = false }
        var beats = attack(from: side, power: special.power, multiplier: 1, sound: .attack(self[side].monster.element), name: "uses \(special.name)")
        guard self[target].hp > 0 || special == .drain else { return beats }
        switch special {
        case .lullaby:
            self[target].dazed = true
            self[target].asleep = true
            beats.append(beat(nil, target, "\(title(target)) falls asleep."))
        case .drain:
            let healed = min(self[side].monster.maxHP - self[side].hp, (before - self[target].hp) / 2)
            self[side].hp += healed
            if healed > 0 { beats.insert(beat(nil, side, "\(title(side)) gets \(healed) health back."), at: 1) }
        case .doubleEcho:
            self[side].charged = charged
            beats += attack(from: side, power: special.power, multiplier: 1, sound: .hit, name: "echoes, and hits again")
        case .thunderclap:
            self[target].energy = 0
            beats.append(beat(nil, target, "\(title(target)) has no energy left."))
        }
        return beats
    }

    private mutating func attack(from side: Side, power: Double, multiplier: Double, sound: Sound, name: String) -> [Beat] {
        let target = side.other
        let blocked = self[target].blocking
        let luck = Double.random(in: 0.7...1.3, using: &rng)
        let raw = power * self[side].monster.attack / self[target].monster.strength * multiplier * luck * (blocked ? Self.blockedDamage : 1)
            * (self[side].charged ? Self.chargedDamage : 1)
            * (side == .mine && isBlessed ? Self.blessing : 1)
            * (side == .wild && !isBoss ? Self.wildDamage : 1)
        let charged = self[side].charged
        self[side].charged = false
        let damage = min(self[target].hp, max(1, Int(raw.rounded())))
        self[target].hp -= damage

        var text = "\(title(side)) \(name)."
        if charged { text += " Charged!" }
        if multiplier > 1 { text += " It's a strong hit!" }
        if multiplier < 1 { text += " It's a weak hit." }
        if blocked { text += " Blocked!" }
        text += " \(damage) damage."
        // Where the blow lands: on the target's side.
        var beats = [beat(sound, target, text)]
        if self[target].hp == 0 {
            outcome = side == .mine ? .won : .lost
            beats.append(beat(.faint, target, "\(title(target)) faints."))
        }
        return beats
    }

    /// The wild monster isn't clever: it mostly attacks, and blocks now and then.
    private mutating func wildMove() -> Move {
        let roll = Double.random(in: 0..<1, using: &rng)
        if wild.monster.special != nil && wild.energy >= Special.energy && roll < 0.35 { return .special }
        if wild.energy > 0 && roll < 0.4 { return .power }
        return roll < 0.9 ? .strike : .block
    }
}

/// Holds any random number generator, so tests can use a fixed one.
struct AnyRandom: RandomNumberGenerator, Sendable {
    private var base: any RandomNumberGenerator & Sendable
    init(_ base: any RandomNumberGenerator & Sendable) { self.base = base }
    mutating func next() -> UInt64 { base.next() }
}

/// The same numbers every time for the same seed (SplitMix64).
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(_ seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Plays by itself.
public enum Robot {
    /// Power moves while there's energy, then strikes. For tests and the demo.
    public static func move(in b: Battle) -> Move { b.myEnergy > 0 && !b.myMonster.isSilent ? .power : .strike }

    /// Auto battle: block, then hit hard with whichever power works best.
    public static func auto(in b: Battle) -> Move {
        let foe = b.wildMonster.element
        var best = Move.strike
        if b.myEnergy > 0 && !b.myMonster.isSilent {
            best = .power
            if let second = b.myMonster.second,
               second.multiplier(against: foe) > b.myMonster.element.multiplier(against: foe) { best = .second }
        }
        if best != .strike && b.myEnergy >= Special.energy && b.myMonster.special != nil { best = .special }
        return b.isCharged || b.myEnergy == Battle.maxEnergy || b.wildHP <= 8 ? best : .block
    }
}
