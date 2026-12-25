import MonsterCore
import SwiftUI

@MainActor
final class GameModel: ObservableObject {
    enum Screen {
        case title, egg, naming, home, monsters, skills, place, dungeon, town, shop, smith, nest, quests, book, battle, result
    }

    @Published private(set) var screen = Screen.title
    @Published private(set) var save: SaveGame
    @Published private(set) var battle: Battle?
    /// Health as heard so far, so the screen never gives away what's about to happen.
    @Published private(set) var myHP = 0
    @Published private(set) var wildHP = 0
    @Published private(set) var line = ""
    @Published private(set) var busy = false
    @Published private(set) var cracks = 0
    /// Where you're exploring, or nil at home.
    @Published private(set) var place: Place?
    @Published private(set) var weather = Weather()
    /// Auto battle: your monster picks its own moves.
    @Published private(set) var auto = false
    /// The first parent picked in the nest.
    @Published private(set) var parent: Int?
    private var venue: Venue?
    private var rng = SystemRandomNumberGenerator()
    /// Walking, until you know what you found. Talking can be interrupted, this can't.
    private var walking = false

    let sounds = SoundBoard()
    private let speaker = Speaker()
    private var story: Task<Void, Never>?
    private static let saveKey = "save"

    init() {
        let data = UserDefaults.standard.data(forKey: Self.saveKey)
        save = data.flatMap { try? JSONDecoder().decode(SaveGame.self, from: $0) } ?? SaveGame()
        sounds.play(.menu)
    }

    private func store() {
        if let data = try? JSONEncoder().encode(save) { UserDefaults.standard.set(data, forKey: Self.saveKey) }
    }

    /// Yours sound higher when young and deeper when they're elders.
    static func rate(_ m: Monster) -> Float {
        switch m.stage {
        case .young: return 1.45
        case .grown: return 1
        case .elder: return 0.75
        }
    }
    static let bossRate: Float = 0.72

    // MARK: Telling what happens

    /// Runs one thing at a time. Starting something new stops the last one.
    private func tell(_ steps: @escaping @MainActor () async -> Void) {
        story?.cancel()
        speaker.stop()
        sounds.stopEffects()
        busy = true
        walking = false
        story = Task {
            await steps()
            if !Task.isCancelled {
                busy = false
                sounds.quietMusic = false
            }
        }
    }

    /// Says something. The sound has already started, and gets this long before the words.
    private func say(_ text: String, after seconds: Double = 0) async {
        guard !Task.isCancelled else { return }
        if seconds > 0 { await pause(seconds) }
        guard !Task.isCancelled else { return }
        line = text
        sounds.quietMusic = true
        await speaker.say(text)
    }

    /// Plays a sound, lets it be heard, then says the words.
    private func moment(_ sound: String, pan: Float = 0, longest: Double = 1.6, _ text: String) async {
        guard !Task.isCancelled else { return }
        sounds.quietMusic = true
        await say(text, after: min(sounds.play(sound, pan: pan), longest))
    }

    private func cry(_ m: Monster, longest: Double = 3, _ text: String) async {
        guard !Task.isCancelled else { return }
        sounds.quietMusic = true
        await say(text, after: min(sounds.cry(m, rate: Self.rate(m)), longest))
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    /// Anything the save wants to tell, such as finished quests.
    private func sayNews() async {
        let news = save.takeNews()
        if !news.isEmpty { await say(news.joined(separator: " ")) }
    }

    // MARK: Getting around

    /// Stops whatever was being said or played.
    private func settle() {
        story?.cancel()
        speaker.stop()
        sounds.stopEffects()
        busy = false
        walking = false
        sounds.quietMusic = false
        battle = nil
    }

    func start() {
        save.giveFirstEgg(using: &rng)
        newDay()
        store()
        if save.monsters.isEmpty { showEgg() } else {
            goHome()
            tell { [self] in
                await pause(1.2)
                await sayNews()
            }
        }
    }

    private func newDay() {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        save.startDay("\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)")
    }

    func goHome() {
        settle()
        newDay()
        auto = false
        place = nil
        venue = nil
        line = ""
        screen = .home
        sounds.ambience([])
        sounds.play(.explore)
    }

    /// Back to where you were exploring, or home.
    func goBack() {
        auto = false
        if case .dungeon = venue { return goToDungeon() }
        guard let place else { return goHome() }
        settle()
        line = ""
        screen = .place
        sounds.play(.explore)
        sounds.ambience([place.rawValue] + (weather.rain ? ["rain"] : []))
    }

    /// One of the plain screens, reached from home or town.
    func open(_ new: Screen) {
        settle()
        parent = nil
        line = ""
        screen = new
    }

    // MARK: Eggs

    func showEgg() {
        settle()
        cracks = 0
        line = "An egg! Something inside is moving. Tap the egg to help it hatch."
        screen = .egg
    }

    func tapEgg() {
        guard screen == .egg, !busy, !save.eggs.isEmpty else { return }
        cracks += 1
        if cracks < 3 {
            tell { [self] in
                await moment("egg", cracks == 1 ? "It moved! Tap again." : "The shell is cracking! One more tap.")
            }
            return
        }
        guard let new = save.hatch() else { return }
        store()
        tell { [self] in
            await moment("egg_hatch", longest: 3, "It's hatching!")
            var text = "You got a \(new.kind)! It's a \(new.element.rawValue) monster, level \(new.level)."
            if new.species.isHybrid { text += " A secret hybrid! You can only get those by breeding." }
            if let mix = new.cryMix { text += " Listen closely, and you can hear the \(mix.name) in its cry." }
            await cry(new, text)
            await sayNews()
            if !Task.isCancelled { screen = .naming }
        }
    }

    func name(_ name: String) {
        save.renameNewest(name)
        store()
        guard let new = save.monsters.last else { return }
        let first = save.monsters.count == 1
        goBack()
        tell { [self] in
            await pause(0.8)
            await cry(new, first ? "\(new.name) likes that name!" : "\(new.name) joined you! Pick who fights in Your Monsters, at home.")
        }
    }

    // MARK: Your monsters

    func pick(_ index: Int) {
        save.choose(index)
        store()
        guard let m = save.monster else { return }
        tell { [self] in await cry(m, longest: 2, "\(m.name) is ready to fight!") }
    }

    func upgrade(_ skill: Monster.Skill) {
        guard save.upgrade(skill), let m = save.monster else { return }
        store()
        tell { [self] in
            await moment("level_up", longest: 0.8, skill == .attack ? "\(m.name) hits harder now!" : "\(m.name) now has \(m.maxHP) health!")
        }
    }

    func hearCry() {
        guard let m = save.monster else { return }
        sounds.cry(m, rate: Self.rate(m))
    }

    func hear(_ s: Species) {
        guard save.hasSeen(s) else { return }
        sounds.stopEffects()
        sounds.play("cry_\(s.rawValue)")
    }

    // MARK: Town

    func buy(_ item: SaveGame.Item) {
        guard save.buy(item, using: &rng) else {
            let text = save.coins < item.price ? "You need \(item.price - save.coins) more coins." : "You already have that. The blacksmith can upgrade it."
            tell { [self] in await say(text) }
            return
        }
        store()
        let name = save.monster?.name ?? ""
        let text: String
        switch item {
        case .potion: text = "A potion! You have \(save.potions)."
        case .egg: text = "An egg! Hatch it from home."
        case .claws: text = "\(name) has claws now!"
        case .armor: text = "\(name) has armor now!"
        case .echoStone: text = "An Echo Stone! Use it in the dungeon."
        }
        tell { [self] in await moment("coins", longest: 0.8, text + " \(save.coins) coins left.") }
    }

    func forge(_ gear: Monster.Gear) {
        guard let price = save.forgePrice(gear) else {
            tell { [self] in await say(gear == .power || (save.monster?.forged(gear) ?? 0) > 0 ? "That's as good as it gets." : "Buy it in the shop first.") }
            return
        }
        guard save.forge(gear) else {
            tell { [self] in await say("You need \(price) \(price == 1 ? "orb" : "orbs"). Bosses and the dungeon have them.") }
            return
        }
        store()
        let level = save.monster?.forged(gear) ?? 0
        let what = gear == .claws ? "Claws" : gear == .armor ? "Armor" : "Power moves"
        tell { [self] in await moment("anvil", longest: 2.2, "\(what) level \(level)! \(save.orbs) \(save.orbs == 1 ? "orb" : "orbs") left.") }
    }

    func pickParent(_ index: Int) {
        guard let first = parent else {
            parent = index
            let m = save.monsters[index]
            tell { [self] in await cry(m, longest: 1.5, "\(m.name) is in the nest. Now pick a \(m.sex == .female ? "male" : "female").") }
            return
        }
        if first == index {
            parent = nil
            tell { [self] in await say("Nobody is picked.") }
            return
        }
        guard save.breed(first, index, using: &rng) else {
            tell { [self] in await say("You need one female and one male.") }
            return
        }
        store()
        parent = nil
        let a = save.monsters[first], b = save.monsters[index]
        tell { [self] in
            sounds.cry(a, pan: -0.7, rate: Self.rate(a))
            await pause(1)
            sounds.cry(b, pan: 0.7, rate: Self.rate(b))
            await pause(1.5)
            await moment("egg", "\(a.name) and \(b.name) made an egg! Win \(SaveGame.nestWins) fights to keep it warm, and it's ready to hatch.")
        }
    }

    // MARK: Places

    func go(to new: Place) {
        guard save.isOpen(new) else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        weather = Weather(night: hour >= 20 || hour < 6, rain: new.hasRain && Int.random(in: 0..<10) < 3)
        venue = nil
        place = new
        goBack()
        var text = new.arrival
        if weather.rain { text += " It's raining." }
        if weather.night { text += " It's night. Different monsters are out." }
        tell { [self] in
            await pause(1.2)
            await say(text)
        }
    }

    func explore() {
        guard screen == .place, !walking, let place else { return }
        let find = save.explore(place, weather: weather, using: &rng)
        if case .egg(let egg) = find {
            save.keep(egg)
            store()
        }
        tell { [self] in
            sounds.quietMusic = true
            await pause(min(sounds.play("footsteps"), 2.5))
            switch find {
            case .quiet(let text):
                if !Task.isCancelled { walking = false }
                await say(text)
            case .egg:
                await moment("egg", "You found an egg!")
                if !Task.isCancelled { showEgg() }
            case .wild(let wild):
                await say("Something's coming!")
                if !Task.isCancelled { fight(wild, in: .place(place, boss: false)) }
            }
        }
        walking = true
    }

    func challengeBoss() {
        guard screen == .place, !walking, let place, save.bossIsReady(in: place) else { return }
        fight(place.boss, in: .place(place, boss: true))
    }

    // MARK: Dungeon

    func goToDungeon() {
        settle()
        auto = false
        place = nil
        venue = .dungeon(floor: save.floor)
        line = ""
        screen = .dungeon
        sounds.play(.explore)
        sounds.ambience(["dungeon"])
    }

    func enterFloor() {
        guard screen == .dungeon || screen == .result, !walking else { return }
        fight(save.dungeonFoe(using: &rng), in: .dungeon(floor: save.floor))
    }

    func useEchoStone() {
        guard save.useEchoStone() else { return }
        store()
        goToDungeon()
        tell { [self] in
            await moment("evolve", longest: 2.5, "The Echo Stone hums, and the dungeon folds back to floor 1. Rewards are bigger now!")
        }
    }

    // MARK: Battle

    private func fight(_ wild: Monster, in new: Venue) {
        guard let mine = save.monster else { return }
        var boss = false
        var intro: String?
        switch new {
        case .place(_, let isBoss): boss = isBoss
        case .dungeon(let floor):
            boss = SaveGame.isBossFloor(floor)
            intro = boss ? "Floor \(floor). A boss!" : "Floor \(floor)."
        }
        if boss { auto = false }   // bosses are yours
        venue = new
        save.meet(wild)
        store()
        let b = Battle(mine: mine, wild: wild, isBoss: boss)
        battle = b
        myHP = b.myHP
        wildHP = b.wildHP
        line = ""
        screen = .battle
        sounds.ambience([])
        sounds.play(boss ? .boss : .arena)
        tell { [self] in
            await pause(0.8)   // VoiceOver reads the new screen first
            if let intro { await say(intro) }
            await play(b.opening())
            await say(b.turnCall)
            await keepGoing()
        }
    }

    func choose(_ move: Move) {
        guard !busy, battle?.outcome == nil else { return }
        auto = false
        turn { $0.take(move) }
    }

    func drinkPotion() {
        guard !busy, let battle, battle.outcome == nil, save.usePotion() else { return }
        store()
        turn { $0.drinkPotion() }
    }

    func callRare() {
        guard !busy, battle?.outcome == nil else { return }
        turn { $0.callRare() }
    }

    func hearWild() {
        guard !busy, let battle else { return }
        sounds.cry(battle.wildMonster, pan: 0.8, rate: battle.isBoss ? Self.bossRate : 1)
    }

    func toggleAuto() {
        auto.toggle()
        guard auto, !busy, battle?.outcome == nil else { return }
        tell { [self] in await keepGoing() }
    }

    func sayStatus() {
        guard !busy, let battle else { return }
        tell { [self] in await say(battle.status) }
    }

    private func turn(_ action: @escaping (inout Battle) -> [Beat]) {
        tell { [self] in
            await run(action)
            await keepGoing()
        }
    }

    /// Auto battle, for as long as it's on.
    private func keepGoing() async {
        while auto, !Task.isCancelled, let b = battle, b.outcome == nil {
            await run { $0.take(Robot.auto(in: b)) }
        }
    }

    private func run(_ action: (inout Battle) -> [Beat]) async {
        guard !Task.isCancelled, var b = battle, b.outcome == nil else { return }
        let beats = action(&b)
        battle = b
        await play(beats)
        guard !Task.isCancelled else { return }
        if let outcome = b.outcome {
            await end(outcome, b)
        } else if beats.count > 1 {
            await say(b.turnCall)
        }
    }

    private func play(_ beats: [Beat]) async {
        for beat in beats {
            guard !Task.isCancelled else { return }
            myHP = beat.mineHP
            wildHP = beat.wildHP
            let pan: Float = beat.side == .mine ? -0.8 : beat.side == .wild ? 0.8 : 0
            switch beat.sound {
            case .cry(let m):
                let boss = battle?.isBoss == true
                let rate = beat.side == .mine ? Self.rate(m) : boss ? Self.bossRate : 1
                sounds.quietMusic = true
                await say(beat.text, after: min(sounds.cry(m, pan: pan, rate: rate), boss ? 5 : 3))
            case .attack(let e): await moment("attack_\(e.rawValue)", pan: pan, beat.text)
            case .hit: await moment("hit", pan: pan, beat.text)
            case .faint: await moment("faint", pan: pan, longest: 3, beat.text)
            case .potion: await moment("potion", pan: pan, longest: 2.5, beat.text)
            case nil: await say(beat.text)
            }
        }
    }

    private func end(_ outcome: Battle.Outcome, _ b: Battle) async {
        guard let venue else { return goHome() }
        let report = save.record(outcome, in: venue, foe: b.wildMonster, spottedRare: b.spottedRare)
        store()
        screen = .result
        guard let m = save.monster else { return }
        let points = "\(m.skillPoints) skill \(m.skillPoints == 1 ? "point" : "points")"
        if outcome == .won {
            sounds.play(.win)
            if b.isBoss { sounds.play("crowd") }
            await pause(1.5)
            await moment("level_up", "You won! \(m.name) is now level \(m.level) and has \(points).")
        } else {
            auto = false
            sounds.play(.lose)
            await pause(1.5)
            if report.leveled {
                await moment("level_up", "\(m.name) lost, but learned from it! Now level \(m.level), with \(points).")
            } else {
                await say("\(m.name) lost this one. Lose again and you'll learn something from it.")
            }
        }
        if report.evolved {
            await moment("evolve", longest: 3, "Wait. \(m.name) is evolving!")
            await cry(m, "\(m.name) is now a \(m.kind)! Stronger, and with a deeper cry.")
        }
        await sayNews()
        // In the dungeon, auto battle walks down to the next floor by itself.
        guard auto, outcome == .won, case .dungeon = venue, !Task.isCancelled else { return }
        if SaveGame.isBossFloor(save.floor) {
            auto = false
            await say("Floor \(save.floor) is a boss floor. This one is yours.")
        } else {
            enterFloor()
        }
    }
}
