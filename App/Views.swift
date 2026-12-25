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
        Heading(text: "Your First Egg")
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
        let kind = game.save.monster?.element.speciesName ?? "monster"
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
            BigButton(title: "Battle a Wild Monster") { game.fight() }
            BigButton(title: "Hear \(m.name)") { game.hearCry() }
        }
    }
}

struct BattleView: View {
    @EnvironmentObject var game: GameModel
    var body: some View {
        if let b = game.battle {
            Heading(text: "Arena")
            HealthBar(name: b.myMonster.name, hp: game.myHP, max: b.myMonster.maxHP)
            HealthBar(name: "Wild \(b.wildMonster.name)", hp: game.wildHP, max: b.wildMonster.maxHP)
            Text(game.line).font(.title3).multilineTextAlignment(.center).frame(minHeight: 70)
            BigButton(title: "Strike", hint: "A normal attack.") { game.choose(.strike) }
            BigButton(title: "\(b.myMonster.element.powerMoveName), \(b.myEnergy) energy",
                      hint: "A strong attack. Uses 1 energy.") { game.choose(.power) }
            BigButton(title: "Block", hint: "Halves the next hit and gives you 1 energy.") { game.choose(.block) }
            BigButton(title: "Status", hint: "Says how both monsters are doing.") { game.sayStatus() }
            Button("Run Away") { game.goHome() }.font(.title3).padding()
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
        BigButton(title: "Continue") { game.goHome() }
    }
}
