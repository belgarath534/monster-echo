import Foundation

/// Everything that's saved, and everything that can happen outside a battle.
public struct SaveGame: Codable, Equatable, Sendable {
    public private(set) var monsters: [Monster] = []
    /// Which of your monsters fights.
    public private(set) var active = 0
    public private(set) var eggs: [Egg] = []
    /// An egg from breeding, kept warm until you've won enough fights.
    public private(set) var nest: Nest?

    public private(set) var wins = 0
    public private(set) var losses = 0
    /// Losses in a row, up to the next level they teach.
    private var lossStreak = 0
    private var placeWins: [String: Int] = [:]
    private var bossesBeaten: [String] = []

    public private(set) var coins = 0
    public private(set) var orbs = 0
    public private(set) var potions = 0
    public private(set) var echoStones = 0
    private var bag: [String: Int] = [:]
    /// Walks left with better odds of meeting a rare.
    public private(set) var chimeLeft = 0
    public static let chimeSteps = 15
    /// Jars of nothing from the strange merchant. Three make something.
    var jars = 0
    /// Walks since the merchant was last around.
    private var sinceMerchant = 0

    /// The next dungeon floor to beat, the deepest one beaten, and how many times an Echo Stone took you back.
    public private(set) var floor = 1
    public private(set) var deepest = 0
    public private(set) var trips = 0

    /// The next arena rank to fight for.
    public private(set) var rank = 1
    /// Decides who's waiting in the arena.
    private(set) var arenaSeed = UInt64.random(in: 0..<1_000_000)
    /// How often you've helped each neighbor.
    var helped: [String: Int] = [:]
    /// Monsters swapped with Tobin.
    private(set) var swaps = 0

    /// Times you've beaten the man with no echo.
    public private(set) var quietWins = 0
    /// Fights left with the shrine's blessing, and the day you got it.
    public private(set) var blessedLeft = 0
    private(set) var blessedDay = ""

    private var seen: [String] = []
    private var owned: [String] = []

    private(set) var questDay = ""
    public private(set) var quests: [Quest] = []

    /// Good things that just happened, waiting to be told. Not saved.
    private var news: [String] = []

    public struct Nest: Codable, Equatable, Sendable {
        let egg: Egg
        public internal(set) var winsLeft: Int
    }

    public static let lossesForLevel = 2
    static let rareOdds = 25
    public static let nestWins = 3

    public init() { coins = 50 }

    /// Takes everything that's waiting to be told.
    public mutating func takeNews() -> [String] {
        defer { news = [] }
        return news
    }

    // MARK: Loading, also from older versions

    private enum Keys: String, CodingKey {
        case version, monsters, active, eggs, nest, wins, losses, lossStreak, placeWins, bossesBeaten
        case coins, orbs, potions, echoStones, floor, deepest, trips, seen, owned, questDay, quests, bag, chimeLeft, jars, sinceMerchant, rank, arenaSeed, helped, swaps, quietWins, blessedLeft, blessedDay
        case monster, egg   // older versions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        func get<T: Decodable>(_ key: Keys, or other: T) throws -> T { try c.decodeIfPresent(T.self, forKey: key) ?? other }
        monsters = try c.decodeIfPresent([Monster].self, forKey: .monsters)
            ?? c.decodeIfPresent(Monster.self, forKey: .monster).map { [$0] } ?? []
        active = try get(.active, or: 0)
        if !monsters.indices.contains(active) { active = 0 }
        eggs = try c.decodeIfPresent([Egg].self, forKey: .eggs) ?? c.decodeIfPresent(Egg.self, forKey: .egg).map { [$0] } ?? []
        nest = try c.decodeIfPresent(Nest.self, forKey: .nest)
        wins = try get(.wins, or: 0)
        losses = try get(.losses, or: 0)
        lossStreak = try get(.lossStreak, or: 0)
        placeWins = try get(.placeWins, or: [:])
        bossesBeaten = try get(.bossesBeaten, or: [])
        coins = try get(.coins, or: 50)
        orbs = try get(.orbs, or: 0)
        potions = try get(.potions, or: 0)
        echoStones = try get(.echoStones, or: 0)
        bag = try get(.bag, or: [:])
        chimeLeft = try get(.chimeLeft, or: 0)
        jars = try get(.jars, or: 0)
        sinceMerchant = try get(.sinceMerchant, or: 0)
        rank = max(1, try get(.rank, or: 1))
        arenaSeed = try get(.arenaSeed, or: arenaSeed)
        helped = try get(.helped, or: [:])
        swaps = try get(.swaps, or: 0)
        quietWins = try get(.quietWins, or: 0)
        blessedLeft = try get(.blessedLeft, or: 0)
        blessedDay = try get(.blessedDay, or: "")
        floor = max(1, try get(.floor, or: 1))
        deepest = try get(.deepest, or: 0)
        trips = try get(.trips, or: 0)
        seen = try get(.seen, or: [])
        owned = try get(.owned, or: [])
        questDay = try get(.questDay, or: "")
        quests = try get(.quests, or: [])

        if try get(.version, or: 1) < 2 {
            // Before 0.6 monsters had no sex: take turns, so the ones you have can breed.
            var turns: [Species: Int] = [:]
            for i in monsters.indices {
                let s = monsters[i].species
                monsters[i].sex = turns[s, default: 0] % 2 == 0 ? .female : .male
                turns[s, default: 0] += 1
                note(&owned, s)
                note(&seen, s)
            }
            if !monsters.isEmpty {
                coins = 200
                orbs = 3
                news.append("Welcome back! For testing early, here are 200 coins and 3 orbs.")
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(2, forKey: .version)
        try c.encode(monsters, forKey: .monsters)
        try c.encode(active, forKey: .active)
        try c.encode(eggs, forKey: .eggs)
        try c.encodeIfPresent(nest, forKey: .nest)
        try c.encode(wins, forKey: .wins)
        try c.encode(losses, forKey: .losses)
        try c.encode(lossStreak, forKey: .lossStreak)
        try c.encode(placeWins, forKey: .placeWins)
        try c.encode(bossesBeaten, forKey: .bossesBeaten)
        try c.encode(coins, forKey: .coins)
        try c.encode(orbs, forKey: .orbs)
        try c.encode(potions, forKey: .potions)
        try c.encode(echoStones, forKey: .echoStones)
        try c.encode(bag, forKey: .bag)
        try c.encode(chimeLeft, forKey: .chimeLeft)
        try c.encode(jars, forKey: .jars)
        try c.encode(sinceMerchant, forKey: .sinceMerchant)
        try c.encode(rank, forKey: .rank)
        try c.encode(arenaSeed, forKey: .arenaSeed)
        try c.encode(helped, forKey: .helped)
        try c.encode(swaps, forKey: .swaps)
        try c.encode(quietWins, forKey: .quietWins)
        try c.encode(blessedLeft, forKey: .blessedLeft)
        try c.encode(blessedDay, forKey: .blessedDay)
        try c.encode(floor, forKey: .floor)
        try c.encode(deepest, forKey: .deepest)
        try c.encode(trips, forKey: .trips)
        try c.encode(seen, forKey: .seen)
        try c.encode(owned, forKey: .owned)
        try c.encode(questDay, forKey: .questDay)
        try c.encode(quests, forKey: .quests)
    }

    // MARK: Your monsters

    public var monster: Monster? { monsters.indices.contains(active) ? monsters[active] : nil }

    public mutating func choose(_ index: Int) {
        if monsters.indices.contains(index) { active = index }
    }

    @discardableResult
    public mutating func upgrade(_ skill: Monster.Skill) -> Bool {
        monsters.indices.contains(active) && monsters[active].upgrade(skill)
    }

    // MARK: Eggs

    public mutating func giveFirstEgg<R: RandomNumberGenerator>(using rng: inout R) {
        guard monsters.isEmpty && eggs.isEmpty else { return }
        let first: [Species] = [.thornling, .brinkle, .cindermaw]
        eggs = [Egg(Monster(species: first.randomElement(using: &rng)!, sex: Monster.Sex.allCases.randomElement(using: &rng)!))]
    }

    public mutating func keep(_ found: Egg) { eggs.append(found) }

    /// Hatches your oldest egg. The new monster is last in the list. It only fights right away if it's your first.
    public mutating func hatch() -> Monster? {
        guard !eggs.isEmpty else { return nil }
        let new = eggs.removeFirst().monster
        monsters.append(new)
        note(&owned, new.species)
        note(&seen, new.species)
        progress(.hatch)
        return new
    }

    public mutating func renameNewest(_ name: String) {
        if !monsters.isEmpty { monsters[monsters.count - 1].rename(name) }
    }

    /// One of the kinds given that you have the fewest of, so you don't keep hatching the same one.
    private func newEgg<R: RandomNumberGenerator>(from kinds: [Species], level: Int, using rng: inout R) -> Egg {
        func count(_ s: Species) -> Int { monsters.filter { $0.species == s }.count }
        let fewest = kinds.map(count).min()!
        let s = kinds.filter { count($0) == fewest }.randomElement(using: &rng)!
        return Egg(Monster(species: s, level: level, sex: Monster.Sex.allCases.randomElement(using: &rng)!))
    }

    // MARK: Breeding

    public enum BreedProblem: Error, Equatable, Sendable { case nestFull, needsTwo, sameSex, silent }

    /// Why these two can't have a baby, or nil if they can.
    public func breedProblem(_ a: Int, _ b: Int) -> BreedProblem? {
        if nest != nil { return .nestFull }
        guard a != b, monsters.indices.contains(a), monsters.indices.contains(b) else { return .needsTwo }
        if monsters[a].isSilent || monsters[b].isSilent { return .silent }
        return monsters[a].sex == monsters[b].sex ? .sameSex : nil
    }

    /// Puts an egg in the nest. The baby is one parent's kind, sounds like both, and may be a secret hybrid.
    public mutating func breed<R: RandomNumberGenerator>(_ a: Int, _ b: Int, using rng: inout R) -> Bool {
        guard breedProblem(a, b) == nil else { return false }
        let parents = [monsters[a], monsters[b]].shuffled(using: &rng)
        var species = parents[0].species
        if let hybrid = Species.hybrid(parents[0].element, parents[1].element), Int.random(in: 0..<4, using: &rng) == 0 {
            species = hybrid
        }
        let other = parents.map(\.element).first { $0 != species.element }
        let rares = parents.filter(\.isRare).count
        let baby = Monster(species: species,
                           level: max(1, (parents[0].level + parents[1].level) / 4),
                           sex: Monster.Sex.allCases.randomElement(using: &rng)!,
                           isRare: Int.random(in: 0..<100, using: &rng) < [2, 15, 35][rares],
                           generation: parents.map(\.generation).max()! + 1,
                           second: other ?? parents.compactMap(\.second).first { $0 != species.element },
                           cryMix: parents.map(\.species).last { $0 != species })
        nest = Nest(egg: Egg(baby), winsLeft: Self.nestWins)
        return true
    }

    // MARK: Places

    public func isOpen(_ place: Place) -> Bool { place.previous.map(hasBeatenBoss) ?? true }
    public func hasBeatenBoss(_ place: Place) -> Bool { bossesBeaten.contains(place.rawValue) }
    public func wins(in place: Place) -> Int { placeWins[place.rawValue] ?? 0 }
    public func bossIsReady(in place: Place) -> Bool { wins(in: place) >= Place.winsForBoss }

    public func explore<R: RandomNumberGenerator>(_ place: Place, weather: Weather = Weather(), using rng: inout R) -> Find {
        let roll = Double.random(in: 0..<1, using: &rng)
        if roll < 0.13 { return .quiet(place.quietMoments.randomElement(using: &rng)!) }
        if roll < 0.40 { return .loot(.random(in: place, chest: false, using: &rng)) }
        if roll < 0.52 { return .chest }
        // No eggs until you've won a fight.
        if roll < 0.58 && wins > 0 {
            return .egg(newEgg(from: place.species(in: weather), level: place.levels.lowerBound, using: &rng))
        }
        return .wild(wild(in: place, weather: weather, using: &rng))
    }

    /// Three ways to go: left, ahead and right. There's always a monster and always something else.
    public mutating func trail<R: RandomNumberGenerator>(_ place: Place, weather: Weather, using rng: inout R) -> [Find] {
        func isWild(_ f: Find) -> Bool { if case .wild = f { return true } else { return false } }
        var ways: [Find]
        repeat {
            ways = (0..<3).map { _ in explore(place, weather: weather, using: &rng) }
        } while !ways.contains(where: isWild) || ways.allSatisfy(isWild)
        if chimeLeft > 0 { chimeLeft -= 1 }
        // The strange merchant: about one walk in ten, but never two visits close together.
        sinceMerchant += 1
        if sinceMerchant > 4 && Int.random(in: 0..<8, using: &rng) == 0,
           let way = ways.indices.filter({ !isWild(ways[$0]) }).randomElement(using: &rng) {
            ways[way] = .merchant
            sinceMerchant = 0
        }
        return ways
    }

    // MARK: Paying and earning

    mutating func pay(_ price: Int) { coins -= price }

    mutating func earn(coins c: Int = 0, orbs o: Int = 0) {
        coins += c
        orbs += o
    }

    /// Removes a monster, keeping the same one fighting.
    mutating func letGo(_ index: Int) -> Monster {
        let gone = monsters.remove(at: index)
        if index < active { active -= 1 }
        return gone
    }

    mutating func takeBack(_ m: Monster) { monsters.append(m) }

    mutating func giveBackEcho(_ index: Int) { monsters[index].isSilent = false }

    mutating func bless() {
        blessedDay = questDay
        blessedLeft = Self.blessedFights
    }

    mutating func teach(_ special: Special) {
        if monsters.indices.contains(active) { monsters[active].special = special }
    }

    mutating func trade(_ index: Int, for new: Monster) {
        monsters[index] = new
        swaps += 1
        note(&owned, new.species)
        note(&seen, new.species)
    }

    mutating func loseLevel() {
        if monsters.indices.contains(active) { monsters[active].levelDown() }
    }

    mutating func addEgg<R: RandomNumberGenerator>(from kinds: [Species], rare: Bool = false, using rng: inout R) {
        let plain = newEgg(from: kinds, level: 1, using: &rng).monster
        eggs.append(Egg(Monster(species: plain.species, sex: plain.sex, isRare: rare)))
    }

    // MARK: Your bag

    public func has(_ loot: Loot) -> Int { bag[loot.rawValue] ?? 0 }

    public mutating func pickUp(_ loot: Loot) {
        bag[loot.rawValue, default: 0] += 1
        progress(.find)
    }

    mutating func drop(_ loot: Loot, _ count: Int) {
        bag[loot.rawValue] = max(0, has(loot) - count)
    }

    /// Takes one out of the bag. Echo Candy and the Lucky Chime do their thing right away.
    public mutating func use(_ loot: Loot) -> Bool {
        guard has(loot) > 0, loot.use != .sell else { return false }
        if loot == .echoCandy {
            guard monsters.indices.contains(active) else { return false }
            monsters[active].levelUp()
        }
        if loot == .luckyChime { chimeLeft += Self.chimeSteps }
        bag[loot.rawValue]! -= 1
        return true
    }

    public var saleValue: Int { Loot.allCases.reduce(0) { $0 + $1.price * has($1) } }

    /// Sells everything that's only good for selling.
    public mutating func sellAll() -> Int {
        let value = saleValue
        coins += value
        for l in Loot.allCases where l.use == .sell { bag[l.rawValue] = nil }
        return value
    }

    /// What was in the chest: coins and something good.
    public mutating func openChest<R: RandomNumberGenerator>(in place: Place, using rng: inout R) -> (coins: Int, loot: Loot) {
        let found = 15 + 10 * place.songLength + Int.random(in: 0..<15, using: &rng)
        let loot = Loot.random(in: place, chest: true, using: &rng)
        coins += found
        pickUp(loot)
        progress(.chest)
        return (found, loot)
    }

    public func song<R: RandomNumberGenerator>(in place: Place, for wild: Monster? = nil, using rng: inout R) -> EchoSong {
        EchoSong(length: place.songLength + (wild?.isRare == true ? 2 : 0), using: &rng)
    }

    /// You echoed its song. Counts like a win, without a fight: your monster learns too. A rare one always leaves an egg.
    public mutating func befriend<R: RandomNumberGenerator>(_ wild: Monster, in place: Place, using rng: inout R) -> Report {
        let report = record(.won, in: .place(place, boss: false), foe: wild, spottedRare: wild.isRare)
        progress(.friend)
        if wild.isRare { return report }
        if Int.random(in: 0..<4, using: &rng) == 0 {
            eggs.append(Egg(Monster(species: wild.species, level: place.levels.lowerBound, sex: wild.sex)))
            news.append("\(wild.species.name) trusts you with an egg!")
        } else {
            let gift = Loot.random(in: place, chest: false, using: &rng)
            pickUp(gift)
            news.append("\(wild.species.name) gives you a present: \(gift.name)!")
        }
        return report
    }

    /// About as strong as your monster, as far as this place goes. Until your first win, never the type that beats yours.
    func wild<R: RandomNumberGenerator>(in place: Place, weather: Weather = Weather(), using rng: inout R) -> Monster {
        let mine = monster?.element ?? place.element
        let out = place.species(in: weather)
        let special = out.filter { $0.needs != nil }
        func pick(_ rng: inout R) -> Species {
            if !special.isEmpty && Int.random(in: 0..<3, using: &rng) == 0 { return special.randomElement(using: &rng)! }
            return out.randomElement(using: &rng)!
        }
        var species = pick(&rng)
        // The type that beats yours shows up less, wherever you are.
        if species.element.beats == mine { species = pick(&rng) }
        if wins == 0 { while species.element.beats == mine { species = pick(&rng) } }
        let level = min(max(monster?.level ?? 1, place.levels.lowerBound), place.levels.upperBound)
        return Monster(species: species, level: level, sex: Monster.Sex.allCases.randomElement(using: &rng)!,
                       isRare: Int.random(in: 0..<(chimeLeft > 0 ? 6 : Self.rareOdds), using: &rng) == 0)
    }

    // MARK: The dungeon

    /// What you notice when a dungeon boss is ahead.
    public var bossLine: String { Guardian.at(floor: floor).line }

    public static func isBossFloor(_ floor: Int) -> Bool { floor % 10 == 0 }

    /// Each Echo Stone trip pays half as much again.
    public var tripBonus: Double { 1 + 0.5 * Double(trips) }

    public func dungeonFoe<R: RandomNumberGenerator>(using rng: inout R) -> Monster {
        let boss = Self.isBossFloor(floor)
        let kinds = Species.allCases.filter { !$0.isHybrid || floor >= 20 }
        let species = kinds.randomElement(using: &rng)!
        // Climbs faster than you gain levels, so sooner or later you hit a wall and have to get stronger.
        let level = floor * 5 / 4 + (boss ? 1 : 0)
        if boss {
            let g = Guardian.at(floor: floor)
            var m = Monster(name: g.name, species: g.species, level: level).trained(level - 1).geared(floor / 12)
            m.special = g.special
            return m
        }
        return Monster(species: species, level: level,
                       sex: Monster.Sex.allCases.randomElement(using: &rng)!,
                       isRare: Int.random(in: 0..<Self.rareOdds, using: &rng) == 0).trained(level - 1).geared(floor / 12)
    }

    public mutating func useEchoStone() -> Bool {
        guard echoStones > 0, floor > 1 else { return false }
        echoStones -= 1
        floor = 1
        trips += 1
        return true
    }

    // MARK: The arena

    public var challenger: Trainer { Trainer.at(rank: rank, seed: arenaSeed) }

    // MARK: Town

    public enum Item: CaseIterable, Sendable {
        case potion, egg, claws, armor, echoStone

        public var price: Int {
            switch self {
            case .potion: return 25
            case .egg: return 120
            case .claws, .armor: return 80
            case .echoStone: return 250
            }
        }
    }

    public func canBuy(_ item: Item) -> Bool {
        guard coins >= item.price, let m = monster else { return false }
        switch item {
        case .claws: return m.claws == 0
        case .armor: return m.armor == 0
        default: return true
        }
    }

    @discardableResult
    public mutating func buy<R: RandomNumberGenerator>(_ item: Item, using rng: inout R) -> Bool {
        guard canBuy(item) else { return false }
        coins -= item.price
        switch item {
        case .potion: potions += 1
        case .echoStone: echoStones += 1
        case .claws: monsters[active].improve(.claws)
        case .armor: monsters[active].improve(.armor)
        case .egg:
            let kinds = Place.allCases.filter(isOpen).flatMap { $0.species(in: Weather()) }
            eggs.append(newEgg(from: kinds, level: 1, using: &rng))
        }
        return true
    }

    public mutating func usePotion() -> Bool {
        guard potions > 0 else { return false }
        potions -= 1
        return true
    }

    /// What the blacksmith wants for the next upgrade, or nil if there's nothing to upgrade.
    public func forgePrice(_ gear: Monster.Gear) -> Int? {
        guard let m = monster else { return nil }
        let now = m.forged(gear)
        if now >= Monster.forgeLimit || (gear != .power && now == 0) { return nil }
        return 1 + now / 3
    }

    @discardableResult
    public mutating func forge(_ gear: Monster.Gear) -> Bool {
        guard let price = forgePrice(gear), orbs >= price else { return false }
        orbs -= price
        monsters[active].improve(gear)
        return true
    }

    // MARK: The monster book

    public func hasSeen(_ s: Species) -> Bool { seen.contains(s.rawValue) }
    public func hasOwned(_ s: Species) -> Bool { owned.contains(s.rawValue) }
    public mutating func meet(_ m: Monster) { note(&seen, m.species) }

    private func note(_ list: inout [String], _ s: Species) {
        if !list.contains(s.rawValue) { list.append(s.rawValue) }
    }

    // MARK: Daily quests

    /// Three new quests on a new day. The same day always gives the same three.
    public mutating func startDay(_ day: String) {
        guard day != questDay else { return }
        questDay = day
        var rng = SeededRandom(day.utf8.reduce(1469598103934665603) { ($0 ^ UInt64($1)) &* 1099511628211 })
        let place = Place.allCases.filter(isOpen).randomElement(using: &rng)!
        let all = [Quest(.win, goal: 5), Quest(.winIn(place), goal: 3), Quest(.floor, goal: 3), Quest(.hatch, goal: 1), Quest(.earn, goal: 150),
                   Quest(.find, goal: 6), Quest(.chest, goal: 2), Quest(.friend, goal: 2),
                   Quest(.arena, goal: 2)]
        quests = Array(all.shuffled(using: &rng).prefix(3))
    }

    private mutating func progress(_ kind: Quest.Kind, _ amount: Int = 1) {
        for i in quests.indices where quests[i].kind == kind && !quests[i].isDone {
            quests[i].progress = min(quests[i].goal, quests[i].progress + amount)
            guard quests[i].isDone else { continue }
            coins += Quest.reward
            news.append("Quest done: \(quests[i].text). \(Quest.reward) coins!")
            if quests.allSatisfy(\.isDone) {
                orbs += 1
                news.append("That's all three quests today. You get an orb!")
            }
        }
    }

    // MARK: After a battle

    public struct Report: Equatable, Sendable {
        public var leveled = false
        public var evolved = false
    }

    /// Saves how a battle went. What there is to tell is in the news.
    @discardableResult
    public mutating func record(_ outcome: Battle.Outcome, in venue: Venue, foe: Monster, spottedRare: Bool = false) -> Report {
        guard monsters.indices.contains(active) else { return Report() }
        let before = monsters[active].stage
        if blessedLeft > 0 { blessedLeft -= 1 }
        var report = Report()
        if outcome == .won {
            wins += 1
            lossStreak = 0
            report.leveled = true
        } else {
            losses += 1
            lossStreak += 1
            // Losing teaches too, so nobody gets stuck.
            if lossStreak >= Self.lossesForLevel {
                lossStreak = 0
                report.leveled = true
            }
        }
        if report.leveled { monsters[active].levelUp() }
        report.evolved = monsters[active].stage != before
        if venue == .quietMan && outcome == .lost && !monsters[active].isSilent {
            monsters[active].isSilent = true
            news.append("He opens a jar. \(monsters[active].name) opens its mouth, and nothing comes out. He has its echo. "
                + "Beat him to get it back, or sing for it at the shrine.")
        }
        guard outcome == .won else { return report }

        let boss: Bool
        var pay = Double(8 + 2 * foe.level)
        var foundOrbs = 0
        switch venue {
        case .place(let place, let isBoss):
            boss = isBoss
            let wasReady = bossIsReady(in: place)
            placeWins[place.rawValue, default: 0] += 1
            progress(.winIn(place))
            if boss {
                let first = !hasBeatenBoss(place)
                pay += first ? 60 : 20
                foundOrbs = first ? 3 : 1
                if first {
                    bossesBeaten.append(place.rawValue)
                    let next = Place.allCases.first { $0.previous == place }
                    news.append(next.map { "You beat \(place.boss.name)! \($0.name) is now open." }
                        ?? "You beat \(place.boss.name), the last boss up here! How deep can you go in the dungeon?")
                }
            } else if !wasReady && bossIsReady(in: place) {
                news.append("Something big is awake. The boss of \(place.name) is ready for you.")
            }
        case .dungeon(let cleared):
            boss = Self.isBossFloor(cleared)
            if boss { pay += 40 }
            pay *= tripBonus
            foundOrbs = boss ? Int((Double(1 + cleared / 10) * tripBonus).rounded()) : cleared % 5 == 0 ? 1 : 0
            floor = max(floor, cleared + 1)
            if cleared > deepest { deepest = cleared }
            progress(.floor)
        case .quietMan:
            boss = true
            pay += 100
            foundOrbs = 3 + quietWins
            news.append(QuietMan.beaten[min(quietWins, QuietMan.beaten.count - 1)])
            quietWins += 1
            for i in silentMonsters {
                giveBackEcho(i)
                news.append("\(monsters[i].name) has its echo back!")
            }
            if quietManIsGone {
                eggs.append(Egg(Monster(species: Species.allCases.filter(\.isHybrid)[wins % 3], isRare: true)))
                news.append("You pick up the last jar. It isn't a jar. It's an egg.")
            }
        case .arena(let won):
            boss = Trainer.isChampion(won)
            pay = pay * 1.5 + (boss ? 50 : 0)
            foundOrbs = boss ? 2 : 0
            rank = max(rank, won + 1)
            progress(.arena)
            news.append("You're arena rank \(rank) now.\(boss ? " Champion! The whole arena is shouting your name." : "")")
        }
        let earned = Int(pay)
        coins += earned
        orbs += foundOrbs
        news.insert("You get \(earned) coins\(foundOrbs == 0 ? "" : " and \(foundOrbs) \(foundOrbs == 1 ? "orb" : "orbs")").", at: 0)
        progress(.win)
        progress(.earn, earned)
        if spottedRare && foe.isRare {
            eggs.append(Egg(Monster(species: foe.species, level: max(1, foe.level / 2), sex: foe.sex, isRare: true)))
            news.append("The rare \(foe.species.name) left you an egg!")
        }
        if var n = nest {
            n.winsLeft -= 1
            if n.winsLeft <= 0 {
                eggs.append(n.egg)
                nest = nil
                news.append("The egg in your nest is ready to hatch!")
            } else {
                nest = n
            }
        }
        return report
    }
}

public struct Quest: Codable, Equatable, Sendable {
    public enum Kind: Codable, Equatable, Sendable { case win, winIn(Place), floor, hatch, earn, find, chest, friend, arena }

    let kind: Kind
    public let goal: Int
    public internal(set) var progress = 0
    public static let reward = 40

    init(_ kind: Kind, goal: Int) {
        self.kind = kind
        self.goal = goal
    }

    public var isDone: Bool { progress >= goal }

    public var text: String {
        switch kind {
        case .win: return "Win \(goal) fights"
        case .winIn(let place): return "Win \(goal) fights in \(place.name)"
        case .floor: return "Clear \(goal) dungeon floors"
        case .hatch: return "Hatch an egg"
        case .find: return "Find \(goal) items"
        case .chest: return "Open \(goal) chests"
        case .friend: return "Befriend \(goal) wild monsters"
        case .arena: return "Win \(goal) arena fights"
        case .earn: return "Earn \(goal) coins from fights"
        }
    }
}
