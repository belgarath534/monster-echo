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
        let kind = game.save.monsters.last?.element.speciesName ?? "monster"
        Heading(text: "Name Your \(kind)")
        TextField("Name", text: $name)
            .font(.title2)
            .textFieldStyle(.roundedBorder)
            .submitLabel(.done)
            .onSubmit { game.name(name) }
        BigButton(title: "Done", hint: "Leave the name empty to call it \(kind).") { game.name(name) }
    }
}

struct HomeView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let m = game.save.monster {
            Heading(text: m.name)
            Text("Level \(m.level) \(m.element.rawValue) monster. \(m.maxHP) health.").font(.title3)
            Text("Battles won: \(game.save.wins). Lost: \(game.save.losses).")
            ForEach(Place.allCases, id: \.self) { place in
                if game.save.isOpen(place) {
                    BigButton(title: "Go to \(place.name)") { game.go(to: place) }
                } else if let before = place.previous {
                    Text("\(place.name) is locked. Beat the boss of \(before.name) to open it.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            BigButton(title: "Upgrade Skills, \(m.skillPoints) \(m.skillPoints == 1 ? "point" : "points")",
                      hint: "Make \(m.name) stronger.") { game.showSkills() }
            BigButton(title: "Your Monsters, \(game.save.monsters.count)", hint: "Pick who fights.") { game.showMonsters() }
            BigButton(title: "Hear \(m.name)") { game.hearCry() }
        }
    }
}

struct MonstersView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Your Monsters")
        ForEach(Array(game.save.monsters.enumerated()), id: \.offset) { i, m in
            let fighting = i == game.save.active
            BigButton(title: "\(m.name), level \(m.level) \(m.element.rawValue)\(fighting ? " ✓" : "")",
                      hint: fighting ? "" : "Makes \(m.name) your fighter.") { game.pick(i) }
                .accessibilityLabel("\(m.name), level \(m.level) \(m.element.rawValue) monster, \(m.maxHP) health")
                .accessibilityAddTraits(fighting ? .isSelected : [])
        }
        Button("Home") { game.goHome() }.font(.title3).padding()
    }
}

struct SkillsView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let m = game.save.monster {
            Heading(text: "\(m.name)'s Skills")
            Text("\(m.skillPoints) skill \(m.skillPoints == 1 ? "point" : "points"). You get one every level.").font(.title3)
            BigButton(title: "Attack, upgraded \(m.attackUps) \(m.attackUps == 1 ? "time" : "times")",
                      hint: "Uses 1 point. Every attack does \(Monster.attackPercentPerUp) percent more damage.") { game.upgrade(.attack) }
                .disabled(m.skillPoints == 0)
            BigButton(title: "Health, \(m.maxHP)",
                      hint: "Uses 1 point. \(Monster.healthPerUp) more health.") { game.upgrade(.health) }
                .disabled(m.skillPoints == 0)
            Button("Home") { game.goHome() }.font(.title3).padding()
        }
    }
}

struct PlaceView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let place = game.place {
            let left = Place.winsForBoss - game.save.wins(in: place)
            Heading(text: place.name)
            Text(game.line).font(.title3).multilineTextAlignment(.center).frame(minHeight: 70)
            BigButton(title: "Explore") { game.explore() }
            if game.save.bossIsReady(in: place) {
                BigButton(title: "Fight \(place.boss.name)",
                          hint: "The boss. Level \(place.boss.level)\(game.save.hasBeatenBoss(place) ? ", already beaten." : ".")") { game.challengeBoss() }
            } else {
                Text("Win \(left) more \(left == 1 ? "fight" : "fights") here to meet the boss.")
            }
            Button("Home") { game.goHome() }.font(.title3).padding()
        }
    }
}

struct BattleView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let b = game.battle {
            Heading(text: b.isBoss ? "Boss Fight" : "Battle")
            HealthBar(name: b.myMonster.name, hp: game.myHP, max: b.myMonster.maxHP)
            HealthBar(name: b.wildTitle, hp: game.wildHP, max: b.wildMonster.maxHP)
            Text(game.line).font(.title3).multilineTextAlignment(.center).frame(minHeight: 70)
            BigButton(title: "Strike", hint: "A normal attack.") { game.choose(.strike) }
            BigButton(title: "\(b.myMonster.element.powerMoveName), \(b.myEnergy) energy",
                      hint: "A strong attack. Uses 1 energy.") { game.choose(.power) }
            BigButton(title: "Block", hint: "Stops most of the next hit, gives you 1 energy, and makes your next attack much stronger.") { game.choose(.block) }
            BigButton(title: "Status", hint: "Says how both monsters are doing.") { game.sayStatus() }
            Button("Run Away") { game.goBack() }.font(.title3).padding()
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
