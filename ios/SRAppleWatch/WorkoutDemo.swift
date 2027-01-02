import SwiftUI

/// Screens with invented figures on them, for photographs in the simulator: it
/// has no heart, goes nowhere, and can't answer Apple Health's question.
///
///     simctl launch <watch> <bundle> -SRWorkoutDemo heart
@MainActor
enum WorkoutDemo {
    #if DEBUG
    static let name: String? = {
        let words = ProcessInfo.processInfo.arguments
        return words.firstIndex(of: "-SRWorkoutDemo").flatMap { $0 + 1 < words.count ? words[$0 + 1] : nil }
    }()
    #else
    static let name: String? = nil
    #endif

    static var side: WorkoutScreen.Side {
        switch name {
        case "controls", "controls-free": return .controls
        case "music": return .music
        case "lifts": return .lifts
        default: return .line
        }
    }

    static var lens: WorkoutLens? { name.flatMap { WorkoutLens(rawValue: $0.replacingOccurrences(of: "ride-", with: "").replacingOccurrences(of: "-ahead", with: "")) } }

    #if DEBUG
    static let plan: WristPlan = {
        let easy: [Double] = [131, 145], hard: [Double] = [167, 176]
        var reps = [WristStep(kind: .warm, seconds: 600, bpm: easy)]
        for i in 0..<4 {
            reps.append(WristStep(kind: .work, seconds: 240, bpm: hard))
            if i < 3 { reps.append(WristStep(kind: .ease, seconds: 180)) }
        }
        reps.append(WristStep(kind: .cool, seconds: 300))
        return WristPlan(day: WristPlan.day(of: Date()), word: "Intervals", line: "Rested, so today is the hard one.", ground: "orange", stop: false,
                         heart: .init(rest: 50, max: 186, easy: easy), sessions: [
            WristSession(id: "today", title: "Intervals", sport: "run", minutes: 40, km: 7.2, how: "Four hard efforts of four minutes, with three minutes easy between.", first: nil, steps: reps, lifts: []),
            WristSession(id: "easier", title: "Easy", label: "Make it easier", sport: "run", minutes: 50, km: 7.6, how: "You should be able to talk the whole way.", first: nil, steps: [WristStep(kind: .steady, seconds: 3000, bpm: easy)], lifts: []),
            WristSession(id: "strength", title: "Strength A", sport: "strength", minutes: 40, km: nil, how: "Stop each set with two left in you.", first: nil, steps: [], lifts: ["Leg press, 3 × 8", "Romanian deadlift, 3 × 8", "Calf raise, 3 × 12", "Row, 3 × 10"]),
        ])
    }()

    private static let snapshot: WatchSnapshot = {
        func figure(_ key: String, _ label: String, _ display: String, _ unit: String?, _ fraction: Double? = nil) -> WatchSnapshot.Figure {
            .init(key: key, label: label, display: display, unit: unit, fraction: fraction)
        }
        return WatchSnapshot(generatedAt: Date(), readiness: figure("readiness", "Primed", "72", nil, 0.72), recovery: figure("recovery", "Recovery", "68", "%", 0.68),
                             figures: [figure("hrv", "HRV", "64", "ms"), figure("rhr", "Resting", "52", "bpm"), figure("sleep", "Sleep", "7h 24m", nil)],
                             healthUpdatedAt: nil,
                             alerts: [.init(id: "1", title: "Nightly backup finished", severity: "info", createdAt: "2027-01-01T06:40:00Z"),
                                      .init(id: "2", title: "The boiler sensor has stopped reporting", severity: "warn", createdAt: "2027-01-01T05:10:00Z")],
                             unread: 2, showsAlerts: true, sync: .init(queued: 0, lastUpload: nil, gate: nil),
                             connectionNeedsFixing: false, pinnedFlows: [.init(slug: "morning", title: "Morning briefing"), .init(slug: "lights", title: "Lights off")], workouts: plan,
                             notesWaiting: name == "note-waiting" ? 1 : 0)
    }()

    /// Round an invented park, from its gate and back.
    private static let way: [(Double, Double)] = [
        (0.52, 0.98), (0.4, 0.95), (0.33, 0.86), (0.35, 0.74), (0.28, 0.65), (0.14, 0.62), (0.05, 0.52), (0.07, 0.38), (0.18, 0.3), (0.22, 0.18), (0.33, 0.06),
        (0.48, 0.03), (0.58, 0.1), (0.57, 0.24), (0.64, 0.33), (0.78, 0.32), (0.91, 0.4), (0.97, 0.54), (0.9, 0.67), (0.77, 0.71), (0.72, 0.83), (0.64, 0.94), (0.54, 0.98),
    ]

    private enum Kind { case reps, easy, free, ride, lifts }

    /// Call once, at launch.
    static func begin() {
        guard let name else { return }
        WatchModel.shared.pretend(snapshot)
        if name.hasPrefix("note") {
            // Four seconds of somebody talking: words, and the gaps between them.
            let voice = (0..<WristNote.trace).map { i -> Double in
                let x = Double(i), word = abs(sin(x / 4.6)) * (0.7 + 0.3 * sin(x / 1.3))
                return max(0.04, min(1, word)) * (i.isMultiple(of: 2) ? 1 : -1)
            }
            switch name {
            case "note-on": WatchNotes.shared.pretend(.recording, seconds: 23, levels: Array(voice.prefix(31)))
            case "note-saved": WatchNotes.shared.pretend(.kept(23), seconds: 23, levels: [])
            default: break
            }
            return
        }
        guard !["alerts", "flows", "status", "today", "train", "train-foot", "session", "session-foot", "free", "voice"].contains(name) else { return }

        let kind: Kind = name.hasPrefix("ride") ? .ride : name == "lifts" ? .lifts : ["over", "easy", "cue-slow", "whole-easy"].contains(name) ? .easy : ["open", "controls-free", "zones", "chase", "chase-ahead"].contains(name) || name.hasPrefix("home") ? .free : .reps
        let choice: WorkoutChoice
        let end: Int
        switch kind {
        case .reps: (choice, end) = (.planned(plan.sessions[0], heart: plan.heart, indoors: false), 1183)
        case .easy: (choice, end) = (.planned(plan.sessions[1], heart: plan.heart, indoors: false), 1690)
        case .lifts: (choice, end) = (.planned(plan.sessions[2], heart: plan.heart, indoors: false), 754)
        case .free: (choice, end) = (.free(.run, indoors: false, minutes: nil, easy: false, heart: plan.heart), 1562)
        case .ride: (choice, end) = (.free(.ride, indoors: false, minutes: nil, easy: false, heart: plan.heart), 2950)
        }

        // A run through the real rules, a second at a time, to where the
        // photograph is taken.
        var guide = WorkoutGuide(choice), story = WorkoutStory(), n = WorkoutFigures()
        var book = SplitBook(every: kind == .ride ? 5000 : 1000), cue: WorkoutGuide.Cue?
        var track: [(lat: Double, lon: Double)] = [], bpm = 96.0, metres = 0.0
        for t in 0...end {
            let x = Double(t), wander = 5 * sin(x / 97) + 3 * sin(x / 212 + 1) + 2 * sin(x / 31)
            let hard = guide.step?.kind == .work, easing = guide.step?.kind == .ease
            let target: Double = kind == .lifts ? 112 + 14 * sin(x / 40) : kind == .ride ? 138 + 14 * sin(x / 260) : hard ? 173 : easing ? 138 : (name == "over" && t > 1380) || (name == "cue-slow" && t > 1540) ? 158 : 137
            bpm += (target + wander - bpm) / 32
            let speed = kind == .lifts ? 0 : kind == .ride ? 7.4 + sin(x / 90) * 1.6 : (hard ? 3.55 : easing ? 2.2 : 2.68) + sin(x / 50) * 0.12
            metres += speed
            (n.elapsed, n.metres, n.bpm) = (x, metres, bpm)
            (n.pace, n.speed, n.speedMax) = (speed > 0 ? 1000 / speed : nil, speed, max(n.speedMax, speed * 1.3))
            n.height = 14 * sin(x / 310) + 5 * sin(x / 90)
            if kind != .ride && kind != .lifts { (n.cadence, n.power) = (164 + (hard ? 12 : 0) + 3 * sin(x / 30), (hard ? 318 : 241) + 14 * sin(x / 22)) }
            n.bpmMax = max(n.bpmMax ?? 0, bpm)
            n.zones.add(1, bpm: bpm, max: 186)
            let split = kind == .lifts ? nil : book.add(at: x, dt: 1, metres: metres, bpm: bpm)
            for said in guide.tick(.init(at: x, bpm: bpm, pace: n.pace, split: split)) where said.kind != .soon {
                if name.hasPrefix("cue"), wants(name, said) { cue = said }
            }
            story.entered(guide.index, at: guide.stepBegan)
            story.add(n.sample)
            if t % 12 == 0 {
                let along = Double(t) / Double(end) * Double(way.count - 1), k = min(way.count - 2, Int(along)), share = along - Double(k)
                track.append((-0.01 * (way[k].1 + (way[k + 1].1 - way[k].1) * share), 0.01 * (way[k].0 + (way[k + 1].0 - way[k].0) * share)))
            }
        }
        n.splits = book.splits
        (n.bpmMean, n.kcal, n.climb, n.altitude, n.fix) = (kind == .lifts ? 109 : 152, kind == .ride ? 412 : kind == .lifts ? 131 : 286, kind == .ride ? 214 : 31, 58, 6)
        (n.stride, n.bounce, n.contact) = (1.19, 8.4, 236)
        let stage: WorkoutRecorder.Stage = name == "count" ? .counting(3) : name.hasPrefix("saved") ? .saved : name == "paused" ? .paused : .running
        var (chase, standing, home, facing): (SegmentChase, SegmentChase.Standing?, WayHome?, Double?) = (SegmentChase(), nil, nil, nil)
        if name.hasPrefix("chase") {
            chase.take([segment], lat: 0, lon: 0)
            standing = name == "chase" ? .init(segment: segment, ahead: nil, left: 460, gap: 12, quicker: 0.07, pace: 338, hope: .hard)
                : .init(segment: segment, ahead: 240, left: 1100, gap: nil, quicker: 0.03, pace: 355, hope: .near)
        }
        if name.hasPrefix("home"), var way = WayHome(track: track) {
            for spot in track.reversed().prefix(name == "home-astray" ? 42 : 29) { _ = way.add(lat: spot.lat, lon: spot.lon) }
            if name == "home-astray", let at = track.reversed().dropFirst(41).first { _ = way.add(lat: at.lat + 0.0004, lon: at.lon - 0.0004) }
            (home, facing) = (way, way.reading.bearing - 25)
        }
        WorkoutRecorder.shared.pretend(choice, guide: guide, now: n, story: story, track: track, lifts: [0, 1], cue: cue, stage: stage,
                                       chase: chase, standing: standing, home: home, facing: facing)
    }

    private static let segment = LiveSegment(id: 1, name: "otter.lantern.hill", metres: 1100, climbM: 24, efforts: 6, best: .init(seconds: 390, bpm: 158), usual: 421,
                                             line: [[0, 0, 0, 0], [0.01, 0, 1100, 390]])

    private static func wants(_ name: String, _ cue: WorkoutGuide.Cue) -> Bool {
        switch name {
        case "cue-slow": return cue.kind == .slower
        case "cue-hard": return cue.kind == .step && cue.word == "Hard"
        case "cue-split": return cue.kind == .split
        default: return cue.kind == .step
        }
    }
    #endif
}
