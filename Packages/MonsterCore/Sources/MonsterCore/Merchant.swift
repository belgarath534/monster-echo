import Foundation

/// What the strange merchant offers. He turns up at random with two of these, and you can take one.
public enum Deal: CaseIterable, Equatable, Sendable {
    case cheapEgg, freeCoins, orb, box, coinFlip, sellLevel, rareEgg, jar

    public var title: String {
        switch self {
        case .cheapEgg: return "An egg, for 1 coin"
        case .freeCoins: return "A heavy bag of coins, for nothing"
        case .orb: return "An orb, for 60 coins"
        case .box: return "A box that's breathing, for 100 coins"
        case .coinFlip: return "Flip his coin, for 50 coins"
        case .sellLevel: return "3 orbs, for one of your monster's levels"
        case .rareEgg: return "An egg that echoes, for 400 coins"
        case .jar: return "A jar of nothing, for 5 coins"
        }
    }

    public var pitch: String {
        switch self {
        case .cheapEgg: return "\"It keeps knocking. I need to sleep.\""
        case .freeCoins: return "\"Take it. Please. Don't ask whose it was.\""
        case .orb: return "\"It fell out of something big.\""
        case .box: return "\"Could be treasure. Could be a sock.\""
        case .coinFlip: return "\"Win, and I triple it. Lose, and I giggle.\""
        case .sellLevel: return "\"It won't hurt. It will just know a little less.\""
        case .rareEgg: return "\"Shh. Listen. Hear it twice?\""
        case .jar: return "\"Best nothing I've ever caught. Collect three.\""
        }
    }

    var price: Int {
        switch self {
        case .cheapEgg: return 1
        case .freeCoins, .sellLevel: return 0
        case .orb: return 60
        case .box: return 100
        case .coinFlip: return 50
        case .rareEgg: return 400
        case .jar: return 5
        }
    }

    public static let hellos = [
        "\"Oh good, you can hear me. Most people can't.\"",
        "\"You again! Or is this the first time? Don't tell me.\"",
        "\"Clap your hands. Hear the echo? Now watch me clap.\" Nothing.",
        "\"I used to have a shop. It was hungry.\"",
        "\"Two things today. One of them is a good idea.\"",
    ]
    public static let goodbyes = [
        "You blink, and he's gone. His steps make no sound.",
        "\"Lovely. Terrible. Goodbye.\" And he's gone.",
        "He walks away, and nothing echoes.",
    ]
}

extension SaveGame {
    /// Two different offers, and always one you can take.
    public func deals<R: RandomNumberGenerator>(using rng: inout R) -> [Deal] {
        var two: [Deal]
        repeat { two = Array(Deal.allCases.shuffled(using: &rng).prefix(2)) } while !two.contains(where: canTake)
        return two
    }

    public func canTake(_ deal: Deal) -> Bool {
        deal == .sellLevel ? (monster?.level ?? 0) > 1 : coins >= deal.price
    }

    /// Pays, and says what you got. Nil if you can't pay.
    public mutating func take<R: RandomNumberGenerator>(_ deal: Deal, in place: Place, using rng: inout R) -> String? {
        guard canTake(deal) else { return nil }
        pay(deal.price)
        switch deal {
        case .cheapEgg:
            addEgg(from: place.species(in: Weather()), using: &rng)
            return "You have an egg. It knocks back when you tap it."
        case .freeCoins:
            let found = Int.random(in: 40...400, using: &rng)
            earn(coins: found)
            return "\(found) coins! They're a little bit warm."
        case .orb:
            earn(orbs: 1)
            return "An orb! It hums, but only when you're not listening."
        case .box:
            switch Int.random(in: 0..<10, using: &rng) {
            case 0:
                earn(coins: 1000)
                return "The box is full of gold! 1000 coins!"
            case 1...2:
                earn(orbs: 3)
                return "3 orbs roll out of the box!"
            case 3...5:
                pickUp(.echoCandy)
                return "The box coughs up an Echo Candy!"
            case 6...7:
                pickUp(.megaPotion)
                return "A Mega Potion! The box stops breathing."
            default:
                return "It's a sock. Just one. It's still warm."
            }
        case .coinFlip:
            guard Bool.random(using: &rng) else { return "He looks at the coin, giggles, and keeps your money." }
            earn(coins: 150)
            return "You win! 150 coins. He looks proud of you."
        case .sellLevel:
            loseLevel()
            earn(orbs: 3)
            return "3 orbs! \(monster?.name ?? "Your monster") is level \(monster?.level ?? 1) now, and tilts its head at you."
        case .rareEgg:
            addEgg(from: place.species(in: Weather()), rare: true, using: &rng)
            return "You have a rare egg! It echoes when it moves."
        case .jar:
            jars += 1
            if jars % 3 == 0 {
                addEgg(from: Species.allCases.filter(\.isHybrid), using: &rng)
                return "That's three jars. They start to hum together, they crack, and inside there's an egg. It's not from anywhere."
            }
            return "A jar of nothing. You have \(jars % 3) of 3. It's heavier than it should be."
        }
    }
}
