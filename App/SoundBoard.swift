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

    private static let names = Element.allCases.flatMap { ["cry_\($0.rawValue)", "attack_\($0.rawValue)"] }
        + ["egg", "egg_hatch", "hit", "faint", "level_up", "crowd", "footsteps"]

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var voices: [Voice] = []
    private var next = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var music: AVAudioPlayer?
    private var track: Track?
    private var ambience: AVAudioPlayer?
    private var place: Place?
    /// Music steps back while someone is talking.
    var quietMusic = false { didSet { music?.setVolume(musicVolume, fadeDuration: 0.3) } }
    /// Even lower while a place's own sounds are playing.
    private var musicVolume: Float { (quietMusic ? 0.12 : 0.35) * (place == nil ? 1 : 0.5) }

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        for _ in 0..<6 {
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
                self?.ambience?.play()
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
    func play(_ name: String, pan: Float = 0, rate: Float = 1) -> Double {
        wake()
        guard engine.isRunning, let buffer = buffers[name] else { return 0 }
        let v = voices[next]
        next = (next + 1) % voices.count
        v.player.stop()
        v.player.pan = pan
        v.speed.rate = rate
        v.player.scheduleBuffer(buffer)
        v.player.play()
        return Double(buffer.frameLength) / format.sampleRate / Double(rate)
    }

    func stopEffects() { voices.forEach { $0.player.stop() } }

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

    /// The background of a place, or nil for none.
    func ambience(_ new: Place?) {
        guard new != place else { return }
        place = new
        ambience?.stop()
        ambience = nil
        music?.setVolume(musicVolume, fadeDuration: 0.5)
        guard let new else { return }
        guard let url = Bundle.main.url(forResource: "place_\(new.rawValue)", withExtension: "wav") else {
            assertionFailure("Missing place: \(new.rawValue)")
            return
        }
        ambience = try? AVAudioPlayer(contentsOf: url)
        ambience?.numberOfLoops = -1
        ambience?.volume = 0.7
        ambience?.play()
    }
}
