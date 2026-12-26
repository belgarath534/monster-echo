import Foundation

/// Things you find while walking around.
public enum Loot: String, Codable, CaseIterable, Sendable {
    // For battles. Using one doesn't take your turn.
    case energyBerry, hotPepper, smokePuff, megaPotion
    // For any time
    case echoCandy, luckyChime
    // To sell
    case whisperLeaf, moonPearl, emberStone, ancientCoin

    public enum Use: Sendable { case battle, anytime, sell }

    public var use: Use {
        switch self {
        case .energyBerry, .hotPepper, .smokePuff, .megaPotion: return .battle
        case .echoCandy, .luckyChime: return .anytime
        case .whisperLeaf, .moonPearl, .emberStone, .ancientCoin: return .sell
        }
    }

    public var name: String {
        switch self {
        case .energyBerry: return "Energy Berry"
        case .hotPepper: return "Hot Pepper"
        case .smokePuff: return "Smoke Puff"
        case .megaPotion: return "Mega Potion"
        case .echoCandy: return "Echo Candy"
        case .luckyChime: return "Lucky Chime"
        case .whisperLeaf: return "Whisper Leaf"
        case .moonPearl: return "Moon Pearl"
        case .emberStone: return "Ember Stone"
        case .ancientCoin: return "Ancient Coin"
        }
    }

    public var about: String {
        switch self {
        case .energyBerry: return "Fills up your energy in a battle."
        case .hotPepper: return "Charges your next attack."
        case .smokePuff: return "The wild monster can't see you, and misses its next turn."
        case .megaPotion: return "Gives back all of your health in a battle."
        case .echoCandy: return "Your monster gains a level."
        case .luckyChime: return "Rare monsters come much more often on your next \(SaveGame.chimeSteps) walks."
        case .whisperLeaf, .moonPearl, .emberStone, .ancientCoin: return "The shop buys these."
        }
    }

    public var price: Int {
        switch self {
        case .whisperLeaf: return 12
        case .moonPearl: return 18
        case .emberStone: return 25
        case .ancientCoin: return 75
        default: return 0
        }
    }

    /// How often it turns up lying around, and in chests.
    var odds: (ground: Int, chest: Int) {
        switch self {
        case .energyBerry, .hotPepper, .smokePuff: return (12, 8)
        case .megaPotion: return (5, 14)
        case .echoCandy: return (2, 14)
        case .luckyChime: return (3, 12)
        case .ancientCoin: return (4, 25)
        case .whisperLeaf, .moonPearl, .emberStone: return (40, 0)
        }
    }

    static func random<R: RandomNumberGenerator>(in place: Place, chest: Bool, using rng: inout R) -> Loot {
        let local: Loot = place == .woods ? .whisperLeaf : place == .lake ? .moonPearl : .emberStone
        let choices = allCases.filter { $0 == local || ![.whisperLeaf, .moonPearl, .emberStone].contains($0) }
        let weights = choices.map { chest ? $0.odds.chest : $0.odds.ground }
        var roll = Int.random(in: 0..<weights.reduce(0, +), using: &rng)
        for (choice, weight) in zip(choices, weights) {
            roll -= weight
            if roll < 0 { return choice }
        }
        return local
    }
}

/// Listen to a song of fire, water and plant sounds, then echo it back. Opens chests and makes friends.
public struct EchoSong: Equatable, Sendable {
    public enum Answer: Sendable { case right, finished, wrong }

    public let notes: [Element]
    public private(set) var answered = 0

    public init<R: RandomNumberGenerator>(length: Int, using rng: inout R) {
        notes = (0..<length).map { _ in Element.allCases.randomElement(using: &rng)! }
    }

    /// The same song, not answered yet.
    public var fromTheStart: EchoSong {
        var s = self
        s.answered = 0
        return s
    }

    public mutating func answer(_ note: Element) -> Answer {
        guard answered < notes.count, notes[answered] == note else { return .wrong }
        answered += 1
        return answered == notes.count ? .finished : .right
    }
}
