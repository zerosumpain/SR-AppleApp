import AVFoundation
import SwiftUI

/// The audio edition, read by this iPhone's own voice, a chapter at a time.
/// Stops when its screen is left: there are no lock screen controls to stop it
/// with.
@MainActor
final class ResearchReader: NSObject, ObservableObject, @preconcurrency AVSpeechSynthesizerDelegate {
    @Published private(set) var playing = false
    @Published private(set) var paused = false
    @Published private(set) var place = ResearchListen(count: 0)
    private var chapters: [ResearchContent.Chapter] = []
    private let synth = AVSpeechSynthesizer()
    /// The chapter being said: an earlier one finishing late is not ours.
    private var current: AVSpeechUtterance?
    /// The audio session is ours, and to be handed back.
    private var holding = false

    override init() {
        super.init()
        synth.delegate = self
    }

    func set(_ all: [ResearchContent.Chapter]) {
        guard all != chapters else { return }
        stop()
        chapters = all
        place = ResearchListen(count: all.count)
    }

    func play(_ chapter: Int? = nil) {
        if let chapter { place.go(to: chapter) }
        guard chapter != nil || !paused else {
            synth.continueSpeaking()
            paused = false
            playing = true
            return
        }
        say()
    }

    func pause() {
        guard playing else { return }
        synth.pauseSpeaking(at: .word)
        playing = false
        paused = true
    }

    func step(_ by: Int) {
        let was = playing
        place.go(to: place.index + by)
        quiet()
        if was { say() }
    }

    func stop() {
        quiet()
        guard holding else { return }
        holding = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func quiet() {
        current = nil
        playing = false
        paused = false
        synth.stopSpeaking(at: .immediate)
    }

    private func say() {
        guard chapters.indices.contains(place.index) else { return }
        quiet()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        holding = true
        let chapter = chapters[place.index]
        let line = AVSpeechUtterance(string: [chapter.title, chapter.text].filter { !$0.isEmpty }.joined(separator: ".\n"))
        line.voice = AVSpeechSynthesisVoice(language: "en-GB")
        line.rate = AVSpeechUtteranceDefaultSpeechRate
        current = line
        playing = true
        synth.speak(line)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard utterance === current else { return }
        if place.advance() {
            say()
        } else {
            stop()
        }
    }
}

struct ResearchListenCard: View {
    let chapters: [ResearchContent.Chapter]
    @StateObject private var reader = ResearchReader()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ResearchNote(text: reader.place.words)
            SRButton(title: reader.playing ? "Pause" : reader.paused ? "Carry on" : "Listen", filled: true) {
                if reader.playing { reader.pause() } else { reader.play() }
            }
            .accessibilityIdentifier("research-listen")
            if reader.place.hasPrevious { SRButton(title: "Previous chapter") { reader.step(-1) } }
            if reader.place.hasNext { SRButton(title: "Next chapter") { reader.step(1) } }
            ResearchNote(text: "Reading stops when you leave this screen.")
        }
        .researchCard()
        .onAppear { reader.set(chapters) }
        .onChange(of: chapters) { _, all in reader.set(all) }
        .onDisappear { reader.stop() }
        .onChange(of: phase) { _, now in
            if now == .background { reader.stop() }
        }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(chapters.enumerated()), id: \.offset) { at, chapter in
                Button {
                    SRHaptic.tap()
                    reader.play(at)
                } label: {
                    SRRow(title: chapter.title, icon: at == reader.place.index && (reader.playing || reader.paused) ? "speaker.wave.2.fill" : "play.circle")
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Read from this chapter")
            }
        }
        .researchCard()
        if chapters.indices.contains(reader.place.index) {
            Text(verbatim: chapters[reader.place.index].text)
                .font(SR.Text.body())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .researchCard()
        }
    }
}
