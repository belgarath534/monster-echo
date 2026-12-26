import Foundation

/// The strange merchant, when he stops smiling. He sold his echo, and now he takes other people's.
public enum QuietMan {
    /// Neighbors have to tell you this much before you know who he is.
    public static let secretsNeeded = 4
    /// Beat him this many times and he's gone. For now.
    public static let rounds = 3

    public static let hello = [
        "\"You came at night. Good. Sound carries at night.\" The jars on the shelf start to hum. \"Let's play for an echo.\"",
        "\"Again? You opened one of my jars. Do you know how long that one took me?\"",
        "\"This is everything I have left. If you win, I don't know what I am.\"",
    ]
    static let beaten = [
        "One of his jars cracks. A sound flies out, laughing, and it's gone through the window. For a second he looks happy for it.",
        "More jars break. Voices, bells, a dog, somebody's grandmother singing. He puts his hands over his ears. \"I forgot they were so loud.\"",
        "The last shelf falls. Every echo goes home at once. He opens his mouth, and very quietly, something comes back. \"...oh. That's what I sounded like.\" When you look up, the chair is empty. One jar is left on the floor, and something inside it is knocking.",
    ]
}

/// A named boss of the dungeon, one for every ten floors. After the last one they come back stronger.
struct Guardian {
    let name: String
    let species: Species
    let special: Special
    let line: String

    static let all = [
        Guardian(name: "Gatekeeper Grumm", species: .slagback, special: .thunderclap, line: "The stairs behind you close. Something made of rock stands up."),
        Guardian(name: "Mother Mire", species: .bogmaw, special: .drain, line: "The floor is wet. The floor is breathing."),
        Guardian(name: "The Choir", species: .mistwraith, special: .lullaby, line: "A hundred voices sing one note. They stop when they notice you."),
        Guardian(name: "Old Cinderjaw", species: .emberwyrm, special: .doubleEcho, line: "You hear a rattle. Then you hear it again, from the other side."),
        Guardian(name: "The Clockwork Stag", species: .rainstag, special: .thunderclap, line: "Tick. Tick. Tick. The ticking is footsteps."),
        Guardian(name: "Queen Crystalk", species: .crystalk, special: .doubleEcho, line: "Everything in here rings when you breathe."),
        Guardian(name: "The Drowned Bell", species: .shellback, special: .lullaby, line: "The Captain's bell. It was down here all along, and something is wearing it."),
        Guardian(name: "Furnace", species: .steamhorn, special: .drain, line: "It's so hot that the walls are humming."),
        Guardian(name: "The Root of It", species: .rootgolem, special: .drain, line: "You thought it was the wall."),
        Guardian(name: "Your Own Voice", species: .ashwing, special: .doubleEcho, line: "Behind the door, somebody says exactly what you were about to say."),
    ]

    static func at(floor: Int) -> Guardian { all[(floor / 10 - 1) % all.count] }
}

extension SaveGame {
    // MARK: The man with no echo

    /// How many secrets the neighbors have told you.
    public var secretsHeard: Int {
        Neighbor.allCases.reduce(0) { $0 + min(favors(for: $1), $1.secrets.count) }
    }

    public var knowsQuietMan: Bool { secretsHeard >= QuietMan.secretsNeeded }
    public var quietManIsGone: Bool { quietWins >= QuietMan.rounds }
    public var quietManLine: String { QuietMan.hello[min(quietWins, QuietMan.hello.count - 1)] }

    /// What he fights with: a thing made of stolen echoes, a little stronger than yours, with a new trick every round.
    public func hush<R: RandomNumberGenerator>(using rng: inout R) -> Monster {
        let hybrids = Species.allCases.filter(\.isHybrid)
        let level = max(5, (monster?.level ?? 1) + 1)
        var m = Monster(name: "The Hush", species: hybrids[quietWins % hybrids.count], level: level,
                        cryMix: Species.allCases.randomElement(using: &rng)!).trained((level - 1) / 2)
        m.special = [.lullaby, .drain, .doubleEcho][min(quietWins, 2)]
        return m
    }

    /// Any of your monsters without an echo.
    public var silentMonsters: [Int] { monsters.indices.filter { monsters[$0].isSilent } }

    // MARK: The shrine

    public static let blessedFights = 5

    /// One blessing a day.
    public var canBeBlessed: Bool { blessedDay != questDay }

    /// Longer than any lock's song: this one really matters.
    public func shrineSong<R: RandomNumberGenerator>(using rng: inout R) -> EchoSong {
        EchoSong(length: silentMonsters.isEmpty ? 4 : 6, using: &rng)
    }

    /// You sang the shrine's song. Lost echoes come home first. Otherwise it's a blessing.
    public mutating func finishShrineSong() -> String {
        let silent = silentMonsters
        if let first = silent.first {
            giveBackEcho(first)
            return "Far away, a jar breaks. \(monsters[first].name)'s echo comes home!"
        }
        guard canBeBlessed else { return "The shrine sings with you. It already blessed you today." }
        bless()
        return "The shrine blesses you. Your monsters hit harder in the next \(Self.blessedFights) fights."
    }
}
