import XCTest
@testable import MonsterCore

private let kinds: [Element: Species] = [.fire: .cindermaw, .water: .brinkle, .plant: .thornling]

final class MonsterCoreTests: XCTestCase {
    private func m(_ e: Element, _ level: Int = 1) -> Monster { Monster(species: kinds[e]!, level: level) }

    private func newGame(_ e: Element) -> SaveGame {
        var save = SaveGame()
        save.keep(Egg(m(e)))
        _ = save.hatch()
        return save
    }

    private func finish(_ battle: Battle, _ player: (Battle) -> Move) -> Battle {
        var b = battle, turns = 0
        while b.outcome == nil && turns < 500 { _ = b.take(player(b)); turns += 1 }
        XCTAssertNotNil(b.outcome)
        return b
    }

    // MARK: Battles

    func testElementsGoInACircle() {
        for e in Element.allCases {
            XCTAssertEqual(e.multiplier(against: e), 1)
            XCTAssertGreaterThan(e.multiplier(against: e.beats), 1)
            XCTAssertLessThan(e.beats.multiplier(against: e), 1)
            XCTAssertEqual(e.beats.beats.beats, e)
        }
    }

    func testEveryBattleEndsWithOneMonsterDown() {
        for a in Element.allCases { for b in Element.allCases { for level in [1, 8, 40] { for seed in 0..<40 {
            let end = finish(Battle(mine: m(a, level), wild: m(b, level), rng: SeededRandom(UInt64(seed))), Robot.move)
            XCTAssertEqual(end.outcome == .won, end.wildHP == 0)
            XCTAssertEqual(end.outcome == .lost, end.myHP == 0)
        } } } }
    }

    /// Real people don't play like the robot. Every way of playing has to have a decent chance against the same monster.
    func testEveryWayOfPlayingIsFair() {
        var dice = SeededRandom(8)
        let styles: [(String, (Battle) -> Move)] = [
            ("power first", Robot.move),
            ("auto", Robot.auto),
            ("strike only", { _ in .strike }),
            ("strike or block", { _ in Bool.random(using: &dice) ? .strike : .block }),
            ("anything", { b in
                let move = [Move.strike, .power, .block].randomElement(using: &dice)!
                return move == .power && b.myEnergy == 0 ? .strike : move
            }),
        ]
        for (name, style) in styles { for (what, wild, boss) in [("same", Element.plant, false), ("bad type", .fire, false), ("boss", .plant, true)] {
            let won = (0..<1000).filter {
                finish(Battle(mine: m(.plant, 5), wild: m(wild, 5), isBoss: boss, rng: SeededRandom(UInt64($0))), style).outcome == .won
            }.count
            print("STYLE \(name), \(what): \(won / 10)% won")
            if what == "same" { XCTAssertGreaterThan(won, 450, name); XCTAssertLessThan(won, 970, name) }
        } }
    }

    func testPowerMovesNeedEnergyAndCostNoTurnWithoutIt() {
        var b = Battle(mine: m(.water, 30), wild: m(.water, 30), rng: SeededRandom(3))
        XCTAssertTrue(b.take(.second).isEmpty)   // it has none
        for _ in 0..<Battle.startEnergy { _ = b.take(.power) }
        let before = (b.myHP, b.wildHP)
        XCTAssertEqual(b.take(.power).count, 1)
        XCTAssertEqual(b.myHP, before.0)
        XCTAssertEqual(b.wildHP, before.1)
        _ = b.take(.block)
        XCTAssertEqual(b.myEnergy, 1)
    }

    func testPotionHealsButNeverOverfills() {
        var b = Battle(mine: m(.fire, 10), wild: m(.fire, 10), rng: SeededRandom(1))
        XCTAssertTrue(b.drinkPotion()[0].text.contains(" 0 health"))
        for _ in 0..<3 where b.outcome == nil { _ = b.take(.strike) }
        let before = b.myHP
        let beats = b.drinkPotion()
        XCTAssertGreaterThan(beats[0].mineHP, before)
        XCTAssertLessThanOrEqual(beats[0].mineHP, b.myMonster.maxHP)
    }

    func testCallingOutARare() {
        let rare = Monster(species: .barkhound, isRare: true)
        var b = Battle(mine: m(.fire), wild: rare, rng: SeededRandom(1))
        XCTAssertFalse(b.opening().contains { $0.text.lowercased().contains("rare") }, "The opening gives it away")
        XCTAssertEqual(b.callRare().count, 1)
        XCTAssertTrue(b.spottedRare)
        XCTAssertTrue(b.callRare().isEmpty)
        var c = Battle(mine: m(.fire), wild: Monster(species: .barkhound), rng: SeededRandom(1))
        XCTAssertGreaterThan(c.callRare().count, 1)
        XCTAssertFalse(c.spottedRare)
    }

    func testAutoUsesTheBetterPowerMove() {
        let baby = Monster(species: .thornling, second: .water)
        var b = Battle(mine: baby, wild: m(.fire), rng: SeededRandom(1))
        _ = b.take(.block)
        XCTAssertEqual(Robot.auto(in: b), .second)
    }

    // MARK: Monsters

    func testNamesAndStages() {
        XCTAssertEqual(Monster(name: "  Big   Red ", species: .cindermaw).name, "Big Red")
        XCTAssertEqual(Monster(name: "   ", species: .thornling).name, "Thornling")
        XCTAssertEqual(Monster(name: String(repeating: "a", count: 99), species: .brinkle).name.count, Monster.nameLimit)
        XCTAssertEqual([7, 8, 19, 20].map { m(.fire, $0).stage }, [.young, .grown, .grown, .elder])
        XCTAssertGreaterThan(m(.fire, 8).maxHP - m(.fire, 7).maxHP, m(.fire, 7).maxHP - m(.fire, 6).maxHP)
    }

    func testEverySpeciesCanBeFound() {
        for s in Species.allCases {
            if let home = s.home {
                XCTAssertTrue(home.species(in: Weather(night: true, rain: true)).contains(s))
                XCTAssertEqual(home.species(in: Weather()).contains(s), s.needs == nil)
            } else {
                XCTAssertTrue(s.isHybrid)
            }
        }
        for place in Place.allCases { XCTAssertGreaterThanOrEqual(place.species(in: Weather()).count, 2) }
    }

    func testThereAre40KindsSpreadOut() {
        XCTAssertEqual(Species.allCases.count, 40)
        XCTAssertEqual(Set(Species.allCases.map(\.about)).count, 40)
        for place in Place.allCases {
            // Every place has all three types, by day and in dry weather.
            XCTAssertEqual(Set(place.species(in: Weather()).map(\.element)).count, 3, place.name)
        }
    }

    func testSkillPoints() throws {
        var x = m(.plant, 3)
        XCTAssertEqual(x.skillPoints, 2)
        XCTAssertTrue(x.upgrade(.health))
        XCTAssertTrue(x.upgrade(.attack))
        XCTAssertFalse(x.upgrade(.attack))
        XCTAssertEqual(try JSONDecoder().decode(Monster.self, from: JSONEncoder().encode(x)), x)
    }

    // MARK: Places

    func testUntilYourFirstWinNoWildMonsterIsStrongAgainstYoursAndThereAreNoEggs() {
        var rng = SeededRandom(9)
        for e in Element.allCases {
            let save = newGame(e)
            for _ in 0..<300 {
                switch save.explore(.woods, weather: Weather(night: true, rain: true), using: &rng) {
                case .wild(let w): XCTAssertNotEqual(w.element.beats, e)
                case .egg: XCTFail("An egg before the first win")
                case .quiet, .loot, .chest, .merchant: break
                }
            }
        }
    }

    func testEggsAreAKindYouHaveFewestOf() {
        var rng = SeededRandom(11)
        var save = newGame(.water)
        save.record(.won, in: .place(.woods, boss: false), foe: m(.plant))
        let woods = Place.woods.species(in: Weather())
        for _ in 0..<(woods.count * 3) {
            while true {
                if case .egg(let egg) = save.explore(.woods, using: &rng) { save.keep(egg); break }
            }
            _ = save.hatch()
        }
        for s in woods { XCTAssertEqual(save.monsters.filter { $0.species == s }.count, 3) }
    }

    func testPlacesOpenInOrder() {
        var save = newGame(.fire)
        let boss = Place.woods.boss
        XCTAssertEqual(Place.allCases.filter(save.isOpen), [.woods])
        for _ in 0..<Place.winsForBoss { save.record(.won, in: .place(.woods, boss: false), foe: m(.plant)) }
        XCTAssertTrue(save.bossIsReady(in: .woods))
        XCTAssertTrue(save.takeNews().contains { $0.contains("Something big") })
        save.record(.lost, in: .place(.woods, boss: true), foe: boss)
        XCTAssertFalse(save.isOpen(.lake))
        save.record(.won, in: .place(.woods, boss: true), foe: boss)
        XCTAssertTrue(save.takeNews().contains { $0.contains("Moonlit Lake is now open") })
        XCTAssertTrue(save.isOpen(.lake))
        XCTAssertFalse(save.isOpen(.caves))
        XCTAssertEqual(save.orbs, 3)
        save.record(.won, in: .place(.woods, boss: true), foe: boss)
        XCTAssertEqual(save.orbs, 4)
    }

    func testLosingTwiceTeachesALevel() {
        var save = newGame(.water)
        let foe = m(.plant)
        XCTAssertFalse(save.record(.lost, in: .place(.woods, boss: true), foe: foe).leveled)
        XCTAssertTrue(save.record(.lost, in: .dungeon(floor: 1), foe: foe).leveled)
        XCTAssertEqual(save.monster?.level, 2)
    }

    // MARK: Town

    func testShopAndBlacksmith() {
        var rng = SeededRandom(1)
        var save = newGame(.fire)
        XCTAssertFalse(save.buy(.claws, using: &rng))
        XCTAssertTrue(save.buy(.potion, using: &rng))
        XCTAssertEqual(save.coins, 25)
        XCTAssertTrue(save.usePotion())
        XCTAssertFalse(save.usePotion())
        for _ in 0..<60 { save.record(.won, in: .place(.woods, boss: true), foe: m(.plant, 5)) }
        XCTAssertNil(save.forgePrice(.claws), "No claws to upgrade yet")
        XCTAssertTrue(save.buy(.claws, using: &rng))
        XCTAssertFalse(save.buy(.claws, using: &rng), "Only one pair")
        let attack = save.monster!.attack
        var spent = 0
        while let price = save.forgePrice(.claws), save.forge(.claws) { spent += price }
        XCTAssertEqual(save.monster!.claws, Monster.forgeLimit)
        XCTAssertGreaterThan(save.monster!.attack, attack)
        XCTAssertEqual(save.orbs, 62 - spent)
        XCTAssertTrue(save.buy(.egg, using: &rng))
        XCTAssertEqual(save.eggs.count, 1)
    }

    // MARK: Breeding

    func testBreeding() {
        var rng = SeededRandom(5)
        var hybrids = 0, seconds = 0
        for _ in 0..<400 {
            var save = SaveGame()
            for x in [Monster(species: .cindermaw, level: 12, sex: .female), Monster(species: .brinkle, level: 12, sex: .male), m(.plant)] {
                save.keep(Egg(x)); _ = save.hatch()
            }
            XCTAssertEqual(save.breedProblem(0, 0), .needsTwo)
            XCTAssertEqual(save.breedProblem(0, 2), .sameSex)
            XCTAssertTrue(save.breed(0, 1, using: &rng))
            XCTAssertEqual(save.breedProblem(0, 1), .nestFull)
            for _ in 0..<SaveGame.nestWins {
                XCTAssertTrue(save.eggs.isEmpty)
                save.record(.won, in: .place(.woods, boss: false), foe: m(.plant))
            }
            XCTAssertNil(save.nest)
            let baby = save.hatch()!
            XCTAssertTrue([.cindermaw, .brinkle, .steamhorn].contains(baby.species))
            XCTAssertNotNil(baby.cryMix)
            XCTAssertNotEqual(baby.cryMix, baby.species)
            XCTAssertNotEqual(baby.second, baby.element)
            XCTAssertEqual(baby.generation, 1)
            XCTAssertEqual(baby.level, 6)
            if baby.species == .steamhorn { hybrids += 1 }
            if baby.second != nil { seconds += 1 }
        }
        XCTAssertTrue((60...140).contains(hybrids), "\(hybrids)")
        XCTAssertEqual(seconds, 400)
    }

    // MARK: Dungeon

    func testEchoStone() {
        var save = newGame(.fire)
        XCTAssertFalse(save.useEchoStone())
        for f in 1...12 { save.record(.won, in: .dungeon(floor: f), foe: m(.plant, f)) }
        XCTAssertEqual(save.floor, 13)
        save.record(.lost, in: .dungeon(floor: 13), foe: m(.plant))
        XCTAssertEqual(save.floor, 13, "Try the same floor again")
        var rng = SeededRandom(1)
        XCTAssertTrue(save.buy(.echoStone, using: &rng))
        XCTAssertTrue(save.useEchoStone())
        XCTAssertEqual(save.floor, 1)
        XCTAssertEqual(save.deepest, 12)
        XCTAssertEqual(save.tripBonus, 1.5)
    }

    /// One monster, auto battle, spending everything it earns: it has to keep getting deeper, with some walls on the way.
    func testTheDungeonCanBeClimbed() {
        for e in Element.allCases {
            var fights = 0, lost = 0, at10 = 0, at30 = 0
            for seed in 0..<40 {
                var rng = SeededRandom(UInt64(seed))
                var save = newGame(e)
                while save.deepest < 60 && fights < 40 * 400 {
                    spend(&save, &rng)
                    let boss = SaveGame.isBossFloor(save.floor), foe = save.dungeonFoe(using: &rng)
                    let b = finish(Battle(mine: save.monster!, wild: foe, isBoss: boss, rng: SeededRandom(rng.next())), Robot.auto)
                    if b.outcome == .lost { lost += 1; if save.floor <= 10 { at10 += 1 } else if save.floor <= 30 { at30 += 1 } }
                    save.record(b.outcome!, in: .dungeon(floor: save.floor), foe: foe)
                    fights += 1
                }
                XCTAssertGreaterThanOrEqual(save.deepest, 60)
            }
            print("DUNGEON \(e): \(fights / 40) fights to floor 60, \(Double(lost) / 40) lost (\(Double(at10) / 40) by floor 10, \(Double(at30) / 40) on 11 to 30)")
            XCTAssertLessThan(at10, 40 * 7, "Too hard at the start")
            XCTAssertGreaterThan(lost - at10, 40 * 10, "No walls")
        }
    }

    private func spend(_ save: inout SaveGame, _ rng: inout SeededRandom) {
        while save.upgrade(save.monster!.attackUps <= save.monster!.healthUps ? .attack : .health) {}
        _ = save.buy(.claws, using: &rng)
        _ = save.buy(.armor, using: &rng)
        for g in Monster.Gear.allCases { save.forge(g) }
    }

    /// The robot plays every place from every first monster with only its first monster.
    func testEveryPlaceCanBeWon() {
        for e in Element.allCases {
            var total = 0, longest = 0
            for seed in 0..<100 {
                var rng = SeededRandom(UInt64(seed))
                var save = newGame(e), fights = 0
                for place in Place.allCases {
                    XCTAssertTrue(save.isOpen(place))
                    while !save.hasBeatenBoss(place) && fights < 500 {
                        spend(&save, &rng)
                        let boss = save.bossIsReady(in: place)
                        var foe = place.boss
                        if !boss {
                            guard case .wild(let w) = save.explore(place, using: &rng) else { continue }
                            foe = w
                        }
                        let b = finish(Battle(mine: save.monster!, wild: foe, isBoss: boss, rng: SeededRandom(rng.next())), Robot.move)
                        save.record(b.outcome!, in: .place(place, boss: boss), foe: foe)
                        fights += 1
                    }
                }
                XCTAssertTrue(Place.allCases.allSatisfy(save.hasBeatenBoss))
                total += fights
                longest = max(longest, fights)
            }
            print("PLACES \(e): \(total / 100) fights, \(longest) at most")
            XCTAssertLessThan(longest, 60)
        }
    }

    // MARK: Rares, book, quests

    func testSpottingARareLeavesAnEgg() {
        var save = newGame(.fire)
        let rare = Monster(species: .voltgill, level: 6, isRare: true)
        save.record(.won, in: .place(.lake, boss: false), foe: rare)
        XCTAssertTrue(save.eggs.isEmpty)
        save.record(.won, in: .place(.lake, boss: false), foe: rare, spottedRare: true)
        XCTAssertEqual(save.hatch()?.isRare, true)
    }

    func testBook() {
        var save = newGame(.fire)
        XCTAssertTrue(save.hasOwned(.cindermaw))
        XCTAssertFalse(save.hasSeen(.ashwing))
        save.meet(Monster(species: .ashwing))
        XCTAssertTrue(save.hasSeen(.ashwing))
        XCTAssertFalse(save.hasOwned(.ashwing))
    }

    func testQuests() {
        var save = newGame(.fire)
        save.startDay("2026-12-25")
        let first = save.quests
        XCTAssertEqual(first.count, 3)
        save.startDay("2026-12-25")
        XCTAssertEqual(save.quests, first)
        _ = save.takeNews()
        for f in 1...20 { save.record(.won, in: .place(.woods, boss: false), foe: m(.plant, 5)); save.record(.won, in: .dungeon(floor: f), foe: m(.plant, 5)) }
        var rng = SeededRandom(3)
        for r in 1...2 { save.record(.won, in: .arena(rank: r), foe: m(.plant)) }
        for _ in 0..<6 { _ = save.openChest(in: .woods, using: &rng); _ = save.befriend(m(.plant), in: .woods, using: &rng) }
        save.keep(Egg(m(.water)))
        _ = save.hatch()
        XCTAssertTrue(save.quests.allSatisfy(\.isDone))
        let news = save.takeNews()
        XCTAssertEqual(news.filter { $0.hasPrefix("Quest done") }.count, 3)
        XCTAssertEqual(news.filter { $0.contains("all three") }.count, 1)
        XCTAssertTrue(save.takeNews().isEmpty)
        save.startDay("2026-12-26")
        XCTAssertFalse(save.quests.contains(where: \.isDone))
    }

    // MARK: Walking around

    func testEveryTrailHasAMonsterAndSomethingElse() {
        var rng = SeededRandom(6)
        var save = newGame(.fire)
        save.record(.won, in: .place(.woods, boss: false), foe: m(.plant))
        var counts: [String: Int] = [:]
        for _ in 0..<2000 {
            let ways = save.trail(.lake, weather: Weather(), using: &rng)
            XCTAssertEqual(ways.count, 3)
            var wild = 0
            for w in ways {
                switch w {
                case .wild: wild += 1; counts["wild", default: 0] += 1
                case .egg: counts["egg", default: 0] += 1
                case .loot(let l):
                    counts["loot", default: 0] += 1
                    XCTAssertFalse([.whisperLeaf, .emberStone].contains(l), "Not from the lake")
                case .chest: counts["chest", default: 0] += 1
                case .merchant: counts["merchant", default: 0] += 1
                case .quiet: counts["quiet", default: 0] += 1
                }
            }
            XCTAssertTrue((1...2).contains(wild))
        }
        print("TRAILS \(counts.mapValues { $0 / 60 }) percent")
        XCTAssertEqual(counts.count, 6)
        XCTAssertTrue((120...240).contains(counts["merchant"]!), "\(counts["merchant"]!) visits in 2000 walks")
    }

    func testLootInBattle() {
        var b = Battle(mine: m(.fire, 10), wild: m(.fire, 10), rng: SeededRandom(1))
        while b.myEnergy > 0 { _ = b.take(.power) }
        let hp = b.myHP
        XCTAssertLessThan(hp, b.myMonster.maxHP)
        XCTAssertEqual(b.use(.energyBerry).count, 1)
        XCTAssertEqual(b.myEnergy, Battle.maxEnergy)
        XCTAssertEqual(b.myHP, hp, "Items don't take your turn")
        _ = b.use(.hotPepper)
        XCTAssertTrue(b.isCharged)
        _ = b.use(.smokePuff)
        _ = b.take(.strike)
        XCTAssertEqual(b.myHP, hp, "It misses in the smoke")
        _ = b.use(.megaPotion)
        XCTAssertEqual(b.myHP, b.myMonster.maxHP)
        XCTAssertTrue(b.use(.moonPearl).isEmpty)
    }

    func testBag() {
        var save = newGame(.fire)
        XCTAssertFalse(save.use(.echoCandy))
        save.pickUp(.echoCandy)
        XCTAssertTrue(save.use(.echoCandy))
        XCTAssertEqual(save.monster?.level, 2)
        XCTAssertEqual(save.has(.echoCandy), 0)
        save.pickUp(.moonPearl); save.pickUp(.moonPearl); save.pickUp(.hotPepper)
        XCTAssertFalse(save.use(.moonPearl))
        XCTAssertEqual(save.sellAll(), 36)
        XCTAssertEqual(save.coins, 86)
        XCTAssertEqual(save.sellAll(), 0)
        XCTAssertEqual(save.has(.hotPepper), 1)
    }

    func testLuckyChimeBringsRares() {
        var rng = SeededRandom(2), save = newGame(.fire), plain = 0, lucky = 0
        for _ in 0..<2000 { if save.wild(in: .woods, using: &rng).isRare { plain += 1 } }
        save.pickUp(.luckyChime)
        XCTAssertTrue(save.use(.luckyChime))
        for _ in 0..<2000 { if save.wild(in: .woods, using: &rng).isRare { lucky += 1 } }
        XCTAssertGreaterThan(lucky, plain * 2)
        for _ in 0..<SaveGame.chimeSteps { _ = save.trail(.woods, weather: Weather(), using: &rng) }
        XCTAssertEqual(save.chimeLeft, 0)
    }

    func testStrangeMerchant() {
        var rng = SeededRandom(3)
        for _ in 0..<300 {   // broke, with a level 1 monster: there's still something to take
            var save = newGame(.fire)
            save.pay(save.coins)
            let two = save.deals(using: &rng)
            XCTAssertEqual(Set(two.map(\.title)).count, 2)
            XCTAssertTrue(two.contains(where: save.canTake))
        }
        for deal in Deal.allCases {
            var save = newGame(.fire)
            save.earn(coins: 950)
            save.record(.won, in: .place(.woods, boss: false), foe: m(.plant))
            let before = save
            XCTAssertNotNil(save.take(deal, in: .woods, using: &rng))
            XCTAssertNotEqual(save, before)
            XCTAssertGreaterThanOrEqual(save.coins, 0)
        }
        var save = newGame(.fire)
        XCTAssertNil(save.take(.rareEgg, in: .woods, using: &rng))
        XCTAssertNil(save.take(.sellLevel, in: .woods, using: &rng))
        for _ in 0..<3 { _ = save.take(.jar, in: .woods, using: &rng) }
        XCTAssertEqual(save.hatch()?.species.isHybrid, true)
        save.earn(coins: 400)
        _ = save.take(.rareEgg, in: .lake, using: &rng)
        let rare = save.hatch()
        XCTAssertEqual(rare?.isRare, true)
        XCTAssertEqual(rare?.species.home, .lake)
    }

    func testEchoSong() {
        var rng = SeededRandom(1)
        let save = newGame(.fire)
        XCTAssertEqual(Place.allCases.map { save.song(in: $0, using: &rng).notes.count }, [3, 4, 5])
        var song = save.song(in: .woods, for: Monster(species: .sparkit, isRare: true), using: &rng)
        XCTAssertEqual(song.notes.count, 5)
        for (i, n) in song.notes.enumerated() { XCTAssertEqual(song.answer(n), i == 4 ? .finished : .right) }
        var bad = save.song(in: .woods, using: &rng)
        XCTAssertEqual(bad.answer(bad.notes[0].beats), .wrong)
    }

    /// Someone who never wants to fight ordinary monsters can still wake the boss and grow.
    func testFriendsCountLikeWins() {
        var rng = SeededRandom(1), save = newGame(.fire)
        for _ in 0..<Place.winsForBoss { XCTAssertTrue(save.befriend(m(.plant), in: .woods, using: &rng).leveled) }
        XCTAssertTrue(save.bossIsReady(in: .woods))
        XCTAssertEqual(save.monster?.level, 4)
        let eggs = save.eggs.count
        _ = save.befriend(Monster(species: .sparkit, isRare: true), in: .woods, using: &rng)
        XCTAssertEqual(save.eggs.count, eggs + 1)
    }

    // MARK: Town and arena

    func testNeighbors() {
        var save = newGame(.fire)
        for n in Neighbor.allCases {
            XCTAssertFalse(n.chat.isEmpty)
            XCTAssertFalse(save.canHelp(n))
            XCTAssertNil(save.help(n))
        }
        for i in 0..<4 {
            save.pickUp(.whisperLeaf); save.pickUp(.whisperLeaf)
            let answer = save.help(.granny)!
            XCTAssertEqual(answer.contains("quietly"), i < 3)
        }
        XCTAssertEqual(save.has(.whisperLeaf), 0)
        XCTAssertEqual(save.has(.megaPotion), 4)
        while let want = save.want(of: .tobin) {
            guard case .monster(let s) = want else { return XCTFail("Tobin wants to see monsters") }
            save.keep(Egg(Monster(species: s)))
            _ = save.hatch()
            XCTAssertNotNil(save.help(.tobin))
        }
        XCTAssertEqual(save.favors(for: .tobin), 5)
        XCTAssertEqual(save.orbs, 5)
    }

    func testSpecialMoves() {
        for special in Special.allCases {
            var x = m(.fire, 10)
            x.special = special
            var b = Battle(mine: x, wild: m(.fire, 10), rng: SeededRandom(4))
            _ = b.take(.strike)
            let hp = b.myHP, wild = b.wildHP
            let beats = b.take(.special)
            XCTAssertLessThan(b.wildHP, wild)
            XCTAssertEqual(b.myEnergy, 0)
            switch special {
            case .lullaby:
                XCTAssertEqual(b.myHP, hp)
                XCTAssertTrue(beats.contains { $0.text.contains("fast asleep") })
            case .drain: XCTAssertTrue(beats.contains { $0.text.contains("health back") })
            case .doubleEcho: XCTAssertTrue(beats.contains { $0.text.contains("hits again") })
            case .thunderclap: XCTAssertTrue(beats.contains { $0.text.contains("no energy left") })
            }
            let now = b.wildHP
            XCTAssertEqual(b.take(.special).count, 1, "Not enough energy costs no turn")
            XCTAssertEqual(b.wildHP, now)
            // Mixing it in helps, but it doesn't win by itself.
            let won = (0..<600).filter { seed in
                finish(Battle(mine: x, wild: m(.fire, 10), rng: SeededRandom(UInt64(seed)))) {
                    $0.myEnergy >= Special.energy ? .special : $0.isCharged ? .strike : .block
                }.outcome == .won
            }.count
            print("SPECIAL \(special): \(won / 6)% won")
            XCTAssertGreaterThan(won, 400)
        }
        var plain = Battle(mine: m(.fire), wild: m(.fire))
        XCTAssertTrue(plain.take(.special).isEmpty)
    }

    func testCoachTobinAndTheLockedHouse() throws {
        var save = newGame(.fire)
        XCTAssertFalse(save.learn(.drain))
        save.earn(coins: 400)
        XCTAssertTrue(save.learn(.drain))
        XCTAssertFalse(save.learn(.drain), "It knows that already")
        XCTAssertEqual(save.monster?.special, .drain)
        XCTAssertEqual(try JSONDecoder().decode(SaveGame.self, from: JSONEncoder().encode(save)), save)

        XCTAssertNil(save.swap(0), "Never your fighter")
        save.keep(Egg(m(.water, 9)))
        _ = save.hatch()
        let offer = save.swapOffer(for: 1)
        XCTAssertEqual(offer, save.swapOffer(for: 1))
        XCTAssertEqual(offer?.level, 9)
        XCTAssertEqual(save.swap(1), offer)
        XCTAssertEqual(save.monsters.count, 2)
        XCTAssertEqual(save.monsters[1], offer)

        XCTAssertTrue(SaveGame.isLocked(.nobody, night: false))
        XCTAssertFalse(SaveGame.isLocked(.nobody, night: true))
        XCTAssertFalse(SaveGame.isLocked(.granny, night: false))
    }

    func testArena() {
        var save = newGame(.fire)
        XCTAssertEqual(save.challenger, save.challenger)
        save.record(.lost, in: .arena(rank: 1), foe: save.challenger.monster)
        XCTAssertEqual(save.rank, 1)
        for r in 1...4 { save.record(.won, in: .arena(rank: r), foe: save.challenger.monster) }
        XCTAssertEqual(save.orbs, 0)
        save.record(.won, in: .arena(rank: 5), foe: save.challenger.monster)
        XCTAssertEqual(save.rank, 6)
        XCTAssertEqual(save.orbs, 2)
    }

    func testKevin() {
        let kevin = Trainer.at(rank: Trainer.kevinRank, seed: 1)
        var b = Battle(mine: m(.water, 3), trainer: kevin, isChampion: false, rng: SeededRandom(1))
        XCTAssertTrue(b.opening()[0].text.contains("level 5 billion"))
        XCTAssertTrue(b.callRare().isEmpty)
        XCTAssertEqual(finish(b, Robot.move).outcome, .won)
    }

    /// Climbing the arena with one monster: never stuck, not a walkover either.
    func testTheArenaCanBeClimbed() {
        for e in Element.allCases {
            var fights = 0, lost = 0
            for seed in 0..<40 {
                var rng = SeededRandom(UInt64(seed)), save = newGame(e)
                while save.rank <= 30 && fights < 40 * 300 {
                    spend(&save, &rng)
                    let foe = Trainer.at(rank: save.rank, seed: UInt64(seed)), champion = Trainer.isChampion(save.rank)
                    let b = finish(Battle(mine: save.monster!, trainer: foe, isChampion: champion, rng: SeededRandom(rng.next())), Robot.move)
                    if b.outcome == .lost { lost += 1 }
                    save.record(b.outcome!, in: .arena(rank: save.rank), foe: foe.monster)
                    fights += 1
                }
                XCTAssertGreaterThan(save.rank, 30)
            }
            print("ARENA \(e): \(fights / 40) fights to rank 30, \(Double(lost) / 40) lost")
            XCTAssertGreaterThan(lost, 40 * 4)
            XCTAssertLessThan(lost, 40 * 30)
        }
    }

    // MARK: The man with no echo

    func testQuietManTakesEchoesAndYouCanGetThemBack() throws {
        var rng = SeededRandom(1), save = newGame(.fire)
        save.startDay("2026-12-26")
        XCTAssertFalse(save.knowsQuietMan)
        for _ in 0..<3 { save.pickUp(.whisperLeaf); save.pickUp(.whisperLeaf); _ = save.help(.granny) }
        XCTAssertFalse(save.knowsQuietMan)
        save.pickUp(.moonPearl); save.pickUp(.moonPearl); _ = save.help(.reed)
        XCTAssertTrue(save.knowsQuietMan)

        // Lose, and it's silent: no power moves, no babies, but it can still fight.
        save.record(.lost, in: .quietMan, foe: save.hush(using: &rng))
        XCTAssertTrue(save.monster!.isSilent)
        XCTAssertTrue(save.takeNews().contains { $0.contains("He has its echo") })
        var b = Battle(mine: save.monster!, wild: m(.fire), rng: SeededRandom(1))
        let hp = b.wildHP
        XCTAssertEqual(b.take(.power).count, 1)
        XCTAssertEqual(b.wildHP, hp)
        XCTAssertNotNil(finish(b, Robot.auto).outcome)
        save.keep(Egg(Monster(species: .brinkle, sex: .male))); _ = save.hatch()
        XCTAssertEqual(save.breedProblem(0, 1), .silent)
        XCTAssertEqual(try JSONDecoder().decode(SaveGame.self, from: JSONEncoder().encode(save)).monster?.isSilent, true)

        // The shrine brings it home, and blesses you when there's nothing to bring.
        XCTAssertEqual(save.shrineSong(using: &rng).notes.count, 6)
        XCTAssertTrue(save.finishShrineSong().contains("comes home"))
        XCTAssertFalse(save.monster!.isSilent)
        XCTAssertEqual(save.shrineSong(using: &rng).notes.count, 4)
        XCTAssertTrue(save.finishShrineSong().contains("blesses"))
        XCTAssertFalse(save.canBeBlessed)
        XCTAssertEqual(save.blessedLeft, SaveGame.blessedFights)

        // Beating him gives everything back.
        save.record(.lost, in: .quietMan, foe: save.hush(using: &rng))
        for round in 1...QuietMan.rounds {
            save.record(.won, in: .quietMan, foe: save.hush(using: &rng))
            XCTAssertEqual(save.quietWins, round)
            XCTAssertTrue(save.silentMonsters.isEmpty)
        }
        XCTAssertTrue(save.quietManIsGone)
        while save.eggs.count > 1 { _ = save.hatch() }
        let last = save.hatch()!
        XCTAssertTrue(last.isRare && last.species.isHybrid)
    }

    func testQuietManIsHardButFair() {
        for (round, low, high) in [(0, 25, 90), (1, 15, 85), (2, 10, 80)] {
            var won = 0, wonAuto = 0
            for seed in 0..<300 {
                var rng = SeededRandom(UInt64(seed)), save = newGame(Element.allCases[seed % 3])
                for _ in 0..<9 { save.record(.won, in: .place(.woods, boss: false), foe: m(.plant)) }
                for _ in 0..<round { save.record(.won, in: .quietMan, foe: m(.plant)) }
                while save.upgrade(save.monster!.attackUps <= save.monster!.healthUps ? .attack : .health) {}
                let foe = save.hush(using: &rng)
                if finish(Battle(mine: save.monster!, wild: foe, isBoss: true, rng: SeededRandom(UInt64(seed))), Robot.move).outcome == .won { won += 1 }
                if finish(Battle(mine: save.monster!, wild: foe, isBoss: true, rng: SeededRandom(UInt64(seed))), Robot.auto).outcome == .won { wonAuto += 1 }
            }
            print("QUIET round \(round + 1): \(won / 3)% won simply, \(wonAuto / 3)% won blocking")
            XCTAssertTrue((low...high).contains(won / 3))
        }
    }

    func testDungeonBossesHaveNamesAndMoves() {
        var save = newGame(.fire), rng = SeededRandom(1), names = Set<String>()
        for f in 1...100 {
            if SaveGame.isBossFloor(save.floor) {
                let boss = save.dungeonFoe(using: &rng)
                XCTAssertNotNil(boss.special)
                XCTAssertFalse(save.bossLine.isEmpty)
                names.insert(boss.name)
            }
            save.record(.won, in: .dungeon(floor: f), foe: m(.plant))
        }
        XCTAssertEqual(names.count, 10)
    }

    func testBlessingHelps() {
        func wins(_ blessed: Bool) -> Int {
            (0..<600).filter { finish(Battle(mine: m(.fire, 10), wild: m(.fire, 11), isBoss: true, isBlessed: blessed, rng: SeededRandom(UInt64($0))), Robot.move).outcome == .won }.count
        }
        XCTAssertGreaterThan(wins(true), wins(false) + 60)
    }

    // MARK: Online

    func testGiftsTravelAndComeBack() {
        var save = newGame(.fire)
        let pet = Monster(name: "Splash", species: .brinkle, level: 7, sex: .male, isRare: true)
        save.keep(Egg(pet)); _ = save.hatch()
        save.keep(Egg(m(.plant))); _ = save.hatch()
        save.renameNewest("Liv")
        save.choose(2)
        XCTAssertNil(save.wrap(monster: 2), "Never your fighter")
        let gift = save.wrap(monster: 1)!
        XCTAssertEqual(save.monsters.count, 2)
        XCTAssertEqual(save.monster?.name, "Liv", "The same one still fights")
        // Over the internet and into a friend's game
        var friend = newGame(.water)
        XCTAssertTrue(friend.receive(Gift(text: gift.text)!).contains("egg"))
        XCTAssertEqual(friend.hatch()?.isRare, true)
        XCTAssertEqual(friend.monsters.last?.level, 7)
        // Or it didn't send
        save.putBack(gift)
        XCTAssertEqual(save.monsters.count, 3)

        XCTAssertNil(save.wrap(coins: 100))
        XCTAssertNil(save.wrap(coins: 7))
        let coins = save.wrap(coins: 50)!
        XCTAssertEqual(save.coins, 0)
        save.putBack(coins)
        XCTAssertEqual(save.coins, 50)
        XCTAssertNil(save.wrap(.hotPepper))
        save.pickUp(.hotPepper)
        let pepper = save.wrap(.hotPepper)!
        XCTAssertEqual(save.has(.hotPepper), 0)
        XCTAssertTrue(friend.receive(Gift(text: pepper.text)!).contains("Hot Pepper"))
        save.putBack(pepper)
        XCTAssertEqual(save.has(.hotPepper), 1)
    }

    func testCheatedGiftsAreRefused() {
        XCTAssertNil(Gift(text: "nonsense"))
        XCTAssertNil(Gift(text: "{}"))
        XCTAssertNil(Gift(text: #"{"coins":5000000000}"#))
        XCTAssertNil(Gift(text: #"{"coins":-50}"#))
        XCTAssertNotNil(Gift(text: #"{"coins":50}"#))
        let level = { (n: Int, ups: Int, claws: Int) in #"{"monster":{"name":"X","species":"thornling","level":\#(n),"attackUps":\#(ups),"claws":\#(claws)}}"# }
        XCTAssertNotNil(Gift(text: level(10, 9, 10)))
        XCTAssertNil(Gift(text: level(5_000_000_000, 0, 0)), "Sorry, Kevin")
        XCTAssertNil(Gift(text: level(10, 10, 0)))
        XCTAssertNil(Gift(text: level(10, 0, 99)))
    }

    func testChatRules() {
        for fine in ["My class is great", "assassin", "Scunthorpe", "Classic Cocktail"] { XCTAssertTrue(ChatRules.isClean(fine), fine) }
        for bad in ["what the FUCK", "you\nshit", "nigger", "kiss my ass!"] { XCTAssertFalse(ChatRules.isClean(bad), bad) }
        for good in ["Liv_99", "Leo Productions", "Bob"] { XCTAssertNil(ChatRules.problem(withName: good), good) }
        XCTAssertEqual(ChatRules.key(forName: "Leo Productions"), ChatRules.key(forName: "leo_productions"))
        for bad in ["ab", "a b", "two  spaces", " Liv", "big bitch", "big_bitch", "Echo Assistant", "way_too_long_for_a_name_here", "EchoAssistant", "Leonardo", "bitch"] { XCTAssertNotNil(ChatRules.problem(withName: bad), bad) }
    }

    // MARK: Saving

    func testSaving() throws {
        var rng = SeededRandom(1)
        var save = newGame(.fire)
        save.keep(Egg(Monster(species: .brinkle, sex: .male)))
        _ = save.hatch()
        XCTAssertTrue(save.breed(0, 1, using: &rng))
        save.startDay("2026-12-25")
        save.keep(Egg(m(.plant, 5)))
        save.pickUp(.luckyChime); save.pickUp(.moonPearl)
        XCTAssertTrue(save.use(.luckyChime))
        _ = save.take(.jar, in: .woods, using: &rng)
        save.record(.won, in: .dungeon(floor: 1), foe: m(.plant))
        save.record(.lost, in: .place(.lake, boss: false), foe: m(.plant))
        _ = save.takeNews()
        XCTAssertEqual(try JSONDecoder().decode(SaveGame.self, from: JSONEncoder().encode(save)), save)
    }

    func testOldSavesStillWork() throws {
        // Build 1
        var save = try JSONDecoder().decode(SaveGame.self, from: Data(#"{"monster":{"name":"Blaze","element":"fire","level":7},"wins":6,"losses":2}"#.utf8))
        XCTAssertEqual(save.monster, Monster(name: "Blaze", species: .cindermaw, level: 7))
        XCTAssertEqual(save.wins, 6)
        XCTAssertEqual(save.coins, 200)
        XCTAssertEqual(save.takeNews().count, 1)
        // Build 3: three water monsters, a plant one, and an egg
        let water = #"{"name":"W","element":"water","level":4,"attackUps":1,"healthUps":2}"#
        let old = #"{"monsters":[\#(water),\#(water),\#(water),{"name":"Liv","element":"plant","level":5,"attackUps":0,"healthUps":0}],"active":3,"egg":{"element":"fire","level":5},"wins":9,"losses":12,"lossStreak":1,"placeWins":{"woods":4},"bossesBeaten":[]}"#
        save = try JSONDecoder().decode(SaveGame.self, from: Data(old.utf8))
        XCTAssertEqual(save.monster?.name, "Liv")
        XCTAssertEqual(save.monsters.map(\.sex), [.female, .male, .female, .female])
        XCTAssertNil(save.breedProblem(0, 1))
        XCTAssertEqual(save.monsters[0].attackUps, 1)
        XCTAssertTrue(save.bossIsReady(in: .woods))
        XCTAssertTrue(save.hasOwned(.brinkle))
        XCTAssertEqual(save.hatch()?.species, .cindermaw)
        // The gift is only given once.
        _ = save.takeNews()
        var again = try JSONDecoder().decode(SaveGame.self, from: JSONEncoder().encode(save))
        XCTAssertTrue(again.takeNews().isEmpty)
        // Started but never hatched
        XCTAssertNil(try JSONDecoder().decode(SaveGame.self, from: Data(#"{"wins":0,"losses":0}"#.utf8)).monster)
    }
}
