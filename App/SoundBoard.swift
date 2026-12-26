import AVFoundation
import MonsterCore

/// Sound effects (left, right or middle) and music.
@MainActor
final class SoundBoard {
    enum Track: String {
        case menu, explore, win, lose
        case arena = "arena-loop"
        case boss = "boss-loop"
        var loops: Bool { self != .win && self != .lose }
    }

    private struct Voice {
        let player = AVAudioPlayerNode()
        let speed = AVAudioUnitVarispeed()
    }

    private static let names = Species.allCases.map { "cry_\($0.rawValue)" } + Element.allCases.map { "attack_\($0.rawValue)" }
        + ["egg", "egg_hatch", "hit", "faint", "level_up", "crowd", "footsteps", "coins", "anvil", "potion", "evolve", "sparkle", "chest", "chest_open", "wind", "merchant", "giggle", "knock", "jar_close", "jar_break"]

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var voices: [Voice] = []
    private var next = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var music: AVAudioPlayer?
    private var track: Track?
    private var ambience: [String: AVAudioPlayer] = [:]
    /// Music steps back while someone is talking.
    var quietMusic = false { didSet { music?.setVolume(musicVolume, fadeDuration: 0.3) } }
    /// Even lower while a place's own sounds are playing.
    private var musicVolume: Float { (quietMusic ? 0.12 : 0.35) * (ambience.isEmpty ? 1 : 0.5) }

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        for _ in 0..<8 {
            let v = Voice()
            engine.attach(v.player)
            engine.attach(v.speed)
            engine.connect(v.player, to: v.speed, format: format)
            engine.connect(v.speed, to: engine.mainMixerNode, format: format)
            voices.append(v)
        }
        for name in Self.names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
                  let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else {
                assertionFailure("Missing sound: \(name)")
                continue
            }
            buffers[name] = buffer
        }
        try? engine.start()
        let center = NotificationCenter.default
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wake() }
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard kind == AVAudioSession.InterruptionType.ended.rawValue else { return }
            MainActor.assumeIsolated {
                self?.wake()
                self?.music?.play()
                self?.ambience.values.forEach { $0.play() }
            }
        }
    }

    private func wake() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    /// Plays a sound and says how many seconds it lasts. A rate above 1 is higher and faster: a young monster.
    @discardableResult
    func play(_ name: String, pan: Float = 0, rate: Float = 1, volume: Float = 1) -> Double {
        wake()
        guard engine.isRunning, let buffer = buffers[name] else { return 0 }
        let v = voices[next]
        next = (next + 1) % voices.count
        v.player.stop()
        v.player.pan = pan
        v.player.volume = volume
        v.speed.rate = rate
        v.player.scheduleBuffer(buffer)
        v.player.play()
        return Double(buffer.frameLength) / format.sampleRate / Double(rate)
    }

    func stopEffects() {
        pending.forEach { $0.cancel() }
        pending = []
        voices.forEach { $0.player.stop() }
    }

    func play(_ new: Track) {
        guard new != track || music?.isPlaying != true else { return }
        let ext = new == .arena || new == .boss ? "m4a" : "mp3"
        guard let url = Bundle.main.url(forResource: new.rawValue, withExtension: ext) else {
            assertionFailure("Missing music: \(new.rawValue)")
            return
        }
        track = new
        music?.stop()
        music = try? AVAudioPlayer(contentsOf: url)
        music?.numberOfLoops = new.loops ? -1 : 0
        music?.volume = musicVolume
        music?.play()
    }

    /// A monster's cry. A baby's other parent answers inside it, and a rare one's cry echoes. Says how long it lasts.
    @discardableResult
    func cry(_ m: Monster, pan: Float = 0, rate: Float, volume: Float = 1) -> Double {
        // Its echo was stolen. The silence is the point.
        if m.isSilent { return 1 }
        let length = play("cry_\(m.species.rawValue)", pan: pan, rate: rate, volume: volume)
        if let mix = m.cryMix { later(0.25) { $0.play("cry_\(mix.rawValue)", pan: pan, rate: rate * 1.1, volume: 0.55 * volume) } }
        if m.isRare {
            later(0.4) { $0.play("cry_\(m.species.rawValue)", pan: pan, rate: rate * 1.12, volume: 0.6 * volume) }
            later(0.8) { $0.play("cry_\(m.species.rawValue)", pan: pan, rate: rate * 1.25, volume: 0.35 * volume) }
        }
        return length + (m.isRare ? 0.8 : 0)
    }

    private var pending: [Task<Void, Never>] = []

    private func later(_ seconds: Double, _ action: @escaping @MainActor (SoundBoard) -> Void) {
        pending.removeAll { $0.isCancelled }
        pending.append(Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if let self, !Task.isCancelled { action(self) }
        })
        if pending.count > 12 { pending.removeFirst(pending.count - 12) }
    }

    /// Background loops, such as a place and rain. An empty list is silence.
    func ambience(_ names: [String]) {
        for (name, player) in ambience where !names.contains(name) {
            player.stop()
            ambience[name] = nil
        }
        for name in names where ambience[name] == nil {
            guard let url = Bundle.main.url(forResource: "place_\(name)", withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                assertionFailure("Missing background: \(name)")
                continue
            }
            player.numberOfLoops = -1
            player.volume = 0.7
            player.play()
            ambience[name] = player
        }
        music?.setVolume(musicVolume, fadeDuration: 0.5)
    }
}
