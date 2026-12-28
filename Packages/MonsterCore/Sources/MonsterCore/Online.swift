import Foundation

/// What's inside a gift. It travels as text, so the other side checks it before believing it.
public struct Gift: Codable, Equatable, Sendable {
    public var monster: Monster?
    public var coins = 0
    public var loot: Loot?

    public static let coinSizes = [50, 100, 250]
    static let maxLevel = 200

    public var text: String { (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }

    /// Nil if it's broken, empty or too good to be true.
    public init?(text: String) {
        guard let gift = try? JSONDecoder().decode(Gift.self, from: Data(text.utf8)), gift.isFair else { return nil }
        self = gift
    }

    init(monster: Monster? = nil, coins: Int = 0, loot: Loot? = nil) {
        self.monster = monster
        self.coins = coins
        self.loot = loot
    }

    private enum CodingKeys: String, CodingKey { case monster, coins, loot }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        monster = try c.decodeIfPresent(Monster.self, forKey: .monster)
        coins = try c.decodeIfPresent(Int.self, forKey: .coins) ?? 0
        loot = try c.decodeIfPresent(Loot.self, forKey: .loot)
    }

    var isFair: Bool {
        guard monster != nil || loot != nil || coins > 0 else { return false }
        guard (0...Self.coinSizes.max()!).contains(coins) else { return false }
        guard let m = monster else { return true }
        return (1...Self.maxLevel).contains(m.level) && m.attackUps >= 0 && m.healthUps >= 0
            && m.attackUps + m.healthUps < m.level
            && Monster.Gear.allCases.allSatisfy { (0...Monster.forgeLimit).contains(m.forged($0)) }
            && (0...Monster.generationLimit).contains(m.generation)
            && m.name.count <= Monster.nameLimit
    }
}

extension SaveGame {
    /// Your fighter stays, and a stolen echo has to come home before a monster can travel.
    public func canGive(_ index: Int) -> Bool {
        monsters.indices.contains(index) && index != active && !monsters[index].isSilent && monsters[index].level <= Gift.maxLevel
    }

    // Wrapping takes it out of your save. If sending fails, `receive` puts it back.
    public mutating func wrap(monster index: Int) -> Gift? {
        canGive(index) ? Gift(monster: letGo(index)) : nil
    }

    public mutating func wrap(coins amount: Int) -> Gift? {
        guard Gift.coinSizes.contains(amount), coins >= amount else { return nil }
        pay(amount)
        return Gift(coins: amount)
    }

    public mutating func wrap(_ loot: Loot) -> Gift? {
        guard has(loot) > 0 else { return nil }
        drop(loot, 1)
        return Gift(loot: loot)
    }

    /// Opens a gift. A monster waits inside an egg.
    public mutating func receive(_ gift: Gift) -> String {
        if let m = gift.monster {
            keep(Egg(m))
            return "There's an egg inside, and something in it is already moving. Hatch it from home!"
        }
        if let loot = gift.loot {
            pickUp(loot)
            return "Inside: \(loot.name)! \(loot.about)"
        }
        earn(coins: gift.coins)
        return "Inside: \(gift.coins) coins!"
    }

    /// It didn't get sent, so everything goes back where it was.
    public mutating func putBack(_ gift: Gift) {
        if let m = gift.monster { takeBack(m) }
        if let loot = gift.loot { drop(loot, -1) }
        earn(coins: gift.coins)
    }
}

/// The same checks as firebase/firestore.rules, so the app can explain before the server refuses.
public enum ChatRules {
    public static let longestMessage = 500
    /// Hidden once this many people report it.
    public static let flagsToHide = 3

    private static let badWords = #"(?s).*\b(fuck\w*|motherfuck\w*|shit|shits|shitty|shitting|bullshit|bitch\w*|cunt\w*|nigg\w*|fag|fags|faggot\w*|retard\w*|whore\w*|slut\w*|dick|dicks|cock|cocks|pussy|pussies|ass|asshole\w*|bastard\w*|piss|pissed|pissing)\b.*"#

    public static func isClean(_ text: String) -> Bool {
        text.lowercased().range(of: badWords, options: .regularExpression) == nil
    }

    /// "Leo Productions", "leo_productions" and "LeoProductions" are the same name, so nobody can take a lookalike.
    public static func key(forName name: String) -> String {
        name.lowercased().filter { $0 != " " && $0 != "_" }
    }

    /// What's wrong with a name, or nil if it's fine.
    public static func problem(withName name: String) -> String? {
        let low = key(forName: name)
        if name.range(of: "^[A-Za-z0-9]+([ _][A-Za-z0-9]+)*$", options: .regularExpression) == nil || name.count > 20 || low.count < 3 {
            return "Use 3 to 20 letters and numbers. Single spaces are fine."
        }
        let staff = ["admin", "moderator", "developer", "monsterecho", "echoassistant", "official", "staff", "support"]
        if staff.contains(where: low.contains) || ["dev", "mod", "leonardo"].contains(low) || !isClean(low)
            || !isClean(name.replacingOccurrences(of: "_", with: " ")) {
            return "That name isn't allowed. Please pick another."
        }
        return nil
    }
}
