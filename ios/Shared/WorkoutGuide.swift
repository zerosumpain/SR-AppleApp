import Foundation

// What is said, and when. PURE: a second goes in, and what to say about it, if
// anything, comes out. The Watch does the saying.
//
// The hard part of a voice in somebody's ear is keeping it quiet:
//
//  - A heart rate takes a couple of minutes to answer to a change of pace, so
//    nobody is told off for one at the start of a step, and a repeat too short
//    for it to catch up is never judged by it.
//  - It has to be off for a while. One high reading is a cuff or a kerb.
//  - Said once, it isn't said again for over a minute, and twice as long after
//    that each time. Somebody on a hill has heard it.
//  - An easy one is only ever told to slow down. Too slow isn't a thing it can be.
//  - Nothing is said in a step's last seconds, over the count to the next one.
struct WorkoutGuide: Codable, Equatable {
    struct Cue: Codable, Equatable {
        enum Kind: String, Codable { case start, step, soon, slower, faster, good, time, split, done, high, chase, best, way, astray }
        let kind: Kind
        /// Nil is a tap on the wrist and nothing said.
        let say: String?
        /// What the screen becomes for a moment: a word or two as big as they go,
        /// and a line under them.
        let word: String
        var line: String = ""
    }

    struct Settings: Codable, Equatable {
        var corrections = true
        var splits = true
    }

    struct Reading {
        /// Moving time: it stops when the recording is paused.
        var at: Double
        var bpm: Double?
        /// Seconds a kilometre.
        var pace: Double?
        var split: SplitBook.Split?
    }

    private(set) var steps: [WristStep]
    let sport: WristSport
    let title: String
    let heartMax: Double?
    var settings: Settings

    /// Past the last step is done, with the recording still going.
    private(set) var index = 0
    private(set) var stepBegan: Double = 0
    private(set) var finished = false

    private struct Beat: Codable, Equatable { let at: Double; let bpm: Double }
    private var started = false
    private var beats: [Beat] = []
    private var offSince: Double?
    private var offWay = 0
    private var okSince: Double?
    private var toldAt: Double?
    private var told = 0
    /// Times brought back to it in this step. After the first, it's said half as often.
    private var backs = 0
    private var praisedAt: Double?
    private var highSince: Double?
    private var highAt: Double?
    private var marks: Set<String> = []

    init(_ choice: WorkoutChoice, settings: Settings = Settings()) {
        steps = choice.steps.filter { $0.seconds > 0 }
        sport = choice.sport
        title = choice.title
        heartMax = choice.heartMax
        self.settings = settings
    }

    // MARK: Where it is

    var step: WristStep? { !finished && index < steps.count ? steps[index] : nil }
    var next: WristStep? { !finished && index + 1 < steps.count ? steps[index + 1] : nil }
    /// With no end it has nothing to count down to.
    var isOpen: Bool { steps.isEmpty || steps.contains { $0.seconds > 86_400 } }
    func left(at: Double) -> Double? { step.flatMap { $0.seconds > 86_400 ? nil : max(0, stepBegan + $0.seconds - at) } }
    func leftOfAll(at: Double) -> Double? {
        guard !isOpen, let left = left(at: at) else { return nil }
        return left + steps.dropFirst(index + 1).reduce(0) { $0 + $1.seconds }
    }
    /// "3 of 5", counting only the hard ones, and only where there are some to count.
    var rep: (n: Int, of: Int)? {
        let all = steps.filter { $0.kind == .work }.count
        guard all > 1, step?.kind == .work else { return nil }
        return (steps.prefix(index + 1).filter { $0.kind == .work }.count, all)
    }
    /// The pulse over the last twenty seconds: the middle one, so a stray one is ignored.
    var bpm: Double? {
        let v = beats.map(\.bpm).sorted()
        return v.isEmpty ? nil : v[v.count / 2]
    }
    /// −1 under what's asked, 1 over, 0 in it. Nil with nothing asked.
    func standing(bpm: Double?, pace: Double?) -> Int? {
        guard let step else { return nil }
        if let band = step.bpm { return bpm.map { $0 > band[1] ? 1 : $0 < band[0] ? -1 : 0 } }
        if let band = step.pace { return pace.map { $0 < band[0] ? 1 : $0 > band[1] ? -1 : 0 } }
        return nil
    }

    // MARK: Coached on the way

    /// How hard, for an outing nobody planned, decided in the middle of it.
    enum Effort: String, Codable, CaseIterable, Identifiable {
        case easy, steady, hard
        var id: String { rawValue }
        var name: String { ["easy": "Easy", "steady": "Steady", "hard": "Hard"][rawValue]! }
        /// Shares of the most the heart does, cut where the zones are.
        var band: (Double, Double) { self == .easy ? (0.6, 0.7) : self == .steady ? (0.7, 0.8) : (0.8, 0.9) }
    }

    /// A plan is already coached, and isn't to be written over.
    var canCoach: Bool { heartMax != nil && (steps.isEmpty || (steps.count == 1 && isOpen)) }

    /// Hold it to this from here, or to nothing.
    mutating func coach(_ effort: Effort?, at: Double) -> [Cue] {
        guard canCoach, let heartMax else { return [] }
        (index, stepBegan, finished) = (0, at, false)
        (offSince, okSince, toldAt, told, offWay, backs) = (nil, nil, nil, 0, 0, 0)
        guard let effort else {
            steps = []
            return [Cue(kind: .good, say: "I’ll leave you to it.", word: "On your own", line: "No coaching")]
        }
        let band = [(effort.band.0 * heartMax).rounded(), (effort.band.1 * heartMax).rounded()]
        let step = WristStep(kind: effort == .hard ? .work : .steady, seconds: .greatestFiniteMagnitude, bpm: band)
        steps = [step]
        return [Cue(kind: .start, say: "\(effort.name). \(target(step) ?? "")", word: effort.name, line: step.target ?? "")]
    }

    // MARK: A second going by

    mutating func tick(_ r: Reading) -> [Cue] {
        if let bpm = r.bpm, bpm > 30 { beats.append(Beat(at: r.at, bpm: bpm)) }
        beats.removeAll { $0.at < r.at - 20 }

        var out: [Cue] = []
        if !started {
            started = true
            out.append(Cue(kind: .start, say: opening, word: title, line: first))
        }
        out += move(r.at)
        if let split = r.split, settings.splits, sport.travels { out.append(said(split)) }
        // One thing at a time: whatever has just been said is enough to be getting on with.
        if out.isEmpty, let high = tooHigh(r.at) { out.append(high) }
        if out.isEmpty, settings.corrections, let c = correct(r) { out.append(c) }
        if out.isEmpty, let t = timing(r.at) { out.append(t) }
        return out
    }

    /// On to the next one early, by a press.
    mutating func skip(at: Double) -> [Cue] {
        guard step != nil else { return [] }
        return enter(index + 1, at: at)
    }

    private mutating func move(_ at: Double) -> [Cue] {
        var to = index, began = stepBegan
        guard !finished else { return [] }
        // A Watch held up for a while may have gone past more than one. Only where it is now is worth saying.
        while to < steps.count, at >= began + steps[to].seconds { began += steps[to].seconds; to += 1 }
        guard to != index, !steps.isEmpty else { return [] }
        let cue = enter(to, at: at)
        stepBegan = began
        return cue
    }

    private mutating func enter(_ to: Int, at: Double) -> [Cue] {
        index = to
        stepBegan = at
        (offSince, okSince, toldAt, told, offWay, backs) = (nil, nil, nil, 0, 0, 0)
        guard to < steps.count else {
            finished = true
            return [Cue(kind: .done, say: ending, word: "Done", line: "\(WorkoutWords.spell(steps.reduce(0) { $0 + $1.seconds })). Still recording.")]
        }
        let s = steps[to]
        return [Cue(kind: .step, say: words(for: s), word: s.name, line: [rep.map { "\($0.n) of \($0.of)" }, WorkoutWords.clock(s.seconds), s.target].compactMap { $0 }.joined(separator: " · "))]
    }

    /// The first thing asked for, under the title.
    private var first: String {
        guard let s = steps.first else { return "Off you go" }
        let time = s.seconds > 86_400 ? nil : WorkoutWords.clock(s.seconds)
        return [steps.count > 1 ? s.name : nil, time, s.target].compactMap { $0 }.joined(separator: " · ")
    }

    private var opening: String {
        guard let s = steps.first else { return "\(title). Off you go." }
        if steps.count == 1 {
            guard s.seconds <= 86_400 else { return "\(title). \(target(s) ?? "Off you go.")" }
            return [title == sport.name ? "\(title), \(WorkoutWords.spell(s.seconds))." : "\(title). \(WorkoutWords.spell(s.seconds)).", target(s) ?? "Off you go."].joined(separator: " ")
        }
        return "\(title). \(words(for: s))"
    }

    private var ending: String {
        let all = WorkoutWords.spell(steps.reduce(0) { $0 + $1.seconds })
        return sport.travels ? "That’s your \(all). Well done. Walk for a few minutes, and end it when you’re ready." : "That’s your \(all). Well done. End it when you’re ready."
    }

    private func words(for s: WristStep) -> String {
        let time = WorkoutWords.spell(s.seconds)
        switch s.kind {
        case .warm: return ["Warm up for \(time).", target(s)].compactMap { $0 }.joined(separator: " ")
        case .steady: return ["\(time).", target(s)].compactMap { $0 }.joined(separator: " ")
        case .work:
            let n = rep.map { $0.n == $0.of ? "Last one. " : "Number \($0.n) of \($0.of). " } ?? ""
            return ["\(n)\(time) hard.", target(s)].compactMap { $0 }.joined(separator: " ")
        case .ease: return "Easy for \(time). Let it come down."
        case .cool: return "Hard part done. \(time) easy to finish."
        }
    }

    private func target(_ s: WristStep) -> String? {
        if let b = s.bpm {
            return s.kind == .work ? "Heart rate \(Int(b[0])) to \(Int(b[1]))." : "Keep your heart rate under \(Int(b[1]))."
        }
        if let p = s.pace {
            return sport.isRide ? nil : "Between \(WorkoutWords.spellPace(p[0])) and \(WorkoutWords.spellPace(p[1])) a kilometre."
        }
        return s.kind == .work && steps.count == 1 && sport.isRun ? "As far as you can go, evenly." : nil
    }

    private func said(_ s: SplitBook.Split) -> Cue {
        let pulse = s.bpm.map { " Heart rate \(Int($0.rounded()))." } ?? ""
        let beat = s.bpm.map { " · \(Int($0.rounded())) bpm" } ?? ""
        if sport.isRide {
            return Cue(kind: .split, say: "\(s.n * 5) kilometres. \(WorkoutWords.spell(s.seconds)) for the last five.\(pulse)", word: WorkoutWords.clock(s.seconds), line: "\(s.n * 5) km\(beat)")
        }
        return Cue(kind: .split, say: "\(WorkoutWords.counted(s.n, "kilometre")). \(WorkoutWords.spellPace(s.seconds)) for that one.\(pulse)", word: WorkoutWords.clock(s.seconds), line: "Kilometre \(s.n)\(beat)")
    }

    // MARK: Keeping to it

    private static let (sustained, paceSustained, gap): (Double, Double, Double) = (20, 30, 75)

    private mutating func correct(_ r: Reading) -> Cue? {
        guard let s = step, let way = off(s, r) else { (offSince, offWay) = (nil, 0); return nil }
        let gone = r.at - stepBegan
        if way == 0 {
            (offSince, offWay) = (nil, 0)
            if okSince == nil { okSince = r.at }
            guard told > 0, let ok = okSince, r.at - ok >= 20 else { return nil }
            told = 0
            backs += 1
            guard praisedAt.map({ r.at - $0 > 300 }) ?? true else { return nil }
            praisedAt = r.at
            return Cue(kind: .good, say: "That’s it. Hold that.", word: "That’s it", line: "Hold that")
        }
        okSince = nil
        if way != offWay { (offSince, offWay) = (r.at, way) }
        guard gone >= grace(s), s.seconds - gone > 20, r.at - (offSince ?? r.at) >= (s.bpm != nil ? Self.sustained : Self.paceSustained) else { return nil }
        if let toldAt, r.at - toldAt < Self.gap * pow(2, Double(min(3, max(0, told - 1) + min(1, backs)))) { return nil }
        toldAt = r.at
        told += 1
        return wording(s, r, way)
    }

    /// 1 is too hard, −1 too easy, and nil is nothing to go by.
    private func off(_ s: WristStep, _ r: Reading) -> Int? {
        if let band = s.bpm {
            // A repeat under three minutes is over before the heart has caught up with it.
            guard let bpm, !(s.kind == .work && s.seconds < 180) else { return nil }
            if bpm > band[1] + 3 { return 1 }
            return s.kind == .work && bpm < band[0] - 3 ? -1 : 0
        }
        if let band = s.pace, let pace = r.pace {
            if pace < band[0] - 5 { return 1 }
            return pace > band[1] + 5 ? -1 : 0
        }
        return nil
    }

    private func grace(_ s: WristStep) -> Double {
        if s.bpm == nil { return 60 }
        // On the way up it's slow. Over the top early in a hard one is worth knowing sooner.
        return s.kind == .work ? (offWay > 0 ? 60 : 150) : 120
    }

    private func wording(_ s: WristStep, _ r: Reading, _ way: Int) -> Cue {
        if let b = s.bpm, let bpm {
            let now = Int(bpm.rounded())
            if way > 0 {
                let text = s.kind == .work ? "Heart rate \(now). Hold back a little, so you can finish."
                    : told == 1 ? "Slow down a little. Heart rate \(now), and you want under \(Int(b[1]))."
                    : told == 2 ? "Still \(now). \(sport.isRun ? "Walk for a minute if you need to." : "Ease right off.") You want under \(Int(b[1]))."
                    : "Heart rate \(now). Still too high."
                return Cue(kind: .slower, say: text, word: s.kind == .work ? "Hold back" : "Slow down", line: "\(now). You want under \(Int(b[1]))")
            }
            return Cue(kind: .faster, say: "Push on. Heart rate \(now), and you’re after \(Int(b[0])).", word: "Push on", line: "\(now). You’re after \(Int(b[0]))")
        }
        let pace = r.pace ?? 0
        let p = s.pace ?? [0, 0]
        return way > 0
            ? Cue(kind: .slower, say: "Too quick. That’s \(WorkoutWords.spellPace(pace)) a kilometre. Ease back to \(WorkoutWords.spellPace(p[0])).", word: "Ease back", line: "\(WorkoutWords.pace(pace)). You want \(WorkoutWords.pace(p[0]))")
            : Cue(kind: .faster, say: "Pick it up. That’s \(WorkoutWords.spellPace(pace)) a kilometre, and you’re after \(WorkoutWords.spellPace(p[1])).", word: "Pick it up", line: "\(WorkoutWords.pace(pace)). You’re after \(WorkoutWords.pace(p[1]))")
    }

    /// As high as it goes, with nothing hard asked for. Said whatever the settings are.
    private mutating func tooHigh(_ at: Double) -> Cue? {
        guard let heartMax, heartMax > 120, let bpm, bpm >= heartMax, step?.kind != .work else { highSince = nil; return nil }
        if highSince == nil { highSince = at }
        guard at - (highSince ?? at) >= 30, highAt.map({ at - $0 > 180 }) ?? true else { return nil }
        highAt = at
        return Cue(kind: .high, say: "Your heart rate is \(Int(bpm.rounded())), about as high as it goes. Slow to a walk. If you feel unwell, stop.", word: "Walk", line: "\(Int(bpm.rounded())). That’s as high as it goes")
    }

    // MARK: How long is left

    private mutating func timing(_ at: Double) -> Cue? {
        guard let s = step, let left = left(at: at) else { return nil }
        if left <= 3, mark("soon\(index)") { return Cue(kind: .soon, say: nil, word: next?.name ?? "Done", line: "In three") }
        if steps.count == 1, s.seconds >= 1200 {
            if left <= s.seconds / 2, left > s.seconds / 2 - 30, mark("half") { return Cue(kind: .time, say: "Halfway. \(WorkoutWords.spell(left)) to go.", word: "Halfway", line: "\(WorkoutWords.clock(left.rounded())) to go") }
            if left <= 300, left > 270, mark("five") { return Cue(kind: .time, say: "5 minutes left.", word: "5:00", line: "left") }
        }
        if s.kind == .work, s.seconds >= 240, left <= 60, left > 40, mark("minute\(index)") { return Cue(kind: .time, say: "One minute left.", word: "1:00", line: "left of this one") }
        return nil
    }

    private mutating func mark(_ key: String) -> Bool { marks.insert(key).inserted }
}

/// Which of them does the talking.
enum VoiceFrom: String, Codable, CaseIterable, Identifiable {
    /// The iPhone when something is playing on it or there are headphones in,
    /// because only it can turn its own music down. The Watch otherwise.
    case auto, iphone, watch, off

    var id: String { rawValue }
    var name: String {
        switch self {
        case .auto: return "Automatic"
        case .iphone: return "iPhone"
        case .watch: return "Watch"
        case .off: return "Off"
        }
    }

    /// Whether to ask the phone first. Headphones on the Watch itself mean the
    /// music is coming from there, and so should the voice.
    func asksPhone(reachable: Bool, watchHasHeadphones: Bool) -> Bool {
        switch self {
        case .auto: return reachable && !watchHasHeadphones
        case .iphone: return reachable
        case .watch, .off: return false
        }
    }
}
