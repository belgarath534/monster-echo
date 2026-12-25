import MonsterCore
import SwiftUI

@MainActor
final class GameModel: ObservableObject {
    enum Screen { case title, egg, naming, home, monsters, skills, place, battle, result }

    /// A young monster's cry is the grown one's, higher and faster.
    static let youngRate: Float = 1.45
    /// A boss is an evolved monster: lower and slower.
    static let elderRate: Float = 0.72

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

    /// Plays a sound, lets it be heard, then says the words.
    private func moment(_ sound: String?, pan: Float = 0, rate: Float = 1, longest: Double = 1.6, _ text: String) async {
        guard !Task.isCancelled else { return }
        if let sound {
            sounds.quietMusic = true
            let length = sounds.play(sound, pan: pan, rate: rate)
            try? await Task.sleep(for: .seconds(min(length, longest)))
        }
        guard !Task.isCancelled else { return }
        line = text
        sounds.quietMusic = true
        await speaker.say(text)
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    // MARK: Egg

    func start() {
        save.giveFirstEgg(using: &rng)
        store()
        if save.egg != nil { showEgg() } else { goHome() }
    }

    private func showEgg() {
        cracks = 0
        line = "An egg! Something inside is moving. Tap the egg to help it hatch."
        screen = .egg
    }

    func tapEgg() {
        guard screen == .egg, !busy, save.egg != nil else { return }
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
            await moment("cry_\(new.element.rawValue)", rate: Self.youngRate, longest: 3,
                         "You got a \(new.element.speciesName)! It's a \(new.element.rawValue) monster, level \(new.level).")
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
            await moment("cry_\(new.element.rawValue)", rate: Self.youngRate, longest: 3,
                         first ? "\(new.name) likes that name!" : "\(new.name) joined you! To fight with \(new.name), go home and open Your Monsters.")
        }
    }

    // MARK: Home and your monsters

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

    func goHome() {
        settle()
        place = nil
        screen = .home
        sounds.ambience(nil)
        sounds.play(.explore)
    }

    /// Back to the place you were exploring, or home.
    func goBack() {
        guard let place else { return goHome() }
        settle()
        line = ""
        screen = .place
        sounds.play(.explore)
        sounds.ambience(place)
    }

    func showMonsters() {
        settle()
        screen = .monsters
    }

    func showSkills() {
        settle()
        screen = .skills
    }

    func pick(_ index: Int) {
        save.choose(index)
        store()
        guard let m = save.monster else { return }
        tell { [self] in
            await moment("cry_\(m.element.rawValue)", rate: Self.youngRate, longest: 2, "\(m.name) is ready to fight!")
        }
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
        sounds.play("cry_\(m.element.rawValue)", rate: Self.youngRate)
    }

    // MARK: Places

    func go(to new: Place) {
        guard save.isOpen(new) else { return }
        place = new
        goBack()
        tell { [self] in
            await pause(1.2)
            await moment(nil, new.arrival)
        }
    }

    func explore() {
        guard screen == .place, !walking, let place else { return }
        let find = save.explore(place, using: &rng)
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
                await moment(nil, text)
            case .egg:
                await moment("egg", "You found an egg!")
                if !Task.isCancelled { showEgg() }
            case .wild(let wild):
                await moment(nil, "Something's coming!")
                if !Task.isCancelled { fight(wild, boss: false) }
            }
        }
        walking = true
    }

    func challengeBoss() {
        guard screen == .place, !walking, let place, save.bossIsReady(in: place) else { return }
        fight(place.boss, boss: true)
    }

    // MARK: Battle

    private func fight(_ wild: Monster, boss: Bool) {
        guard let mine = save.monster else { return }
        let b = Battle(mine: mine, wild: wild, isBoss: boss)
        battle = b
        myHP = b.myHP
        wildHP = b.wildHP
        line = ""
        screen = .battle
        sounds.ambience(nil)
        sounds.play(boss ? .boss : .arena)
        tell { [self] in
            await pause(0.8)   // VoiceOver reads the new screen first
            await play(b.opening(), boss: boss)
            await moment(nil, b.turnCall)
        }
    }

    func choose(_ move: Move) {
        guard !busy, var b = battle, b.outcome == nil else { return }
        let beats = b.take(move)
        battle = b
        tell { [self] in
            await play(beats, boss: b.isBoss)
            guard !Task.isCancelled else { return }
            if let outcome = b.outcome {
                await end(outcome, boss: b.isBoss)
            } else if beats.count > 1 {
                await moment(nil, b.turnCall)
            }
        }
    }

    func sayStatus() {
        guard !busy, let battle else { return }
        tell { [self] in await moment(nil, battle.status) }
    }

    private func play(_ beats: [Beat], boss: Bool) async {
        for beat in beats {
            guard !Task.isCancelled else { return }
            myHP = beat.mineHP
            wildHP = beat.wildHP
            let pan: Float = beat.side == .mine ? -0.8 : beat.side == .wild ? 0.8 : 0
            switch beat.sound {
            case .cry(let e):
                let rate = beat.side == .mine ? Self.youngRate : boss ? Self.elderRate : 1
                await moment("cry_\(e.rawValue)", pan: pan, rate: rate, longest: boss ? 5 : 3, beat.text)
            case .attack(let e): await moment("attack_\(e.rawValue)", pan: pan, beat.text)
            case .hit: await moment("hit", pan: pan, beat.text)
            case .faint: await moment("faint", pan: pan, longest: 3, beat.text)
            case nil: await moment(nil, beat.text)
            }
        }
    }

    private func end(_ outcome: Battle.Outcome, boss: Bool) async {
        guard let place else { return goHome() }
        let bossWasReady = save.bossIsReady(in: place)
        let firstTime = !save.hasBeatenBoss(place)
        let levelBefore = save.monster?.level ?? 0
        let opened = save.record(outcome, in: place, boss: boss)
        store()
        screen = .result
        guard let m = save.monster else { return }
        guard outcome == .won else {
            sounds.play(.lose)
            await pause(1.5)
            if m.level > levelBefore {
                await moment("level_up", "\(m.name) lost, but learned from it! Now level \(m.level), with \(m.skillPoints) skill \(m.skillPoints == 1 ? "point" : "points").")
            } else {
                await moment(nil, "\(m.name) lost this one. Lose again and you'll learn something from it.")
            }
            return
        }
        sounds.play(.win)
        if boss { sounds.play("crowd") }
        await pause(1.5)
        var text = "You won! \(m.name) is now level \(m.level) and has \(m.skillPoints) skill \(m.skillPoints == 1 ? "point" : "points")."
        if let opened {
            text += " You beat \(place.boss.name)! \(opened.name) is now open."
        } else if boss && firstTime {
            text += " You beat \(place.boss.name), the last boss! You're a champion."
        } else if !bossWasReady && save.bossIsReady(in: place) {
            text += " Something big is awake. The boss of \(place.name) is ready for you."
        }
        await moment("level_up", text)
    }
}
