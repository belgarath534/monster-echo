import MonsterCore
import SwiftUI

@MainActor
final class GameModel: ObservableObject {
    enum Screen {
        case title, egg, naming, home, monsters, skills, place, dungeon, town, shop, smith, nest, quests, book, bag, meeting, echo, merchant, houses, house, arena, shrine, online, battle, result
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
    /// Whose house you're in.
    @Published private(set) var visiting: Neighbor?
    /// The monster you're about to swap with Tobin.
    @Published private(set) var swapping: Int?
    /// The first parent picked in the nest.
    @Published private(set) var parent: Int?
    /// What's to the left, ahead and to the right.
    private var trail: [Find] = []
    /// The wild monster in front of you, before you've decided what to do.
    @Published private(set) var met: Monster?
    @Published private(set) var song: EchoSong?
    enum Singer { case lock, monster, shrine }
    @Published private(set) var singer = Singer.lock
    /// The strange merchant's two offers.
    @Published private(set) var deals: [Deal] = []
    /// A gift is on its way out or being opened.
    @Published private(set) var gifting = false
    private var venue: Venue?
    private var rng = SystemRandomNumberGenerator()
    /// Walking, until you know what you found. Talking can be interrupted, this can't.
    private var walking = false
    /// A song is playing: wait until it's over to answer.
    private var singing = false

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
        singing = false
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
        if case .arena = venue { return goToArena() }
        if case .quietMan = venue {
            venue = nil
            return open(.houses)
        }
        guard let place else { return goHome() }
        settle()
        line = ""
        screen = .place
        sounds.play(.explore)
        sounds.ambience([place.rawValue] + (weather.rain ? ["rain"] : []))
        met = nil
        song = nil
        trail = save.trail(place, weather: weather, using: &rng)
        store()
        tell { [self] in
            await pause(1)
            await hearTrail()
        }
    }

    /// One of the plain screens, reached from home or town.
    func open(_ new: Screen) {
        settle()
        visiting = nil
        swapping = nil
        let inTown: [Screen] = [.town, .shop, .smith, .nest, .houses]
        sounds.ambience(inTown.contains(new) ? ["town"] : [])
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

    // MARK: Gifts

    func clearLine() { line = "" }

    /// It leaves your save for good only once it's really sent.
    func sendGift(to friend: Friend, _ online: Online, _ wrap: (inout SaveGame) -> Gift?) {
        guard !gifting else { return }
        var after = save
        guard let gift = wrap(&after) else { return }
        save = after
        gifting = true
        Task {
            var text = "Your gift is on its way to \(friend.name)!"
            var sent = true
            do { try await online.send(gift, to: friend) } catch {
                sent = false
                save.putBack(gift)
                text = (error as? Online.GiftProblem) == .dailyLimit ? "That's five gifts today. You can send more tomorrow."
                    : "The gift couldn't be sent, so you still have it. Check your internet and try again."
            }
            store()
            gifting = false
            guard screen == .online else { return }
            tell { [self] in sent ? await moment("sparkle", text) : await say(text) }
        }
    }

    func openGift(_ waiting: WaitingGift, _ online: Online) {
        guard !gifting else { return }
        gifting = true
        Task {
            var text = "That gift couldn't be opened. Check your internet and try again."
            var opened = false
            if (try? await online.claim(waiting)) != nil {
                opened = true
                text = Gift(text: waiting.text).map { save.receive($0) } ?? "Oh. Something in this gift wasn't right, so it fell apart."
                store()
            }
            gifting = false
            guard screen == .online else { return }
            tell { [self] in opened ? await moment("chest", "A gift from \(waiting.from)! " + text) : await say(text) }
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
            let silent = save.breedProblem(first, index) == .silent
            tell { [self] in await say(silent ? "One of them has no echo to give. Get it back first." : "You need one female and one male.") }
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

    // MARK: Houses

    var isNight: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 20 || hour < 6
    }

    func visit(_ n: Neighbor) {
        settle()
        if SaveGame.isLocked(n, night: isNight) {
            tell { [self] in await moment("knock", longest: 1.2, "Locked. Nobody answers. But something inside knocks back. Maybe at night.") }
            return
        }
        visiting = n
        swapping = nil
        line = ""
        screen = .house
        sounds.ambience(n == .nobody ? [] : ["town"])
        tell { [self] in
            await pause(0.8)
            await moment("knock", longest: 4, n.inside)
            if let want = save.want(of: n) { await say(Self.ask(want)) }
        }
    }

    static func ask(_ want: Neighbor.Want) -> String {
        switch want {
        case .loot(let l, let count): return "\"Could you find me \(count) of these? \(l.name). I'll make it worth your while.\""
        case .monster(let s): return "\"Can you show me a real \(s.name)? Pleeease? I just want to look!\""
        }
    }

    func chat() {
        guard let n = visiting else { return }
        tell { [self] in
            await say(n.chat.randomElement()!)
            if n == .nobody && !save.knowsQuietMan { await say("You feel like the neighbors know more about this house than they've told you.") }
        }
    }

    func helpNeighbor() {
        guard let n = visiting else { return }
        guard let answer = save.help(n) else {
            if let want = save.want(of: n) { tell { [self] in await say("Not yet. " + Self.ask(want)) } }
            return
        }
        store()
        tell { [self] in
            await moment("sparkle", longest: 1, answer)
            await sayNews()
            store()
        }
    }

    func learn(_ special: Special) {
        guard save.learn(special), let m = save.monster else {
            let text = save.monster?.special == special ? "\"It knows that one already.\"" : "\"Lessons are \(Special.price) coins. My knees aren't free.\""
            tell { [self] in await say(text) }
            return
        }
        store()
        tell { [self] in await moment("level_up", longest: 1, "\(m.name) learned \(special.name)! \(special.about) It uses \(Special.energy) energy.") }
    }

    /// The first tap asks, the second one swaps.
    func offerSwap(_ index: Int) {
        guard let offer = save.swapOffer(for: index), save.canSwap(index) else { return }
        let mine = save.monsters[index]
        guard swapping == index else {
            swapping = index
            tell { [self] in
                await cry(offer, longest: 2, "\"My \(offer.kind), level \(offer.level), for your \(mine.name)?\" It's for good. Tap \(mine.name) again to swap.")
            }
            return
        }
        swapping = nil
        guard let new = save.swap(index) else { return }
        store()
        tell { [self] in await cry(new, longest: 2, "\"Deal! I'll take good care of \(mine.name)!\" The \(new.species.name) is yours now.") }
    }

    // MARK: Arena

    func goToArena() {
        settle()
        auto = false
        place = nil
        venue = .arena(rank: save.rank)
        line = ""
        screen = .arena
        sounds.play(.explore)
        sounds.ambience(["town"])
        let next = save.challenger
        tell { [self] in
            await pause(1)
            await say("\(next.name) is waiting for you. \(next.hello)")
        }
    }

    func leaveArena() {
        venue = nil
        open(.town)
    }

    func fightChallenger() {
        guard screen == .arena else { return }
        fight(save.challenger.monster, in: .arena(rank: save.rank))
    }

    // MARK: Places

    func go(to new: Place) {
        guard save.isOpen(new) else { return }
        weather = Weather(night: isNight, rain: new.hasRain && Int.random(in: 0..<10) < 3)
        venue = nil
        place = new
        goBack()
        var text = new.arrival
        if weather.rain { text += " It's raining." }
        if weather.night { text += " It's night. Different monsters are out." }
        tell { [self] in
            await pause(1.2)
            await say(text + " Listen for what's on the left, ahead and on the right, then pick a way.")
            await hearTrail()
        }
    }

    /// Plays what's to the left, ahead and to the right, in that order.
    private func hearTrail() async {
        guard screen == .place, trail.count == 3 else { return }
        sounds.quietMusic = true
        for (find, pan) in zip(trail, [Float(-0.95), 0, 0.95]) {
            guard !Task.isCancelled else { return }
            let length: Double
            switch find {
            case .wild(let m): length = sounds.cry(m, pan: pan, rate: 1, volume: 0.6)
            case .loot: length = sounds.play("sparkle", pan: pan)
            case .chest: length = sounds.play("chest", pan: pan)
            case .egg: length = sounds.play("egg", pan: pan)
            case .merchant: length = sounds.play("merchant", pan: pan)
            case .quiet: length = sounds.play("wind", pan: pan)
            }
            // One side at a time: a long cry never runs into the next one.
            await pause(min(length, 2.2))
            guard !Task.isCancelled else { return }
            sounds.stopEffects()
            await pause(0.25)
        }
    }

    func listen() {
        guard screen == .place, !walking else { return }
        tell { [self] in await hearTrail() }
    }

    /// 0 is left, 1 ahead, 2 right.
    func walk(_ way: Int) {
        guard screen == .place, !walking, let place, trail.indices.contains(way) else { return }
        let find = trail[way]
        trail = save.trail(place, weather: weather, using: &rng)
        switch find {
        case .egg(let egg): save.keep(egg)
        case .loot(let loot): save.pickUp(loot)
        default: break
        }
        store()
        tell { [self] in
            sounds.quietMusic = true
            await pause(min(sounds.play("footsteps", pan: Float(way - 1) * 0.6), 2))
            switch find {
            case .quiet(let text):
                await say(text)
                await walkOn()
            case .loot(let loot):
                await moment("sparkle", longest: 1, "You found: \(loot.name)! \(loot.about)")
                await walkOn()
            case .egg:
                await moment("egg", "You found an egg!")
                if !Task.isCancelled { showEgg() }
            case .chest:
                await moment("chest", "A locked chest! The lock hums a song.")
                if !Task.isCancelled { startSong(save.song(in: place, using: &rng), by: .lock) }
            case .merchant:
                if !Task.isCancelled { meetMerchant() }
            case .wild(let wild):
                if !Task.isCancelled { meet(wild) }
            }
        }
        walking = true
    }

    private func walkOn() async {
        await sayNews()
        store()
        guard !Task.isCancelled else { return }
        walking = false
        await hearTrail()
    }

    // MARK: Meeting a wild monster

    private func meet(_ wild: Monster) {
        met = wild
        save.meet(wild)
        store()
        line = ""
        screen = .meeting
        tell { [self] in
            await pause(0.8)
            sounds.quietMusic = true
            await say("A wild \(wild.species.name), level \(wild.level). It's watching you.", after: min(sounds.cry(wild, rate: 1), 3))
        }
    }

    func fightMet() {
        guard screen == .meeting, let met, let place else { return }
        fight(met, in: .place(place, boss: false))
    }

    func befriendMet() {
        guard screen == .meeting, let met, let place else { return }
        startSong(save.song(in: place, for: met, using: &rng), by: .monster)
    }

    func hearMet() {
        guard let met else { return }
        sounds.stopEffects()
        sounds.cry(met, rate: 1)
    }

    // MARK: The strange merchant

    private func meetMerchant() {
        deals = save.deals(using: &rng)
        line = ""
        screen = .merchant
        let two = deals
        tell { [self] in
            await pause(0.8)
            await moment("merchant", longest: 2.5, Deal.hellos.randomElement()!)
            await say("He opens his coat. \(two[0].title). \(two[0].pitch) Or: \(two[1].title). \(two[1].pitch)")
        }
    }

    func take(_ deal: Deal) {
        guard screen == .merchant, !walking, deals.contains(deal), let place else { return }
        guard let result = save.take(deal, in: place, using: &rng) else {
            tell { [self] in await moment("giggle", longest: 1.2, "\"You can't pay that. But I like that you tried.\"") }
            return
        }
        store()
        tell { [self] in
            await moment("giggle", longest: 1.5, result)
            await sayNews()
            await say(Deal.goodbyes.randomElement()!)
            if !Task.isCancelled { goBack() }
        }
        walking = true
    }

    // MARK: Echo songs

    private func startSong(_ new: EchoSong, by who: Singer) {
        song = new
        singer = who
        line = ""
        screen = .echo
        tell { [self] in
            await pause(0.8)
            switch who {
            case .lock: await say("Listen to the lock, then echo it back.")
            case .monster: await say("It's singing to you. Listen, then echo it back.")
            case .shrine: await say("The stones begin to sing. Listen, then echo them back.")
            }
            await playSong()
        }
        singing = true
    }

    private func playSong() async {
        guard let song else { return }
        sounds.quietMusic = true
        await pause(0.3)
        for note in song.notes {
            guard !Task.isCancelled else { return }
            sounds.play("attack_\(note.rawValue)")
            await pause(1.1)
        }
        guard !Task.isCancelled else { return }
        singing = false
        await say("Your turn. \(song.notes.count) sounds.")
    }

    /// Hearing it again is always fine, and starts your answer over.
    func hearSong() {
        guard screen == .echo, !walking, let old = song else { return }
        song = old.fromTheStart
        tell { [self] in await playSong() }
        singing = true
    }

    func answer(_ note: Element) {
        guard screen == .echo, !singing, !walking, var now = song else { return }
        let result = now.answer(note)
        song = now
        guard result != .right else {
            // Answering cuts off "your turn".
            story?.cancel()
            speaker.stop()
            busy = false
            sounds.stopEffects()
            sounds.quietMusic = true
            sounds.play("attack_\(note.rawValue)")
            return
        }
        let wild = singer == .monster ? met : nil
        tell { [self] in
            sounds.play("attack_\(note.rawValue)")
            await pause(0.9)
            if singer == .shrine { return await endShrineSong(result) }
            guard let place else { return goHome() }
            if result == .finished, let wild {
                await makeFriend(wild, in: place)
            } else if result == .finished {
                let found = save.openChest(in: place, using: &rng)
                store()
                await moment("chest_open", longest: 2.5, "It's open! \(found.coins) coins, and: \(found.loot.name)! \(found.loot.about)")
                await sayNews()
                store()
                if !Task.isCancelled { goBack() }
            } else if let wild {
                await say("That's not its song. It attacks!")
                if !Task.isCancelled { fight(wild, in: .place(place, boss: false)) }
            } else {
                await moment("chest", "Wrong sound. The lock snaps shut for good.")
                if !Task.isCancelled { goBack() }
            }
        }
        walking = true
    }

    // MARK: The shrine

    func goToShrine() {
        settle()
        place = nil
        venue = nil
        met = nil
        line = ""
        screen = .shrine
        sounds.play(.explore)
        sounds.ambience(["shrine"])
        let silent = save.silentMonsters.map { save.monsters[$0].name }
        tell { [self] in
            await pause(1)
            if silent.isEmpty {
                await say(save.canBeBlessed ? "Old stones in a ring. When you breathe, they hum. Sing with them, and they'll bless your next fights."
                    : "The stones are still humming your song from today.")
            } else {
                await say("The stones go quiet when they see \(silent.joined(separator: " and ")). They know what's missing. Sing with them, and call the echo home.")
            }
        }
    }

    func singAtShrine() {
        guard screen == .shrine else { return }
        startSong(save.shrineSong(using: &rng), by: .shrine)
    }

    private func endShrineSong(_ result: EchoSong.Answer) async {
        if result == .finished {
            let who = save.silentMonsters.first
            let text = save.finishShrineSong()
            store()
            await moment(who == nil ? "evolve" : "jar_break", longest: 2.5, text)
            if let who { await cry(save.monsters[who], "\(save.monsters[who].name) sings, and you can hear how happy it is.") }
        } else {
            await say("Not quite. The stones wait. You can always try again.")
        }
        if !Task.isCancelled { goToShrine() }
    }

    // MARK: The man with no echo

    var canFaceQuietMan: Bool { save.knowsQuietMan && !save.quietManIsGone && isNight }

    func faceQuietMan() {
        guard screen == .house, visiting == .nobody, canFaceQuietMan else { return }
        fight(save.hush(using: &rng), in: .quietMan)
    }

    private func makeFriend(_ wild: Monster, in place: Place) async {
        let report = save.befriend(wild, in: place, using: &rng)
        store()
        sounds.quietMusic = true
        await say("You sound just like it! The \(wild.kind) is your friend now.", after: min(sounds.cry(wild, rate: 1), 2.5))
        guard let m = save.monster else { return }
        await moment("level_up", longest: 1, "\(m.name) learned the song too, and is now level \(m.level).")
        if report.evolved { await evolve(m) }
        await sayNews()
        store()
        if !Task.isCancelled { goBack() }
    }

    private func evolve(_ m: Monster) async {
        await moment("evolve", longest: 3, "Wait. \(m.name) is evolving!")
        await cry(m, "\(m.name) is now a \(m.kind)! Stronger, and with a deeper cry.")
    }

    // MARK: Your bag

    func use(_ loot: Loot) {
        if battle != nil {
            guard !busy, screen == .battle, loot.use == .battle, battle?.outcome == nil, save.use(loot) else { return }
            store()
            turn { $0.use(loot) }
            return
        }
        guard loot.use == .anytime, let before = save.monster, save.use(loot), let m = save.monster else { return }
        store()
        tell { [self] in
            if loot == .echoCandy {
                await moment("level_up", longest: 1, "\(m.name) loves it! Now level \(m.level).")
                if m.stage != before.stage { await evolve(m) }
            } else {
                await moment("sparkle", longest: 1, "The chime rings out. Rare monsters are listening for your next \(save.chimeLeft) walks.")
            }
        }
    }

    func sellAll() {
        let value = save.sellAll()
        store()
        tell { [self] in
            if value == 0 { await say("You don't have anything the shop buys. Look for leaves, pearls, stones and old coins.") } else {
                await moment("coins", longest: 0.8, "Sold for \(value) coins! You have \(save.coins).")
            }
        }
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
        var trainer: Trainer?
        switch new {
        case .place(_, let isBoss): boss = isBoss
        case .dungeon(let floor):
            boss = SaveGame.isBossFloor(floor)
            intro = boss ? "Floor \(floor). \(save.bossLine)" : "Floor \(floor)."
        case .quietMan:
            boss = true
            intro = save.quietManLine
        case .arena(let rank):
            boss = Trainer.isChampion(rank)
            trainer = save.challenger
            intro = boss ? "Welcome to the arena! Tonight, a champion!" : "Welcome to the arena!"
        }
        if boss { auto = false }   // bosses are yours
        venue = new
        save.meet(wild)
        store()
        let b = trainer.map { Battle(mine: mine, trainer: $0, isChampion: boss, isBlessed: save.blessedLeft > 0) }
            ?? Battle(mine: mine, wild: wild, isBoss: boss, isBlessed: save.blessedLeft > 0)
        battle = b
        myHP = b.myHP
        wildHP = b.wildHP
        line = ""
        screen = .battle
        sounds.ambience([])
        sounds.play(boss ? .boss : .arena)
        tell { [self] in
            await pause(0.8)   // VoiceOver reads the new screen first
            if trainer != nil { sounds.play("crowd", volume: 0.6) }
            if new == .quietMan { await pause(min(sounds.play("giggle"), 1.5)) }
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
            if venue == .quietMan { sounds.play("jar_break") } else if b.isBoss || b.trainer != nil { sounds.play("crowd") }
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
            if venue == .quietMan { await moment("jar_close", longest: 3, "Something is wrong.") }
        }
        if outcome == .won, let trainer = b.trainer { await say("\(trainer.name): \(trainer.goodbye)") }
        if report.evolved {
            await evolve(m)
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
