import XCTest
@testable import MonsterCore

final class MonsterCoreTests: XCTestCase {
    private func play(_ mine: Element, _ wild: Element, level: Int = 1, seed: UInt64, player: (Battle) -> Move = Robot.move) -> (Battle, Int) {
        var b = Battle(mine: Monster(element: mine, level: level), wild: Monster(element: wild, level: level), rng: SeededRandom(seed))
        var turns = 0
        while b.outcome == nil && turns < 200 { _ = b.take(player(b)); turns += 1 }
        return (b, turns)
    }

    func testElementsGoInACircle() {
        for e in Element.allCases {
            XCTAssertEqual(e.multiplier(against: e), 1)
            XCTAssertGreaterThan(e.multiplier(against: e.beats), 1)
            XCTAssertLessThan(e.beats.multiplier(against: e), 1)
            XCTAssertEqual(e.beats.beats.beats, e)
        }
    }

    func testEveryBattleEndsWithOneMonsterDown() {
        for a in Element.allCases { for b in Element.allCases { for level in [1, 5, 40] { for seed in 0..<50 {
            let (battle, turns) = play(a, b, level: level, seed: UInt64(seed))
            XCTAssertNotNil(battle.outcome)
            XCTAssertLessThan(turns, 60)
            XCTAssertEqual(battle.outcome == .won, battle.wildHP == 0)
            XCTAssertEqual(battle.outcome == .lost, battle.myHP == 0)
        } } } }
    }

    /// Prints how often the robot wins each match-up, and checks none is hopeless or a sure thing.
    func testBalance() {
        for a in Element.allCases { for b in Element.allCases {
            var wins = 0, turns = 0
            for seed in 0..<1000 {
                let (battle, t) = play(a, b, seed: UInt64(seed))
                if battle.outcome == .won { wins += 1 }
                turns += t
            }
            print("\(a) against \(b): \(wins / 10)% won, \(turns / 1000) turns")
            XCTAssertGreaterThan(wins, a == b.beats ? 250 : 550)
            XCTAssertLessThan(wins, 990)
        } }
    }

    func testPowerMoveNeedsEnergyAndCostsNoTurnWithoutIt() {
        var b = Battle(mine: Monster(element: .water, level: 30), wild: Monster(element: .water, level: 30), rng: SeededRandom(3))
        for _ in 0..<Battle.startEnergy { _ = b.take(.power) }
        XCTAssertEqual(b.myEnergy, 0)
        let before = (b.myHP, b.wildHP)
        XCTAssertEqual(b.take(.power).count, 1)
        XCTAssertEqual(b.myHP, before.0)
        XCTAssertEqual(b.wildHP, before.1)
        _ = b.take(.block)
        XCTAssertEqual(b.myEnergy, 1)
    }

    func testBlockingStopsMostDamage() {
        func damageTaken(_ move: Move) -> Int {
            (0..<500).reduce(0) { sum, seed in
                var b = Battle(mine: Monster(element: .fire), wild: Monster(element: .fire), rng: SeededRandom(UInt64(seed)))
                _ = b.take(move)
                return sum + b.myMonster.maxHP - b.myHP
            }
        }
        let ratio = Double(damageTaken(.block)) / Double(damageTaken(.strike))
        XCTAssertEqual(ratio, Battle.blockedDamage, accuracy: 0.1)
    }

    func testNothingHappensAfterTheEnd() {
        var (b, _) = play(.fire, .plant, seed: 1)
        XCTAssertTrue(b.take(.strike).isEmpty)
    }

    func testNames() {
        XCTAssertEqual(Monster(name: "  Big   Red ", element: .fire).name, "Big Red")
        XCTAssertEqual(Monster(name: "   ", element: .plant).name, "Thornling")
        XCTAssertEqual(Monster(name: String(repeating: "a", count: 99), element: .fire).name.count, Monster.nameLimit)
    }

    private func newGame(_ element: Element, using rng: inout SeededRandom) -> SaveGame {
        var save = SaveGame()
        save.keep(Egg(element: element, level: 1))
        _ = save.hatch()
        return save
    }

    func testUntilYourFirstWinNoWildMonsterIsStrongAgainstYoursAndThereAreNoEggs() {
        var rng = SeededRandom(9)
        for e in Element.allCases {
            let save = newGame(e, using: &rng)
            for _ in 0..<300 {
                switch save.explore(.woods, using: &rng) {
                case .wild(let m): XCTAssertNotEqual(m.element.beats, e)
                case .egg: XCTFail("An egg before the first win")
                case .quiet: break
                }
            }
        }
    }

    func testFirstEggIsGivenOnce() {
        var rng = SeededRandom(2)
        var save = SaveGame()
        save.giveFirstEgg(using: &rng)
        XCTAssertNotNil(save.egg)
        _ = save.hatch()
        XCTAssertNil(save.egg)
        save.giveFirstEgg(using: &rng)
        XCTAssertNil(save.egg)
        XCTAssertNil(save.hatch())
    }

    func testNewMonstersJoinWithoutTakingOver() {
        var rng = SeededRandom(4)
        var save = newGame(.fire, using: &rng)
        save.keep(Egg(element: .water, level: 5))
        XCTAssertEqual(save.hatch()?.level, 5)
        save.renameNewest("Splash")
        XCTAssertEqual(save.monsters.map(\.name), ["Cindermaw", "Splash"])
        XCTAssertEqual(save.monster?.element, .fire)
        save.choose(1)
        XCTAssertEqual(save.monster?.name, "Splash")
        save.choose(7)
        XCTAssertEqual(save.monster?.name, "Splash")
    }

    func testWildMonstersFitTheirPlace() {
        var rng = SeededRandom(5)
        let save = newGame(.fire, using: &rng)
        for place in Place.allCases { for _ in 0..<100 {
            XCTAssertTrue(place.levels.contains(save.wild(in: place, using: &rng).level))
        } }
    }

    /// The robot plays the whole game from every first monster: only its first monster, only open places, bosses when they're ready.
    func testTheWholeGameCanBeWon() {
        for e in Element.allCases {
            var total = 0, longest = 0, bossTries = 0
            for seed in 0..<200 {
                var rng = SeededRandom(UInt64(seed))
                var save = newGame(e, using: &rng)
                var fights = 0
                for place in Place.allCases {
                    XCTAssertTrue(save.isOpen(place))
                    while !save.hasBeatenBoss(place) && fights < 500 {
                        let boss = save.bossIsReady(in: place)
                        var foe = place.boss
                        if !boss {
                            guard case .wild(let m) = save.explore(place, using: &rng) else { continue }
                            foe = m
                        }
                        var b = Battle(mine: save.monster!, wild: foe, isBoss: boss, rng: SeededRandom(rng.next()))
                        while b.outcome == nil { _ = b.take(Robot.move(in: b)) }
                        while save.upgrade(save.monster!.attackUps <= save.monster!.healthUps ? .attack : .health) {}
                        let opened = save.record(b.outcome!, in: place, boss: boss)
                        if boss { bossTries += 1 }
                        if boss && b.outcome == .won { XCTAssertEqual(opened?.previous, opened == nil ? nil : place) }
                        fights += 1
                        // Lost to the boss: win one more ordinary fight first.
                        while boss && b.outcome == .lost && fights < 500 {
                            guard case .wild(let m) = save.explore(place, using: &rng) else { continue }
                            b = Battle(mine: save.monster!, wild: m, rng: SeededRandom(rng.next()))
                            while b.outcome == nil { _ = b.take(Robot.move(in: b)) }
                            save.record(b.outcome!, in: place, boss: false)
                            fights += 1
                        }
                    }
                }
                XCTAssertTrue(Place.allCases.allSatisfy(save.hasBeatenBoss))
                total += fights
                longest = max(longest, fights)
            }
            print("Starting with \(e): \(total / 200) fights to beat every boss, \(longest) at most, \(Double(bossTries) / 600) tries per boss")
            XCTAssertLessThan(longest, 100)
            XCTAssertGreaterThan(total / 200, 12)   // 12 would be winning every single fight
        }
    }

    func testPlacesOpenInOrder() {
        var rng = SeededRandom(1)
        var save = newGame(.fire, using: &rng)
        XCTAssertEqual(Place.allCases.filter(save.isOpen), [.woods])
        XCTAssertFalse(save.bossIsReady(in: .woods))
        for _ in 0..<Place.winsForBoss { XCTAssertNil(save.record(.won, in: .woods, boss: false)) }
        XCTAssertTrue(save.bossIsReady(in: .woods))
        XCTAssertNil(save.record(.lost, in: .woods, boss: true))
        XCTAssertFalse(save.isOpen(.lake))
        XCTAssertEqual(save.record(.won, in: .woods, boss: true), .lake)
        XCTAssertNil(save.record(.won, in: .woods, boss: true))
        XCTAssertTrue(save.isOpen(.lake))
        XCTAssertFalse(save.isOpen(.caves))
    }

    func testSaving() throws {
        var rng = SeededRandom(1)
        var save = newGame(.fire, using: &rng)
        save.record(.won, in: .woods, boss: true)
        save.record(.lost, in: .lake, boss: false)
        save.keep(Egg(element: .plant, level: 5))
        XCTAssertEqual(save.monster?.level, 2)
        let back = try JSONDecoder().decode(SaveGame.self, from: JSONEncoder().encode(save))
        XCTAssertEqual(back, save)
    }

    /// Build 1 on TestFlight saved a single monster.
    func testBuild1SavesStillWork() throws {
        let old = #"{"monster":{"name":"Blaze","element":"fire","level":7},"wins":6,"losses":2}"#
        let save = try JSONDecoder().decode(SaveGame.self, from: Data(old.utf8))
        XCTAssertEqual(save.monster, Monster(name: "Blaze", element: .fire, level: 7))
        XCTAssertEqual(save.wins, 6)
        XCTAssertEqual(save.losses, 2)
        XCTAssertTrue(save.isOpen(.woods))
        let empty = try JSONDecoder().decode(SaveGame.self, from: Data(#"{"wins":0,"losses":0}"#.utf8))
        XCTAssertNil(empty.monster)
    }

    func testEggsAreAKindYouHaveFewestOf() {
        var rng = SeededRandom(11)
        var save = newGame(.water, using: &rng)
        save.record(.won, in: .woods, boss: false)
        var found = 0
        while found < 30 {
            guard case .egg(let egg) = save.explore(Place.allCases[found % 3], using: &rng) else { continue }
            save.keep(egg)
            _ = save.hatch()
            found += 1
            let counts = Element.allCases.map { e in save.monsters.filter { $0.element == e }.count }
            XCTAssertLessThanOrEqual(counts.max()! - counts.min()!, 1)
        }
    }

    func testSkillPoints() throws {
        var m = Monster(element: .plant, level: 3)
        let before = m.maxHP
        XCTAssertEqual(m.skillPoints, 2)
        XCTAssertTrue(m.upgrade(.health))
        XCTAssertTrue(m.upgrade(.attack))
        XCTAssertFalse(m.upgrade(.attack))
        XCTAssertEqual(m.maxHP, before + Monster.healthPerUp)
        XCTAssertGreaterThan(m.attack, m.strength)
        XCTAssertEqual(try JSONDecoder().decode(Monster.self, from: JSONEncoder().encode(m)), m)
    }

    /// How often an ordinary fight in each place is won, with the opponents you really meet.
    func testOrdinaryFightsFavorYou() {
        for e in Element.allCases {
            var rng = SeededRandom(21)
            var save = newGame(e, using: &rng)
            var won = 0
            for _ in 0..<2000 {
                var b = Battle(mine: save.monster!, wild: save.wild(in: .woods, using: &rng), rng: SeededRandom(rng.next()))
                while b.outcome == nil { _ = b.take(Robot.move(in: b)) }
                if b.outcome == .won { won += 1 }
                if save.wins == 0 { save.record(.won, in: .lake, boss: false); save = levelOne(save) }
            }
            print("In the woods with \(e): \(won / 20)% won")
            XCTAssertGreaterThan(won, 1200)
        }
    }

    /// The same save with a fresh level 1 monster.
    private func levelOne(_ save: SaveGame) -> SaveGame {
        var s = save
        s.keep(Egg(element: save.monster!.element, level: 1))
        _ = s.hatch()
        s.choose(s.monsters.count - 1)
        return s
    }

    /// Real people don't play like the robot. Every way of playing has to have a decent chance against the same monster.
    func testEveryWayOfPlayingIsFair() {
        var dice = SeededRandom(8)
        let styles: [(String, (Battle) -> Move)] = [
            ("power first", Robot.move),
            ("strike only", { _ in .strike }),
            ("block, then attack", { $0.mine.charged ? ($0.myEnergy > 0 ? .power : .strike) : .block }),
            ("strike or block", { _ in Bool.random(using: &dice) ? .strike : .block }),
            ("anything", { b in
                let m = Move.allCases.randomElement(using: &dice)!
                return m == .power && b.myEnergy == 0 ? .strike : m
            }),
        ]
        for (name, style) in styles { for (what, wild, boss) in [("same", Element.plant, false), ("bad type", .fire, false), ("boss", .plant, true)] {
            var won = 0
            for seed in 0..<1000 {
                var b = Battle(mine: Monster(element: .plant, level: 5), wild: Monster(element: wild, level: 5), isBoss: boss, rng: SeededRandom(UInt64(seed)))
                while b.outcome == nil { _ = b.take(style(b)) }
                if b.outcome == .won { won += 1 }
            }
            print("STYLE \(name), \(what): \(won / 10)% won")
            if what == "same" { XCTAssertGreaterThan(won, 450, name); XCTAssertLessThan(won, 960, name) }
        } }
    }

    func testLosingTwiceTeachesALevel() {
        var rng = SeededRandom(1)
        var save = newGame(.water, using: &rng)
        save.record(.lost, in: .woods, boss: true)
        XCTAssertEqual(save.monster?.level, 1)
        save.record(.lost, in: .woods, boss: true)
        XCTAssertEqual(save.monster?.level, 2)
        save.record(.lost, in: .woods, boss: false)
        save.record(.won, in: .woods, boss: false)
        save.record(.lost, in: .woods, boss: false)
        XCTAssertEqual(save.monster?.level, 3)
    }
}
