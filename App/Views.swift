import MonsterCore
import SwiftUI

struct RootView: View {
    @EnvironmentObject var game: GameModel

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                switch game.screen {
                case .title: TitleView()
                case .egg: EggView()
                case .naming: NamingView()
                case .home: HomeView()
                case .monsters: MonstersView()
                case .skills: SkillsView()
                case .place: PlaceView()
                case .dungeon: DungeonView()
                case .town: TownView()
                case .shop: ShopView()
                case .smith: SmithView()
                case .nest: NestView()
                case .quests: QuestsView()
                case .book: BookView()
                case .bag: BagView()
                case .meeting: MeetingView()
                case .echo: EchoView()
                case .merchant: MerchantView()
                case .houses: HousesView()
                case .house: HouseView()
                case .arena: ArenaView()
                case .shrine: ShrineView()
                case .online: OnlineView()
                case .battle: BattleView()
                case .result: ResultView()
                }
            }
            .padding()
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
        }
    }
}

struct BigButton: View {
    let title: String
    var hint = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 60)
        }
        .buttonStyle(.borderedProminent)
        .foregroundStyle(.black)
        .accessibilityHint(hint)
    }
}

struct Heading: View {
    let text: String
    var body: some View {
        Text(text).font(.largeTitle.bold()).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
    }
}

struct TitleView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Monster Echo")
        Text("Best with headphones.")
        BigButton(title: game.save.monster == nil ? "Start" : "Continue") { game.start() }
    }
}

struct EggView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: game.save.monsters.isEmpty ? "Your First Egg" : "An Egg")
        Text(game.line).font(.title3).multilineTextAlignment(.center)
        Button { game.tapEgg() } label: {
            Text("🥚").font(.system(size: 180)).frame(maxWidth: .infinity, minHeight: 300)
        }
        .accessibilityLabel("Egg")
        .accessibilityValue(game.cracks == 0 ? "" : "Cracking")
    }
}

struct NamingView: View {
    @EnvironmentObject var game: GameModel
    @State private var name = ""
    var body: some View {
        let kind = game.save.monsters.last?.species.name ?? "monster"
        Heading(text: "Name Your \(kind)")
        TextField("Name", text: $name)
            .font(.title2)
            .textFieldStyle(.roundedBorder)
            .submitLabel(.done)
            .onSubmit { game.name(name) }
        BigButton(title: "Done", hint: "Leave the name empty to call it \(kind).") { game.name(name) }
    }
}

/// "1 coin", "2 coins"
func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

/// The way back at the bottom of a screen.
struct BackButton: View {
    let title: String
    let action: () -> Void
    var body: some View { Button(title, action: action).font(.title3).padding() }
}

struct Purse: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Text("\(count(game.save.coins, "coin")), \(count(game.save.orbs, "orb"))").font(.title3)
    }
}

struct Line: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Text(game.line).font(.title3).multilineTextAlignment(.center).frame(minHeight: 70)
            .accessibilityHidden(game.line.isEmpty)
    }
}

struct HomeView: View {
    @EnvironmentObject var game: GameModel
    @EnvironmentObject var online: Online
    var body: some View {
        if let m = game.save.monster {
            Heading(text: m.name)
            Text("Level \(m.level) \(m.kind). \(m.maxHP) health.").font(.title3)
            Purse()
            if !game.save.eggs.isEmpty {
                BigButton(title: "Hatch an Egg, \(game.save.eggs.count) waiting") { game.showEgg() }
            }
            ForEach(Place.allCases, id: \.self) { place in
                if game.save.isOpen(place) {
                    BigButton(title: "Go to \(place.name)") { game.go(to: place) }
                } else if let before = place.previous {
                    Text("\(place.name) is locked. Beat the boss of \(before.name) to open it.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            BigButton(title: "The Dungeon, Floor \(game.save.floor)") { game.goToDungeon() }
            BigButton(title: "Echo Shrine\(game.save.silentMonsters.isEmpty ? "" : ", an echo is missing")", hint: "Sing with the old stones for a blessing, or to call a stolen echo home.") { game.goToShrine() }
            BigButton(title: "Friends and Chat\(onlineNews)") {
                online.open(.main)
                game.open(.online)
            }
            BigButton(title: "Bag", hint: "Things you've found.") { game.open(.bag) }
            BigButton(title: "Town", hint: "The arena, houses to visit, the shop, the blacksmith and the nest.") { game.open(.town) }
            BigButton(title: "Your Monsters, \(game.save.monsters.count)", hint: "Pick who fights.") { game.open(.monsters) }
            BigButton(title: "Upgrade Skills, \(count(m.skillPoints, "point"))", hint: "Make \(m.name) stronger.") { game.open(.skills) }
            BigButton(title: "Daily Quests, \(game.save.quests.filter(\.isDone).count) of \(game.save.quests.count) done") { game.open(.quests) }
            BigButton(title: "Monster Book") { game.open(.book) }
            BigButton(title: "Hear \(m.name)") { game.hearCry() }
        }
    }
}

extension HomeView {
    private var onlineNews: String {
        (online.gifts.isEmpty ? "" : ", \(count(online.gifts.count, "gift"))")
            + (online.requests.isEmpty ? "" : ", \(count(online.requests.count, "friend request"))")
    }
}

struct MonstersView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Your Monsters")
        ForEach(Array(game.save.monsters.enumerated()), id: \.offset) { i, m in
            let fighting = i == game.save.active
            BigButton(title: "\(m.name), level \(m.level) \(m.kind)\(fighting ? " ✓" : "")",
                      hint: fighting ? "" : "Makes \(m.name) your fighter.") { game.pick(i) }
                .accessibilityLabel("\(m.name), level \(m.level) \(m.kind), \(m.element.rawValue), \(m.maxHP) health")
                .accessibilityAddTraits(fighting ? .isSelected : [])
        }
        BackButton(title: "Home") { game.goHome() }
    }
}

struct SkillsView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let m = game.save.monster {
            Heading(text: "\(m.name)'s Skills")
            Text("\(count(m.skillPoints, "skill point")). You get one every level.").font(.title3)
            BigButton(title: "Attack, upgraded \(count(m.attackUps, "time"))",
                      hint: "Uses 1 point. Every attack does \(Monster.attackPercentPerUp) percent more damage.") { game.upgrade(.attack) }
                .disabled(m.skillPoints == 0)
            BigButton(title: "Health, \(m.maxHP)",
                      hint: "Uses 1 point. \(Monster.healthPerUp) more health.") { game.upgrade(.health) }
                .disabled(m.skillPoints == 0)
            BackButton(title: "Home") { game.goHome() }
        }
    }
}

struct PlaceView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let place = game.place {
            let left = Place.winsForBoss - game.save.wins(in: place)
            Heading(text: place.name)
            Line()
            HStack {
                BigButton(title: "Left") { game.walk(0) }
                BigButton(title: "Ahead") { game.walk(1) }
                BigButton(title: "Right") { game.walk(2) }
            }
            BigButton(title: "Listen Again", hint: "Twinkling is an item. Rattling is a chest. Ticking is an egg. Humming is somebody strange. Wind is nothing much. Anything else is a monster.") { game.listen() }
            if game.save.bossIsReady(in: place) {
                BigButton(title: "Fight \(place.boss.name)",
                          hint: "The boss. Level \(place.boss.level)\(game.save.hasBeatenBoss(place) ? ", already beaten." : ".")") { game.challengeBoss() }
            } else {
                Text("Win or befriend \(left) more here to meet the boss.")
            }
            BackButton(title: "Home") { game.goHome() }
        }
    }
}

struct DungeonView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        let save = game.save
        Heading(text: "The Dungeon")
        Text("Floor \(save.floor)\(SaveGame.isBossFloor(save.floor) ? ", a boss floor" : ""). Deepest cleared: \(save.deepest).").font(.title3)
        if save.trips > 0 { Text("Echo Stone trips: \(save.trips). Rewards are \(Int(save.tripBonus * 100)) percent.") }
        Line()
        BigButton(title: "Enter Floor \(save.floor)", hint: "There's a boss every 10 floors. If you lose, you try the same floor again.") { game.enterFloor() }
        if save.echoStones > 0 && save.floor > 1 {
            BigButton(title: "Use an Echo Stone, \(save.echoStones)",
                      hint: "Takes you back to floor 1. From then on the dungeon pays more.") { game.useEchoStone() }
        }
        BackButton(title: "Home") { game.goHome() }
    }
}

struct TownView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Town")
        Purse()
        BigButton(title: "Arena, Rank \(game.save.rank)", hint: "Fight other trainers. Every fifth one is a champion.") { game.goToArena() }
        BigButton(title: "Visit Houses", hint: "Meet the neighbors.") { game.open(.houses) }
        BigButton(title: "Shop", hint: "Potions, eggs, gear and Echo Stones, for coins.") { game.open(.shop) }
        BigButton(title: "Blacksmith", hint: "Upgrades gear and power moves, for orbs.") { game.open(.smith) }
        BigButton(title: "Nest", hint: "Two monsters can make an egg here.") { game.open(.nest) }
        BackButton(title: "Home") { game.goHome() }
    }
}

struct HousesView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Houses")
        ForEach(Neighbor.allCases, id: \.self) { n in
            let locked = SaveGame.isLocked(n, night: game.isNight)
            BigButton(title: n.house + (locked ? ", locked" : game.save.canHelp(n) ? ", you have what they want" : "")) { game.visit(n) }
                .opacity(locked ? 0.5 : 1)
        }
        Line()
        BackButton(title: "Town") { game.open(.town) }
    }
}

struct HouseView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let n = game.visiting {
            Heading(text: n.house)
            Line()
            BigButton(title: n == .nobody ? "Look Around" : "Talk to \(n.name)") { game.chat() }
            if let want = game.save.want(of: n) {
                BigButton(title: title(want), hint: game.save.canHelp(n) ? "" : "You don't have that yet.") { game.helpNeighbor() }
                    .opacity(game.save.canHelp(n) ? 1 : 0.5)
            }
            if n == .nobody && game.canFaceQuietMan {
                BigButton(title: "Face the Man With No Echo", hint: "If you lose, he takes your monster's echo.") { game.faceQuietMan() }
            }
            if n == .vera { lessons }
            if n == .tobin { swaps }
            BackButton(title: "Leave") { game.open(.houses) }
        }
    }

    private func title(_ want: Neighbor.Want) -> String {
        switch want {
        case .loot(let l, let n): return "Give \(n) of \(l.name), you have \(game.save.has(l))"
        case .monster(let s): return "Show a \(s.name)"
        }
    }

    @ViewBuilder private var lessons: some View {
        if let m = game.save.monster {
            Text("Special moves for \(m.name), \(Special.price) coins each. It can know one. Now: \(m.special?.name ?? "none").")
                .font(.title3).multilineTextAlignment(.center)
            Purse()
            ForEach(Special.allCases, id: \.self) { s in
                BigButton(title: "Learn \(s.name)", hint: s.about) { game.learn(s) }
                    .opacity(game.save.coins >= Special.price && m.special != s ? 1 : 0.5)
            }
        }
    }

    @ViewBuilder private var swaps: some View {
        let others = game.save.monsters.indices.filter(game.save.canSwap)
        if let first = others.first, let offer = game.save.swapOffer(for: first) {
            Text("\"Wanna swap? I have a \(offer.isRare ? "rare " : "")\(offer.species.name)!\" Your fighter stays with you.")
                .font(.title3).multilineTextAlignment(.center)
            ForEach(others, id: \.self) { i in
                let m = game.save.monsters[i]
                BigButton(title: game.swapping == i ? "Yes, swap \(m.name)" : "Swap \(m.name), level \(m.level) \(m.kind)") { game.offerSwap(i) }
            }
        }
    }
}

struct ShrineView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        let save = game.save, silent = save.silentMonsters
        Heading(text: "Echo Shrine")
        Line()
        if save.blessedLeft > 0 { Text("Blessed for \(count(save.blessedLeft, "more fight")).").font(.title3) }
        ForEach(silent, id: \.self) { i in Text("\(save.monsters[i].name) has no echo.").font(.title3) }
        BigButton(title: silent.isEmpty ? "Sing for a Blessing" : "Call the Echo Home",
                  hint: silent.isEmpty ? "One blessing a day. Your monsters hit harder for \(SaveGame.blessedFights) fights." : "A long song of 6 sounds. You can try as often as you like.") { game.singAtShrine() }
        BackButton(title: "Home") { game.goHome() }
    }
}

struct ArenaView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        let next = game.save.challenger, m = next.monster
        Heading(text: "Arena")
        Text("You're rank \(game.save.rank).\(Trainer.isChampion(game.save.rank) ? " This one's a champion!" : "")").font(.title3)
        Text("\(next.name) and \(m.name), level \(next.claim ?? String(m.level)) \(m.element.rawValue) monster.")
            .font(.title3).multilineTextAlignment(.center)
        Line()
        BigButton(title: "Fight \(next.name)") { game.fightChallenger() }
        BackButton(title: "Town") { game.leaveArena() }
    }
}

struct ShopView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        let save = game.save, name = save.monster?.name ?? ""
        Heading(text: "Shop")
        Purse()
        BigButton(title: "Sell What You Found, \(save.saleValue) coins", hint: "Leaves, pearls, stones and old coins.") { game.sellAll() }
        item(.potion, "Potion, you have \(save.potions)", "Gives back half of your health in a battle. Takes your turn.")
        item(.egg, "Mystery Egg", "One of the kinds you have the fewest of.")
        item(.claws, "Claws for \(name)", save.monster?.claws == 0 ? "More damage. The blacksmith can upgrade them." : "\(name) already has claws.")
        item(.armor, "Armor for \(name)", save.monster?.armor == 0 ? "More health. The blacksmith can upgrade it." : "\(name) already has armor.")
        item(.echoStone, "Echo Stone, you have \(save.echoStones)", "Takes you back to floor 1 of the dungeon, and the dungeon pays more from then on.")
        BackButton(title: "Town") { game.open(.town) }
    }

    private func item(_ item: SaveGame.Item, _ title: String, _ hint: String) -> some View {
        BigButton(title: "\(title), \(item.price) coins", hint: hint) { game.buy(item) }
            .opacity(game.save.canBuy(item) ? 1 : 0.5)
    }
}

struct SmithView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let m = game.save.monster {
            Heading(text: "Blacksmith")
            Text("\"Got orbs? I'll make \(m.name) hit like thunder.\"").font(.title3).multilineTextAlignment(.center)
            Purse()
            gear(.claws, "Claws", "More damage with every attack.")
            gear(.armor, "Armor", "More health.")
            gear(.power, "Power Moves", "Stronger power moves.")
            BackButton(title: "Town") { game.open(.town) }
        }
    }

    private func gear(_ gear: Monster.Gear, _ name: String, _ hint: String) -> some View {
        let level = game.save.monster?.forged(gear) ?? 0
        let price = game.save.forgePrice(gear)
        let state = price.map { "level \(level), upgrade for \(count($0, "orb"))" } ?? (level == 0 ? "buy in the shop first" : "level \(level), the best there is")
        return BigButton(title: "\(name), \(state)", hint: hint) { game.forge(gear) }
            .opacity(price.map { $0 <= game.save.orbs } == true ? 1 : 0.5)
    }
}

struct NestView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Nest")
        if let nest = game.save.nest {
            Text("There's an egg in the nest. Win \(count(nest.winsLeft, "more fight")) and it's ready to hatch.")
                .font(.title3).multilineTextAlignment(.center)
        } else {
            Text("Pick a female and a male. The baby's cry has both of them in it, it can learn a power move from each, and sometimes it's a secret hybrid.")
                .font(.title3).multilineTextAlignment(.center)
            ForEach(Array(game.save.monsters.enumerated()), id: \.offset) { i, m in
                let picked = game.parent == i
                BigButton(title: "\(m.name), level \(m.level) \(m.kind)\(picked ? " ✓" : "")") { game.pickParent(i) }
                    .accessibilityLabel("\(m.name), level \(m.level) \(m.kind), \(m.element.rawValue)")
                    .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        Line()
        BackButton(title: "Town") { game.open(.town) }
    }
}

struct QuestsView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Daily Quests")
        Text("Three new ones every day. \(Quest.reward) coins each, and an orb for all three.").multilineTextAlignment(.center)
        ForEach(Array(game.save.quests.enumerated()), id: \.offset) { _, q in
            Text("\(q.text). \(q.isDone ? "Done!" : "\(q.progress) of \(q.goal).")").font(.title3).padding(8)
        }
        BackButton(title: "Home") { game.goHome() }
    }
}

struct BookView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        let save = game.save
        Heading(text: "Monster Book")
        Text("You've had \(Species.allCases.filter(save.hasOwned).count) of \(Species.allCases.count) kinds. Tap one to hear it.").font(.title3)
        ForEach(Place.allCases, id: \.self) { place in page(place.name, Species.allCases.filter { $0.home == place }) }
        page("Hybrids", Species.allCases.filter(\.isHybrid))
        BackButton(title: "Home") { game.goHome() }
    }

    /// Headings, so VoiceOver can jump from place to place.
    @ViewBuilder private func page(_ title: String, _ kinds: [Species]) -> some View {
        Text("\(title), \(kinds.filter(game.save.hasOwned).count) of \(kinds.count)").font(.title2.bold()).accessibilityAddTraits(.isHeader)
        ForEach(kinds, id: \.self) { s in
            if game.save.hasSeen(s) {
                BigButton(title: "\(s.name), \(s.element.rawValue)\(game.save.hasOwned(s) ? "" : ", only seen")", hint: s.about) { game.hear(s) }
            } else {
                Text("Silence. \(clue(s))").foregroundStyle(.secondary).multilineTextAlignment(.center).padding(8)
            }
        }
    }

    private func clue(_ s: Species) -> String {
        guard let home = s.home else { return "Not born in the wild." }
        switch s.needs {
        case .night: return "Somewhere in \(home.name), at night."
        case .rain: return "Somewhere in \(home.name), when it rains."
        case nil: return "Somewhere in \(home.name)."
        }
    }
}

struct BagView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        let save = game.save, found = Loot.allCases.filter { save.has($0) > 0 }
        Heading(text: "Bag")
        if save.potions > 0 { Text("Potion, \(save.potions). For battles.").font(.title3) }
        if save.chimeLeft > 0 { Text("Lucky Chime ringing for \(count(save.chimeLeft, "more walk")).") }
        if found.isEmpty { Text("Nothing you've found yet. Listen for twinkling when you explore.").multilineTextAlignment(.center) }
        ForEach(found, id: \.self) { l in
            if l.use == .anytime {
                BigButton(title: "Use \(l.name), \(save.has(l))", hint: l.about) { game.use(l) }
            } else {
                Text("\(l.name), \(save.has(l)). \(l.about)").font(.title3).multilineTextAlignment(.center).padding(8)
            }
        }
        BackButton(title: "Home") { game.goHome() }
    }
}

struct MeetingView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let m = game.met {
            Heading(text: "A Wild \(m.species.name)")
            Text("Level \(m.level), \(m.element.rawValue).").font(.title3)
            Line()
            BigButton(title: "Befriend", hint: "It sings, and you echo its song. No fight, and it counts like a win. Get it wrong and it attacks.") { game.befriendMet() }
            BigButton(title: "Fight") { game.fightMet() }
            BigButton(title: "Sneak Away") { game.goBack() }
            BigButton(title: "Hear It Again", hint: "A rare monster's cry echoes.") { game.hearMet() }
        }
    }
}

struct MerchantView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "The Strange Merchant")
        Line()
        Purse()
        ForEach(game.deals, id: \.self) { d in
            BigButton(title: d.title, hint: d.pitch + " You can only take one.") { game.take(d) }
                .opacity(game.save.canTake(d) ? 1 : 0.5)
        }
        BackButton(title: "No Thanks") { game.goBack() }
    }
}

struct EchoView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: game.singer == .lock ? "The Lock's Song" : game.singer == .shrine ? "The Shrine's Song" : "Its Song")
        Line()
        if let song = game.song { Text("\(song.answered) of \(song.notes.count)").font(.title2) }
        ForEach(Element.allCases, id: \.self) { e in
            BigButton(title: e.rawValue.capitalized) { game.answer(e) }
        }
        BigButton(title: "Hear the Song Again", hint: "As often as you like. Your answer starts over.") { game.hearSong() }
        BackButton(title: "Leave") { if game.singer == .shrine { game.goToShrine() } else { game.goBack() } }
    }
}

struct BattleView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let b = game.battle {
            Heading(text: b.isBoss ? "Boss Fight" : "Battle")
            HealthBar(name: b.myMonster.name, hp: game.myHP, max: b.myMonster.maxHP)
            HealthBar(name: b.wildTitle, hp: game.wildHP, max: b.wildMonster.maxHP)
            Line()
            BigButton(title: "Strike", hint: "A normal attack.") { game.choose(.strike) }
            BigButton(title: "\(b.myMonster.element.powerMoveName), \(b.myEnergy) energy",
                      hint: "A strong attack. Uses 1 energy.") { game.choose(.power) }
            if let second = b.myMonster.second {
                BigButton(title: "\(second.powerMoveName), \(b.myEnergy) energy",
                          hint: "A strong attack learned from a parent. Uses 1 energy.") { game.choose(.second) }
            }
            if let special = b.myMonster.special {
                BigButton(title: "\(special.name), needs \(Special.energy) energy", hint: special.about) { game.choose(.special) }
            }
            BigButton(title: "Block", hint: "Stops most of the next hit, gives you 1 energy, and makes your next attack much stronger.") { game.choose(.block) }
            if game.save.potions > 0 {
                BigButton(title: "Potion, \(game.save.potions)", hint: "Gives back half of your health. Takes your turn.") { game.drinkPotion() }
            }
            ForEach(Loot.allCases.filter { $0.use == .battle && game.save.has($0) > 0 }, id: \.self) { l in
                BigButton(title: "\(l.name), \(game.save.has(l))", hint: l.about + " Doesn't take your turn.") { game.use(l) }
            }
            BigButton(title: "Auto Battle, \(game.auto ? "on" : "off")", hint: "Your monster picks its own moves until you turn this off.") { game.toggleAuto() }
            BigButton(title: "Status", hint: "Says how both monsters are doing.") { game.sayStatus() }
            BigButton(title: "Hear the Wild Cry Again", hint: "A rare monster's cry echoes.") { game.hearWild() }
            if !b.isBoss && b.trainer == nil && !b.hasGuessedRare {
                BigButton(title: "That's a Rare One!", hint: "If you're right, winning gets you its egg. If you're wrong, it attacks. You get one guess.") { game.callRare() }
            }
            BackButton(title: "Run Away") { game.goBack() }
        }
    }
}

struct HealthBar: View {
    let name: String
    let hp: Int
    let max: Int
    var body: some View {
        VStack(alignment: .leading) {
            Text("\(name): \(hp) of \(max)").font(.headline)
            ProgressView(value: Double(hp), total: Double(max))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(hp) of \(max) health")
    }
}

struct ResultView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: game.battle?.outcome == .won ? "You Won!" : "You Lost")
        Text(game.line).font(.title3).multilineTextAlignment(.center)
        BigButton(title: "Continue") { game.goBack() }
    }
}
