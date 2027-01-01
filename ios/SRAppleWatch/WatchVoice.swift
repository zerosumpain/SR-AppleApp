import AVFoundation

/// Where the settings of a workout are kept.
enum WorkoutSetting {
    static let voice = "workout.voice"
    static let splits = "workout.splits"
    static let corrections = "workout.corrections"
}

/// Says a thing during a workout: through the iPhone when that is where the
/// music is, and from the Watch when it isn't, or the iPhone is at home.
@MainActor
final class WatchVoice: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = WatchVoice()

    private let synth = AVSpeechSynthesizer()
    /// One at a time and in order: the answer from the iPhone takes a moment.
    private var last: Task<Void, Never>?

    override init() {
        super.init()
        synth.delegate = self
    }

    static var from: VoiceFrom {
        VoiceFrom(rawValue: UserDefaults.standard.string(forKey: WorkoutSetting.voice) ?? "") ?? .auto
    }

    func say(_ text: String) {
        let from = Self.from
        guard from != .off else { return }
        let before = last
        last = Task {
            await before?.value
            if from.asksPhone(reachable: WatchModel.shared.inReach, watchHasHeadphones: Self.hasHeadphones) {
                // The iPhone drops one it gets late, and only then does the Watch
                // take over, so it is never said twice.
                let reply = await WatchModel.shared.tell(.say(text: text, by: Date().addingTimeInterval(4), anyway: from == .iphone), within: 6)
                if reply?.ok == true { return }
            }
            speak(text)
        }
    }

    private static var hasHeadphones: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains {
            [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP].contains($0.portType)
        }
    }

    private func speak(_ text: String) {
        if !synth.isSpeaking {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try? session.setActive(true)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-GB")
        synth.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in await self.settle() }
    }

    /// The audio is given back after each one, and not only so the music comes up:
    /// with it held, taps on the wrist can go missing.
    private func settle() async {
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(250))
            guard !synth.isSpeaking else { return }
            if (try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])) != nil { return }
        }
    }
}
