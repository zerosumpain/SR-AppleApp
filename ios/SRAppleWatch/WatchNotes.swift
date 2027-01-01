import AVFoundation
import SwiftUI
import WatchConnectivity
import WatchKit

/// A spoken note, recorded here and handed to the iPhone, which puts it in the
/// notebook on the site. The Watch has no credential, so it can't send it itself.
///
/// The recording is a file from the first second, and stays here until the
/// iPhone has it. Out of reach, watchOS holds the handover and does it when the
/// two next meet, with this app open or not.
@MainActor
final class WatchNotes: NSObject, ObservableObject {
    static let shared = WatchNotes()

    enum Stage: Equatable {
        case idle
        case recording
        /// Kept, and how long it was.
        case kept(Double)
        case failed(String)
    }

    /// Ten minutes. The site's transcriber writes about that much speech down in
    /// one go, and the end of a longer note would have no words.
    static let longest: Double = 600

    @Published private(set) var stage: Stage = .idle
    @Published private(set) var seconds: Double = 0
    /// How loud it has been, a tenth of a second each, the last of them only. One
    /// above the line and the next below, so loud is tall and quiet is flat.
    @Published private(set) var levels: [Double] = []
    /// Still on this Watch.
    @Published private(set) var waiting = 0

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var interrupted: NSObjectProtocol?

    var isOn: Bool { stage != .idle }

    // MARK: - Recording

    func start() async {
        guard stage == .idle else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            stage = .failed("The microphone is off for SR. Turn it on in Settings, Privacy, Microphone.")
            return
        }
        // Asked twice, by two taps.
        guard stage == .idle else { return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .default)
            try audio.setActive(true)
            try FileManager.default.createDirectory(at: WristNote.folder, withIntermediateDirectories: true)
            // Speech, and small: a minute is a quarter of a megabyte.
            let recorder = try AVAudioRecorder(url: WristNote.recording, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000,
            ])
            recorder.delegate = self
            recorder.isMeteringEnabled = true
            guard recorder.record(forDuration: Self.longest) else { throw CocoaError(.fileWriteUnknown) }
            self.recorder = recorder
            (seconds, levels) = (0, [])
            stage = .recording
            WKInterfaceDevice.current().play(.start)
            let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in Task { @MainActor in self?.listen() } }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            // A call, or Siri: what was said up to then is kept.
            interrupted = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.save() }
            }
        } catch {
            stage = .failed("It couldn’t start recording. Something else may be using the microphone.")
        }
    }

    private func listen() {
        guard stage == .recording, let recorder else { return }
        recorder.updateMeters()
        seconds = max(seconds, recorder.currentTime)
        // Silence is about −45 dB here and a voice at the wrist −15.
        let loud = Double(recorder.averagePower(forChannel: 0) + 45) / 30
        levels.append(max(0.03, min(1, loud)) * ((levels.last ?? -1) < 0 ? 1 : -1))
        if levels.count > WristNote.trace { levels.removeFirst(levels.count - WristNote.trace) }
    }

    func save() {
        guard stage == .recording else { return }
        // `audioRecorderDidFinishRecording` does the rest. It comes by itself at
        // the limit.
        recorder?.stop()
    }

    func discard() {
        guard stage == .recording else { return }
        // No longer recording, so the finish that follows keeps nothing.
        stage = .idle
        recorder?.stop()
        letGo()
        try? FileManager.default.removeItem(at: WristNote.recording)
    }

    func close() { stage = .idle }

    private func finished(_ whole: Bool) {
        guard stage == .recording else { return }
        let length = seconds
        letGo()
        guard whole, length >= 1 else {
            try? FileManager.default.removeItem(at: WristNote.recording)
            stage = .failed(whole ? "That was too short to keep." : "The recording was cut off and couldn’t be kept.")
            return
        }
        let note = WristNote(id: UUID().uuidString.lowercased(), seconds: length)
        do {
            try FileManager.default.moveItem(at: WristNote.recording, to: note.file)
        } catch {
            stage = .failed("It couldn’t be saved on your Watch.")
            return
        }
        stage = .kept(length)
        WKInterfaceDevice.current().play(.success)
        handOver()
    }

    private func letGo() {
        timer?.invalidate()
        interrupted.map(NotificationCenter.default.removeObserver)
        (timer, recorder, interrupted) = (nil, nil, nil)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - To the iPhone

    /// Everything still here that isn't already on its way.
    func handOver() {
        let here = WristNote.all()
        waiting = here.count
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else { return }
        let going = Set(session.outstandingFileTransfers.compactMap { WristNote(metadata: $0.file.metadata)?.id })
        for note in here where !going.contains(note.id) { session.transferFile(note.file, metadata: note.metadata) }
    }

    /// The iPhone has it, or it has to be tried again the next time they talk.
    func handedOver(_ note: WristNote, failed: Bool) {
        if !failed { try? FileManager.default.removeItem(at: note.file) }
        waiting = WristNote.all().count
    }

    #if DEBUG
    /// For `WorkoutDemo`.
    func pretend(_ stage: Stage, seconds: Double, levels: [Double]) {
        (self.stage, self.seconds, self.levels) = (stage, seconds, levels)
    }
    #endif
}

extension WatchNotes: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let which = ObjectIdentifier(recorder)
        Task { @MainActor in
            // Not one thrown away a moment before this one began.
            if let now = self.recorder, ObjectIdentifier(now) == which { self.finished(flag) }
        }
    }
}

// MARK: - Its page

/// One thing to press, and nothing to read first.
struct WatchNotePage: View {
    @EnvironmentObject private var model: WatchModel
    @EnvironmentObject private var notes: WatchNotes

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width * 0.56, geo.size.height * 0.68)
            VStack(spacing: 8) {
                Button { Task { await notes.start() } } label: {
                    Image(systemName: "mic.fill")
                        .font(.system(size: side * 0.42, weight: .bold))
                        .foregroundStyle(WatchPoster.orange.words)
                        .frame(width: side, height: side)
                        .background(Circle().fill(WatchPoster.orange.ground))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Record a note")
                Text(line)
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .foregroundStyle(held ? WatchInk.warn : WatchInk.creamSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(.horizontal, 6)
        // It has nothing to scroll clear of the line.
        .padding(.bottom, WatchAreas.tall)
    }

    private var onPhone: Int { model.snapshot.notesWaiting ?? 0 }
    private var held: Bool { notes.waiting + onPhone > 0 }

    /// Where the ones not yet on the site are.
    private var line: String {
        if notes.waiting > 0 { return notes.waiting == 1 ? "1 waiting for your iPhone" : "\(notes.waiting) waiting for your iPhone" }
        if onPhone > 0 { return "\(onPhone) still to send from your iPhone" }
        return "Tap and talk"
    }
}

/// While it listens, and what became of it. It has the screen to itself, so a
/// sleeve across the glass doesn't lose it.
struct WatchNoteScreen: View {
    @EnvironmentObject private var notes: WatchNotes

    var body: some View {
        switch notes.stage {
        case .idle: EmptyView()
        case .recording: listening
        case .kept(let seconds):
            said("Saved", "\(WorkoutWords.clock(seconds)). Your iPhone puts it in your notes.", poster: .olive)
                .task {
                    try? await Task.sleep(for: .seconds(WorkoutDemo.name == nil ? 4 : 600))
                    if case .kept = notes.stage { notes.close() }
                }
        case .failed(let why): said("Not saved", why, poster: .ink)
        }
    }

    private var listening: some View {
        let poster = WatchPoster.orange
        return VStack(alignment: .leading, spacing: 6) {
            Text(WorkoutWords.clock(notes.seconds))
                .font(.system(size: 62, weight: .black, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(height: 54)
            VoiceLine(levels: notes.levels, ink: poster.words).frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 6) {
                Button { notes.discard() } label: { Image(systemName: "trash.fill") }
                    .buttonStyle(WatchBlock(ink: poster.words, ground: poster.ground, filled: false, tall: 46))
                    .frame(width: 52)
                    .accessibilityLabel("Throw it away")
                Button("Save") { notes.save() }
                    .buttonStyle(WatchBlock(ink: poster.words, ground: poster.ground, tall: 46, size: 20))
            }
        }
        .foregroundStyle(poster.words)
        .padding(.horizontal, 8)
        .background(poster.ground.ignoresSafeArea())
    }

    private func said(_ word: String, _ line: String, poster: WatchPoster) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            WatchWord(text: word, size: 72)
            Text(line).font(.system(.footnote, design: .rounded, weight: .bold)).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .foregroundStyle(poster.words)
        .background(poster.ground.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { notes.close() }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Closes this")
    }
}

/// The line again, lying down: where a voice has been, and the dot where it is.
private struct VoiceLine: View {
    let levels: [Double]
    let ink: Color

    var body: some View {
        Canvas { context, size in
            let middle = size.height / 2, room = size.width - 10
            let step = room / CGFloat(WristNote.trace - 1)
            // What's still to be said, if he goes on.
            let end = CGFloat(max(0, levels.count - 1)) * step
            var ahead = Path()
            ahead.move(to: CGPoint(x: min(room, end + 14), y: middle))
            ahead.addLine(to: CGPoint(x: size.width - 3, y: middle))
            if end + 14 < room { context.stroke(ahead, with: .color(ink.opacity(0.5)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 8])) }
            guard levels.count > 1 else { return }
            let points = levels.enumerated().map { i, level in
                CGPoint(x: CGFloat(i) * step + 2, y: middle - CGFloat(level) * middle * 0.86)
            }
            var path = Path()
            path.move(to: points[0])
            for (a, b) in zip(points.dropFirst(), points.dropFirst(2)) {
                path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
            }
            context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: end - 5, y: middle - 7, width: 14, height: 14)), with: .color(ink))
        }
        .accessibilityHidden(true)
    }
}
