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
            HStack(spacing: 10) {
                Button { SRHaptic.tap(); if reader.playing { reader.pause() } else { reader.play() } } label: {
                    SRAnswer(title: reader.playing ? "Pause" : reader.paused ? "Carry on" : "Listen", icon: reader.playing ? "pause.fill" : "play.fill",
                             ink: SR.paper, fill: SR.accentDeep)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("research-listen")
                step(-1, "backward.fill", "Previous chapter", on: reader.place.hasPrevious)
                step(1, "forward.fill", "Next chapter", on: reader.place.hasNext)
            }
            ResearchNote(text: "\(reader.place.words). Reading stops when you leave this screen.")
        }
        .padding(.horizontal, SRLine.trailing)
        .padding(.bottom, 8)
        .onAppear { reader.set(chapters) }
        .onChange(of: chapters) { _, all in reader.set(all) }
        .onDisappear { reader.stop() }
        .onChange(of: phase) { _, now in
            if now == .background { reader.stop() }
        }
        ForEach(Array(chapters.enumerated()), id: \.offset) { at, chapter in
            let here = at == reader.place.index
            Button {
                SRHaptic.tap()
                reader.play(at)
            } label: {
                SRStopRow(stop: SRStop(mark: here && (reader.playing || reader.paused) ? .symbol("speaker.wave.2.fill", ResearchInk.hue) : .number(at + 1, ResearchInk.hue),
                                       title: chapter.title, titleLines: 3))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Read from this chapter")
            // The words of the chapter it is at, to read along with.
            if here {
                ResearchBeside {
                    Text(verbatim: chapter.text)
                        .font(SR.Text.body())
                        .foregroundStyle(SR.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func step(_ by: Int, _ symbol: String, _ name: String, on: Bool) -> some View {
        Button { SRHaptic.tap(); reader.step(by) } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(SR.ink)
                .frame(width: 48, height: 48)
                .srGlass(.paper, in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!on)
        .opacity(on ? 1 : 0.4)
        .accessibilityLabel(name)
    }
}
