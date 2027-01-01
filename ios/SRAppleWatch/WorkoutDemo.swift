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
        case "controls": return .controls
        case "music": return .music
        default: return .figures
        }
    }

    static var page: WorkoutPage {
        guard let name else { return .now }
        return WorkoutPage(rawValue: name.replacingOccurrences(of: "ride-", with: "")) ?? .now
    }

    #if DEBUG
    static let plan: WristPlan = {
        let easy: [Double] = [131, 145]
        let hard: [Double] = [167, 176]
        var reps = [WristStep(kind: .warm, seconds: 600, bpm: easy)]
        for i in 0..<4 {
            reps.append(WristStep(kind: .work, seconds: 240, bpm: hard))
            if i < 3 { reps.append(WristStep(kind: .ease, seconds: 180)) }
        }
        reps.append(WristStep(kind: .cool, seconds: 300))
        return WristPlan(day: WristPlan.day(of: Date()), word: "Intervals", line: "Rested, so today is the hard one.", stop: false,
                         heart: .init(rest: 50, max: 186, easy: easy), sessions: [
            WristSession(id: "today", title: "Intervals", sport: "run", minutes: 40, km: 7.2, how: "Four hard efforts of four minutes, with three minutes easy between.", first: nil, steps: reps, lifts: []),
            WristSession(id: "easier", title: "Keep it easy", sport: "run", minutes: 35, km: 5.6, how: "You should be able to talk the whole way.", first: nil, steps: [WristStep(kind: .steady, seconds: 2100, bpm: easy)], lifts: []),
            WristSession(id: "strength", title: "Weights", sport: "strength", minutes: 40, km: nil, how: "Stop each set with two left in you.", first: nil, steps: [], lifts: ["Leg press, 3 × 8", "Romanian deadlift, 3 × 8", "Calf raise, 3 × 12", "Row, 3 × 10"]),
        ])
    }()

    /// Call once, at launch.
    static func begin() {
        guard let name else { return }
        WatchModel.shared.pretend(plan: plan)
        guard !["today", "train", "session", "free", "voice"].contains(name) else { return }
        let recorder = WorkoutRecorder.shared
        let ride = name.hasPrefix("ride-")
        let choice: WorkoutChoice
        if ride {
            choice = .free(.ride, indoors: false, minutes: 90, easy: true, heart: plan.heart)
        } else {
            choice = .planned(plan.sessions[name == "lifts" ? 2 : 0], heart: plan.heart, indoors: false)
        }
        // Run through the real rules to where the photograph is taken.
        var guide = WorkoutGuide(choice)
        let at: Double = ride ? 2950 : 1103
        for t in 0...Int(at) { _ = guide.tick(.init(at: Double(t), bpm: 150)) }
        var n = WorkoutFigures()
        (n.elapsed, n.bpm, n.bpmMean, n.bpmMax, n.kcal) = (at, ride ? 139 : 171, ride ? 134 : 152, ride ? 156 : 179, ride ? 412 : 236)
        for (bpm, seconds) in [(100.0, 62), (120, 240), (138, 431), (158, 212), (172, 158)] {
            for _ in 0..<seconds { n.zones.add(1, bpm: bpm, max: 186) }
        }
        (n.climb, n.altitude, n.fix) = (ride ? 214 : 31, 58, 6)
        if name != "lifts" {
            n.metres = ride ? 21_340 : 3280
            (n.pace, n.speed, n.speedMax) = (288, ride ? 7.4 : 3.47, 12.9)
            (n.cadence, n.power) = ride ? (nil, nil) : (174, 288)
            (n.stride, n.bounce, n.contact) = (1.19, 8.4, 236)
            n.splits = ride
                ? [.init(n: 1, seconds: 702, bpm: 128), .init(n: 2, seconds: 688, bpm: 133), .init(n: 3, seconds: 731, bpm: 139), .init(n: 4, seconds: 655, bpm: 137)]
                : [.init(n: 1, seconds: 372, bpm: 138), .init(n: 2, seconds: 341, bpm: 149), .init(n: 3, seconds: 318, bpm: 163)]
        }
        let cue = name == "cue" ? WorkoutGuide.Cue(kind: .slower, say: nil, show: "Slow down · 181") : nil
        let stage: WorkoutRecorder.Stage = name == "count" ? .counting(3) : name == "saved" ? .saved : name == "paused" ? .paused : .running
        recorder.pretend(choice, guide: guide, now: n, cue: cue, stage: stage)
    }
    #endif
}
