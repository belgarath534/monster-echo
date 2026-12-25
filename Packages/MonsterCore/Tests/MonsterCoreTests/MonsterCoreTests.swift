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

    func testBlockingHalvesDamage() {
        func damageTaken(_ move: Move) -> Int {
            (0..<500).reduce(0) { sum, seed in
                var b = Battle(mine: Monster(element: .fire), wild: Monster(element: .fire), rng: SeededRandom(UInt64(seed)))
                _ = b.take(move)
                return sum + b.myMonster.maxHP - b.myHP
            }
        }
        let ratio = Double(damageTaken(.block)) / Double(damageTaken(.strike))
        XCTAssertEqual(ratio, 0.5, accuracy: 0.1)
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

    func testFirstWildMonsterIsNeverStrongAgainstYours() {
        var rng = SeededRandom(9)
        for e in Element.allCases {
            var save = SaveGame()
            XCTAssertNil(save.nextWild(using: &rng))
            save.monster = Monster(element: e)
            for _ in 0..<100 { XCTAssertNotEqual(save.nextWild(using: &rng)?.element.beats, e) }
        }
    }

    func testSaving() throws {
        var save = SaveGame()
        save.monster = Monster(name: "Blaze", element: .fire)
        save.record(.won)
        save.record(.lost)
        XCTAssertEqual(save.monster?.level, 2)
        let back = try JSONDecoder().decode(SaveGame.self, from: JSONEncoder().encode(save))
        XCTAssertEqual(back, save)
    }
}
