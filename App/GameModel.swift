import MonsterCore
import SwiftUI

@MainActor
final class GameModel: ObservableObject {
    enum Screen { case title, egg, naming, home, battle, result }

    /// A young monster's cry is the grown one's, higher and faster.
    static let youngRate: Float = 1.45

    @Published private(set) var screen = Screen.title
    @Published private(set) var save: SaveGame
    @Published private(set) var battle: Battle?
    /// Health as heard so far, so the screen never gives away what's about to happen.
    @Published private(set) var myHP = 0
    @Published private(set) var wildHP = 0
    @Published private(set) var line = ""
    @Published private(set) var busy = false
    @Published private(set) var cracks = 0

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
        if save.monster == nil {
            cracks = 0
            line = "An egg! Something inside is moving. Tap the egg to help it hatch."
            screen = .egg
        } else {
            goHome()
        }
    }

    func tapEgg() {
        guard screen == .egg, !busy, save.monster == nil else { return }
        cracks += 1
        if cracks < 3 {
            tell { [self] in
                await moment("egg", cracks == 1 ? "It moved! Tap again." : "The shell is cracking! One more tap.")
            }
            return
        }
        let element = Element.allCases.randomElement()!
        save.monster = Monster(element: element)
        store()
        tell { [self] in
            await moment("egg_hatch", longest: 3, "It's hatching!")
            await moment("cry_\(element.rawValue)", rate: Self.youngRate, longest: 3,
                         "You got a \(element.speciesName)! It's a \(element.rawValue) monster.")
            if !Task.isCancelled { screen = .naming }
        }
    }

    func name(_ name: String) {
        save.monster?.rename(name)
        store()
        goHome()
        guard let m = save.monster else { return }
        tell { [self] in
            await pause(0.8)
            await moment("cry_\(m.element.rawValue)", rate: Self.youngRate, longest: 3, "\(m.name) likes that name!")
        }
    }

    // MARK: Home

    func goHome() {
        story?.cancel()
        speaker.stop()
        sounds.stopEffects()
        busy = false
        sounds.quietMusic = false
        battle = nil
        screen = .home
        sounds.play(.explore)
    }

    func hearCry() {
        guard let m = save.monster else { return }
        sounds.play("cry_\(m.element.rawValue)", rate: Self.youngRate)
    }

    // MARK: Battle

    func fight() {
        var rng = SystemRandomNumberGenerator()
        guard let mine = save.monster, let wild = save.nextWild(using: &rng) else { return }
        let b = Battle(mine: mine, wild: wild)
        battle = b
        myHP = b.myHP
        wildHP = b.wildHP
        line = ""
        screen = .battle
        sounds.play(.arena)
        tell { [self] in
            await pause(0.8)   // VoiceOver reads the new screen first
            await play(b.opening())
            await moment(nil, "Your turn!")
        }
    }

    func choose(_ move: Move) {
        guard !busy, var b = battle, b.outcome == nil else { return }
        let beats = b.take(move)
        battle = b
        tell { [self] in
            await play(beats)
            guard !Task.isCancelled else { return }
            if let outcome = b.outcome {
                await end(outcome)
            } else if beats.count > 1 {
                await moment(nil, "Your turn!")
            }
        }
    }

    func sayStatus() {
        guard !busy, let battle else { return }
        tell { [self] in await moment(nil, battle.status) }
    }

    private func play(_ beats: [Beat]) async {
        for beat in beats {
            guard !Task.isCancelled else { return }
            myHP = beat.mineHP
            wildHP = beat.wildHP
            let pan: Float = beat.side == .mine ? -0.8 : beat.side == .wild ? 0.8 : 0
            switch beat.sound {
            case .cry(let e):
                await moment("cry_\(e.rawValue)", pan: pan, rate: beat.side == .mine ? Self.youngRate : 1, longest: 3, beat.text)
            case .attack(let e): await moment("attack_\(e.rawValue)", pan: pan, beat.text)
            case .hit: await moment("hit", pan: pan, beat.text)
            case .faint: await moment("faint", pan: pan, longest: 3, beat.text)
            case .crowd: await moment("crowd", beat.text)
            case nil: await moment(nil, beat.text)
            }
        }
    }

    private func end(_ outcome: Battle.Outcome) async {
        save.record(outcome)
        store()
        screen = .result
        guard let m = save.monster else { return }
        if outcome == .won {
            sounds.play(.win)
            sounds.play("crowd")
            await pause(1.5)
            await moment("level_up", "You won! \(m.name) is now level \(m.level).")
        } else {
            sounds.play(.lose)
            await pause(1.5)
            await moment(nil, "\(m.name) lost this one. After a rest, you can try again.")
        }
    }
}
