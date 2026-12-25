import Foundation
import MonsterCore

let seed = CommandLine.arguments.dropFirst().first.flatMap { UInt64($0) } ?? 1
var battle = Battle(mine: Monster(name: "Blaze", element: .fire), wild: Monster(element: .plant), rng: SeededRandom(seed))
var beats = battle.opening()
while battle.outcome == nil { beats += battle.take(Robot.move(in: battle)) }

func name(_ s: Sound?) -> String {
    switch s {
    case .cry(let e): return "cry_\(e.rawValue)"
    case .attack(let e): return "attack_\(e.rawValue)"
    case .hit: return "hit"
    case .faint: return "faint"
    case .crowd: return "crowd"
    case nil: return ""
    }
}
let rows = beats.map { ["sound": name($0.sound), "side": $0.side?.rawValue ?? "", "text": $0.text] }
let out: [String: Any] = ["outcome": battle.outcome!.rawValue, "beats": rows]
print(String(data: try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys]), encoding: .utf8)!)
