import SwiftUI
import UIKit

/// One tick a frame while a climb is on, for the sky alone. The screen and
/// its cards never watch it.
@MainActor
final class SkyHopClock: ObservableObject {
    @Published private(set) var frame = 0

    func tick() { frame &+= 1 }
}

/// What the strip along the top says.
struct SkyHopHUD: Equatable {
    var metres = 0
    var stars = 0
    var boots = 0
    var balloon = false
    var shield = false
}

/// The strip's own object: it changes when a figure does, not every frame.
@MainActor
final class SkyHopBoard: ObservableObject {
    @Published private(set) var hud = SkyHopHUD()

    func show(_ next: SkyHopHUD) {
        if next != hud { hud = next }
    }
}

/// A flourish in the sky, kept as where and when it began.
struct SkyHopBurst: Equatable {
    enum Kind: Equatable { case star, gift, puff, zap }

    let kind: Kind
    let x: Double
    let y: Double
    /// Run seconds when it began.
    let born: Double

    static let lifetime = 0.6
}

/// Sky Hop on this phone: which climb is on and where in it we are, the frame
/// loop, the steering, and the records.
///
/// The loop runs only in `playing`. It is not running behind the first card,
/// on pause, once a climb is over, in the background or after the screen has
/// gone; those all show a still picture.
@MainActor
final class SkyHopGame: ObservableObject {
    enum Stage: Equatable {
        case intro, playing, paused, over
    }

    @Published private(set) var stage: Stage = .intro
    @Published private(set) var records: SkyHopRecords
    @Published private(set) var result: SkyHopResult? = nil

    let clock = SkyHopClock()
    let board = SkyHopBoard()
    /// Demo mode climbs by itself.
    let scripted = SRDemo.isOn

    private(set) var run: SkyHopRun
    /// Your best height in this mode as the climb began, for the line.
    private(set) var marker: Int?
    private(set) var bursts: [SkyHopBurst] = []
    /// Seconds left standing still after a pause, to find your grip.
    private(set) var standing = 0.0

    private let store = SkyHopRecordStore()
    private let motion = TiltMazeMotion()
    private let thud = UIImpactFeedbackGenerator(style: .light)
    private var ticker: FrameTicker?
    private var lastFrame: Double?
    private var lean = 0.0
    /// The button held: −1, 0 or 1.
    private var press = 0.0
    /// The London day this climb began on, which is the day it counts for.
    private var day: String
    /// A climb has begun and is not in the records yet.
    private var unfiled = false

    /// This much tilt, in g, is full speed.
    private static let fullTilt = 0.3
    private static let resumeWait = 0.9

    init() {
        let records = SkyHopRecordStore().load()
        let day = SkyHopDaily.key(for: Date())
        self.records = records
        self.day = day
        run = SkyHopRun(seed: SkyHopDaily.seed(for: day))
        marker = records.marker(records.mode, day: day)
        bursts.reserveCapacity(8)
    }

    var tiltAvailable: Bool { motion.available }
    var steersByTilt: Bool { motion.available && !scripted && records.steering == .tilt }
    var showsButtons: Bool { !scripted && !steersByTilt }
    var mode: SkyHopMode { records.mode }
    /// The best in the mode chosen: today's own, for today's climb.
    var best: SkyHopBest { records.best(records.mode, day: day) }

    // MARK: - Choosing

    func choose(_ mode: SkyHopMode) {
        guard records.mode != mode else { return }
        records.mode = mode
        store.save(records)
    }

    func choose(_ steering: SkyHopSteering) {
        guard records.steering != steering else { return }
        records.steering = steering
        press = 0
        store.save(records)
    }

    // MARK: - Playing

    /// A new climb, from the first card, the last one's or a pause.
    func play() {
        halt()
        fileIfUnfiled()
        day = SkyHopDaily.key(for: Date())
        run = SkyHopRun(seed: nextSeed())
        marker = records.marker(records.mode, day: day)
        bursts.removeAll(keepingCapacity: true)
        result = nil
        unfiled = true
        showHUD()
        clock.tick()
        begin(after: 0)
    }

    private func nextSeed() -> UInt64 {
        if scripted { return 7 }
        switch records.mode {
        case .today: return SkyHopDaily.seed(for: day)
        case .endless: return UInt64.random(in: 1...UInt64(UInt32.max))
        }
    }

    func pause() {
        guard stage == .playing else { return }
        halt()
        stage = .paused
    }

    func resume() {
        guard stage == .paused else { return }
        begin(after: Self.resumeWait)
    }

    /// Back to the first card. A climb left part way still counts.
    func menu() {
        halt()
        fileIfUnfiled()
        day = SkyHopDaily.key(for: Date())
        stage = .intro
    }

    /// The screen has gone.
    func leave() { menu() }

    /// A finger on, or off, the left or right of the screen.
    func hold(_ side: Double) { press = side }

    private func begin(after seconds: Double) {
        standing = seconds
        lean = 0
        press = 0
        lastFrame = nil
        stage = .playing
        if steersByTilt {
            // However the phone is held now is straight up.
            motion.recentre()
            motion.start()
        }
        thud.prepare()
        guard ticker == nil else { return }
        let ticker = FrameTicker { [weak self] time in
            guard let self else { return false }
            return self.step(time)
        }
        self.ticker = ticker
        ticker.start()
    }

    private func halt() {
        ticker?.stop()
        settle()
    }

    /// Everything but the display link itself. A frame that wants no more
    /// calls this and returns false; the ticker then stops its own link, as
    /// it can't be let go of from inside its own callback.
    private func settle() {
        ticker = nil
        lastFrame = nil
        press = 0
        motion.stop()
    }

    /// One display frame. False stops the loop.
    private func step(_ time: Double) -> Bool {
        guard stage == .playing else {
            settle()
            return false
        }
        let dt = lastFrame.map { min(max(0, time - $0), SkyHopRules.longestFrame) } ?? 0
        lastFrame = time
        if standing > 0 {
            standing = max(0, standing - dt)
            clock.tick()
            return true
        }
        let events = run.advance(steer: steer(dt), dt: dt)
        react(events)
        showHUD()
        clock.tick()
        guard !run.isOver else {
            settle()
            fileIfUnfiled()
            stage = .over
            return false
        }
        return true
    }

    private func steer(_ dt: Double) -> Double {
        if scripted { return SkyHopPilot.steer(for: run) }
        guard steersByTilt else { return press }
        let wanted = min(1, max(-1, (motion.lean()?.x ?? 0) / Self.fullTilt))
        // Eased over a few hundredths, so a shaky hand is not a shaky hopper.
        lean += (wanted - lean) * (1 - exp(-dt * 18))
        return lean
    }

    // MARK: - What happened

    private func react(_ events: SkyHopEvents) {
        guard !events.isEmpty else { return }
        let hopper = run.hopper
        if events.contains(.bounced) {
            thud.impactOccurred(intensity: events.contains(.sprang) ? 1 : 0.5)
            thud.prepare()
        }
        if events.contains(.crumbled) { burst(.puff, hopper) }
        if events.contains(.star) {
            SRHaptic.select()
            burst(.star, hopper)
        }
        if events.contains(.gift) || events.contains(.saved) {
            SRHaptic.ok()
            burst(.gift, hopper)
        }
        if events.contains(.zapped) {
            SRHaptic.bad()
            burst(.zap, hopper)
        }
    }

    private func burst(_ kind: SkyHopBurst.Kind, _ hopper: SkyHopper) {
        let now = run.time
        bursts.removeAll { now - $0.born > SkyHopBurst.lifetime }
        if bursts.count >= 8 { bursts.removeFirst() }
        bursts.append(SkyHopBurst(kind: kind, x: hopper.x, y: hopper.middle, born: now))
    }

    private func showHUD() {
        let hopper = run.hopper
        board.show(SkyHopHUD(metres: run.metres, stars: run.starsTaken, boots: hopper.boots,
                             balloon: hopper.balloon > 0, shield: hopper.shield))
    }

    // MARK: - The end of a climb

    /// Files a climb once: when it ends, and when it is left or started again
    /// part way.
    private func fileIfUnfiled() {
        guard unfiled else { return }
        unfiled = false
        guard run.isOver || run.metres > 0 else { return }
        let ended = records.record(mode: records.mode, day: day, score: run.score, metres: run.metres,
                                   stars: run.starsTaken, zapped: run.hopper.zapped)
        store.save(records)
        runEnded(ended)
    }

    /// Every climb ends here, exactly once, with its final score, already in
    /// the records. Anything else that wants to know how a climb went (a
    /// family leaderboard, say) hooks in here.
    private func runEnded(_ ended: SkyHopResult) {
        result = ended
    }
}
