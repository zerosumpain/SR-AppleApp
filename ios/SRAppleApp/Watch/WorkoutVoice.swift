import AVFoundation
import UIKit

/// The coach's voice during a workout on the Watch, over whatever is playing on
/// this iPhone.
///
/// Only the iPhone can turn its own music down, so the Watch sends the words here
/// and this says them into the same headphones. A song dips under it; a podcast
/// or a book is paused and picked up again, because two voices at once is
/// neither. A message from the Watch wakes the app to do it, phone locked and in
/// a pocket, which is what the `audio` background mode allows.
///
/// It says no when it can't, or shouldn't, and the Watch speaks instead.
@MainActor
final class WorkoutVoice: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = WorkoutVoice()

    private let synth = AVSpeechSynthesizer()
    private var hold: UIBackgroundTaskIdentifier = .invalid

    override init() {
        super.init()
        synth.delegate = self
    }

    /// True once it is being said. `anyway` is when this iPhone was chosen for it:
    /// otherwise it speaks only into something already being listened to, rather
    /// than out loud from a pocket.
    func say(_ text: String, anyway: Bool) -> Bool {
        // A capture is recording the room, and a message being read aloud has the floor.
        guard !CaptureRecorder.shared.recording, SpeechOut.shared.speakingId == nil else { return false }
        let session = AVAudioSession.sharedInstance()
        guard anyway || synth.isSpeaking || session.isOtherAudioPlaying || Self.hasHeadphones(session) else { return false }
        if !synth.isSpeaking {
            guard start(session) else { return false }
        }
        if hold == .invalid {
            hold = UIApplication.shared.beginBackgroundTask(withName: "workout-voice") { [weak self] in
                Task { @MainActor in self?.letGo() }
            }
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-GB")
        // Queued behind one still being said, never over it.
        synth.speak(utterance)
        return true
    }

    private func start(_ session: AVAudioSession) -> Bool {
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try session.setActive(true)
            return true
        } catch {
            // Pausing a podcast can be refused from the background. Talking over it is still allowed.
            guard (try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])) != nil else { return false }
            return (try? session.setActive(true)) != nil
        }
    }

    private static func hasHeadphones(_ session: AVAudioSession) -> Bool {
        session.currentRoute.outputs.contains {
            [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP].contains($0.portType)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in await self.settle() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in await self.settle() }
    }

    /// Give the audio back, so the music comes up again. The synthesiser holds on
    /// for a moment after its last word, and refuses until it lets go.
    private func settle() async {
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(250))
            guard !synth.isSpeaking else { return }
            if (try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])) != nil { break }
        }
        letGo()
    }

    private func letGo() {
        guard hold != .invalid else { return }
        UIApplication.shared.endBackgroundTask(hold)
        hold = .invalid
    }
}
