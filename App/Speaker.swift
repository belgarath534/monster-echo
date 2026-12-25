import AVFoundation
import UIKit

/// Says things out loud and waits until they've been said: through VoiceOver when it's on, otherwise the iPhone voice.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var waiting: CheckedContinuation<Void, Never>?
    private var current = ""
    private var ticket = 0

    override init() {
        super.init()
        synth.delegate = self
        NotificationCenter.default.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main
        ) { [weak self] note in
            let said = note.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
            MainActor.assumeIsolated {
                guard let self, said == nil || said == self.current else { return }
                self.finish()
            }
        }
    }

    func say(_ text: String) async {
        stop()
        ticket += 1
        let mine = ticket
        current = text
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            waiting = done
            if UIAccessibility.isVoiceOverRunning {
                let words = NSAttributedString(string: text, attributes: [
                    .accessibilitySpeechAnnouncementPriority: UIAccessibilityPriority.high
                ])
                UIAccessibility.post(notification: .announcement, argument: words)
            } else {
                synth.speak(AVSpeechUtterance(string: text))
            }
            // VoiceOver doesn't always tell us it finished, so never wait forever.
            let limit = 2 + Double(text.count) * 0.1
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(limit))
                if let self, self.ticket == mine { self.finish() }
            }
        }
    }

    func stop() {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        finish()
    }

    private func finish() {
        waiting?.resume()
        waiting = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let said = utterance.speechString
        Task { @MainActor in
            if said == self.current { self.finish() }
        }
    }
}
