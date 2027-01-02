import Foundation

// A workout as a line (John, 2027-01-01: the Watch should borrow "the timeline
// aesthetic of the mobile app"). PURE: what the line is at any second, for the
// Watch to draw.
//
// On the wrist there is room for one length of it at a time, from the last stop
// to the next: this repeat, this kilometre. Whoever is running is the dot, and
// goes down it. Behind the dot the line is what happened; ahead it's dotted.

/// One reading kept for drawing. Every few seconds is plenty: the line is an inch long.
struct WorkoutSample: Codable, Equatable {
    var at: Double
    var metres: Double = 0
    var bpm: Double?
    /// Seconds a kilometre.
    var pace: Double?
    var cadence: Double?
    var power: Double?
    /// Metres up.
    var height: Double?
}

/// What the line is drawn from. The crown goes from one to the next.
enum WorkoutLens: String, Codable, CaseIterable, Identifiable {
    case heart, zones, pace, chase, form, power, climb
    var id: String { rawValue }

    /// Only what this one can have. A ride has power when something on it measures it.
    static func all(for sport: WristSport, indoors: Bool, hasPower: Bool, hasSegments: Bool = false) -> [WorkoutLens] {
        var out: [WorkoutLens] = [.heart, .zones]
        if sport.travels { out.append(.pace) }
        if hasSegments { out.append(.chase) }
        if sport.isRun { out.append(.form) }
        if hasPower { out.append(.power) }
        if sport.travels, !indoors { out.append(.climb) }
        return out
    }

    /// The smallest spread it's drawn at, so a steady heart is a straight line
    /// and not a mountain range.
    fileprivate var least: Double {
        switch self {
        case .heart, .zones: return 24
        case .pace, .chase: return 90
        case .form: return 24
        case .power: return 120
        case .climb: return 16
        }
    }

    fileprivate func value(_ s: WorkoutSample) -> Double? {
        switch self {
        case .heart, .zones: return s.bpm
        // Upside down, so that harder is always the same way.
        case .pace, .chase: return s.pace.map { -min($0, 1200) }
        case .form: return s.cadence
        case .power: return s.power
        case .climb: return s.height
        }
    }

    fileprivate func band(of step: WristStep?) -> (lo: Double, hi: Double)? {
        switch self {
        case .heart, .zones: return step?.bpm.map { ($0[0], $0[1]) }
        case .pace where step?.bpm == nil: return step?.pace.map { (-$0[1], -$0[0]) }
        default: return nil
        }
    }

    /// Whether this is the thing the step is held to.
    func holds(_ step: WristStep?) -> Bool { band(of: step) != nil }
}

/// The length of the line on the screen: from one stop to the next.
struct WorkoutStretch: Equatable {
    /// The stop behind.
    let title: String
    let from: Double
    /// How far along it, 0 to 1. Nil when nobody can say how long it is.
    let done: Double?
    /// The stop ahead, and the seconds to it when they can be known.
    let next: String
    let left: Double?
}

/// A stop on the whole of it.
struct WorkoutStop: Equatable, Identifiable {
    enum State: Equatable { case done, now, later }
    let id: String
    let title: String
    var detail: String?
    var figure: String?
    let state: State
    var hard = false
    /// How hard the heart went on the way, 0 to 4.
    var zone: Int?
}

struct WorkoutStory: Codable, Equatable {
    struct Part: Codable, Equatable { let index: Int; let began: Double }

    static let every: Double = 5
    private(set) var samples: [WorkoutSample] = []
    /// When each step of the plan began.
    private(set) var parts: [Part] = []

    mutating func add(_ sample: WorkoutSample) {
        if let last = samples.last, sample.at - last.at < Self.every { return }
        samples.append(sample)
    }

    mutating func entered(_ index: Int, at: Double) {
        if parts.last?.index != index { parts.append(Part(index: index, began: at)) }
    }

    // MARK: The length on the screen

    static func stretch(guide: WorkoutGuide?, sport: WristSport, title: String, at: Double, metres: Double, speed: Double?, splits: [SplitBook.Split]) -> WorkoutStretch {
        if let guide, let step = guide.step, let left = guide.left(at: at) {
            let name = guide.rep.map { "\(step.name) \($0.n) of \($0.of)" } ?? (guide.steps.count == 1 ? title : step.name)
            return WorkoutStretch(title: name, from: guide.stepBegan, done: max(0, min(1, 1 - left / step.seconds)), next: guide.next?.name ?? "Done", left: left)
        }
        if sport.travels {
            let every: Double = sport.isRide ? 5000 : 1000, n = splits.count
            let into = metres - Double(n) * every
            let left = speed.flatMap { $0 > 0.4 ? max(0, every - into) / $0 : nil }
            return WorkoutStretch(title: n == 0 ? title : "\(n * Int(every) / 1000) km", from: splits.reduce(0) { $0 + $1.seconds },
                                  done: max(0, min(1, into / every)), next: "\((n + 1) * Int(every) / 1000) km", left: left)
        }
        let tens = (at / 600).rounded(.down)
        return WorkoutStretch(title: tens == 0 ? title : "\(Int(tens) * 10) min", from: tens * 600, done: (at - tens * 600) / 600,
                              next: "\(Int(tens + 1) * 10) min", left: (tens + 1) * 600 - at)
    }

    /// How far to each side the line is, from its start to now, `count` times.
    /// 0 is the middle and ±1 as far as it goes; the edges of what's asked for
    /// are at ±`edge`. Right is harder.
    static let edge = 0.55

    func bends(_ lens: WorkoutLens, step: WristStep?, from: Double, now: WorkoutSample, count: Int = 40) -> [Double] {
        let part = samples.filter { $0.at >= from && $0.at < now.at } + [now]
        let known = part.compactMap { s in lens.value(s).map { (at: s.at, v: $0) } }
        guard known.count > 1, count > 1 else { return Array(repeating: known.first.map { place($0.v, lens, step, known.map(\.v)) } ?? 0, count: count) }
        let all = known.map(\.v)
        var out: [Double] = [], k = 0
        let half = (now.at - from) / Double(count - 1) / 2
        for i in 0..<count {
            let t = from + (now.at - from) * Double(i) / Double(count - 1)
            while k + 1 < known.count, known[k + 1].at <= t { k += 1 }
            // Half an hour is forty points of a minute each, and each is the mean of it.
            if half > Self.every, i < count - 1 {
                let near = known.filter { abs($0.at - t) <= half }
                if near.count > 1 {
                    out.append(place(near.reduce(0) { $0 + $1.v } / Double(near.count), lens, step, all))
                    continue
                }
            }
            let a = known[k], b = known[min(k + 1, known.count - 1)]
            let share = b.at > a.at ? max(0, min(1, (t - a.at) / (b.at - a.at))) : 0
            out.append(place(a.v + (b.v - a.v) * share, lens, step, all))
        }
        // A heart rate is a jagged thing, and the line on the phone is not.
        return out.indices.map { i in
            let near = out[max(0, i - 1)...min(out.count - 1, i + 1)]
            return i == out.count - 1 ? out[i] : near.reduce(0, +) / Double(near.count)
        }
    }

    /// The last few minutes of one figure, 0 to 1 and harder higher, for a small
    /// chart. Empty until there's enough to draw.
    func recent(_ lens: WorkoutLens, now: WorkoutSample, seconds: Double = 300, count: Int = 30) -> [Double] {
        let from = max(samples.first?.at ?? now.at, now.at - seconds)
        let known = samples.filter { $0.at >= from && $0.at < now.at }.compactMap(lens.value).count
        guard now.at - from >= 30, known >= 4 else { return [] }
        return bends(lens, step: nil, from: from, now: now, count: count).map { min(1, max(0, 0.5 + $0 / 2)) }
    }

    private func place(_ v: Double, _ lens: WorkoutLens, _ step: WristStep?, _ all: [Double]) -> Double {
        if let band = lens.band(of: step) {
            let half = max(1, (band.hi - band.lo) / 2)
            return max(-1, min(1, (v - (band.lo + band.hi) / 2) / half * Self.edge))
        }
        let lo = all.min() ?? v, hi = all.max() ?? v
        return (v - (lo + hi) / 2) / max(lens.least, hi - lo) * 2 * 0.8
    }

    /// How hard the heart was going along the same length, for its colour. Nil
    /// under half of the most, or unknown.
    func zones(from: Double, now: WorkoutSample, max most: Double, count: Int = 12) -> [Int?] {
        let part = samples.filter { $0.at >= from && $0.at < now.at } + [now]
        return (0..<count).map { i in
            let t = from + (now.at - from) * Double(i) / Double(Swift.max(1, count - 1))
            guard let bpm = part.last(where: { $0.at <= t })?.bpm ?? part.first?.bpm else { return nil }
            return ZoneClock.zone(bpm, max: most)
        }
    }

    // MARK: The whole of it

    /// Everything done, where it is now, and what's to come, with the time of
    /// day it ends.
    func stops(guide: WorkoutGuide?, sport: WristSport, at: Double, metres: Double, splits: [SplitBook.Split], heartMax: Double, clock: Date, calendar: Calendar = .current) -> [WorkoutStop] {
        var out: [WorkoutStop] = []
        let steps = guide?.steps ?? []
        if let guide, steps.count > 1 {
            for (i, step) in steps.enumerated() {
                let n = steps.prefix(i + 1).filter { $0.kind == .work }.count, of = steps.filter { $0.kind == .work }.count
                let title = step.kind == .work && of > 1 ? "\(step.name) \(n)" : step.name
                let began = parts.first { $0.index == i }?.began, ended = parts.first { $0.index > i }?.began
                if i < guide.index || guide.finished {
                    // One gone past without being in it was skipped.
                    guard let began, let ended, ended - began >= 1 else { continue }
                    let sum = summary(from: began, to: ended, sport: sport)
                    out.append(WorkoutStop(id: "step\(i)", title: title, detail: sum.words, figure: WorkoutWords.clock(ended - began), state: .done,
                                           hard: step.kind == .work, zone: sum.bpm.flatMap { ZoneClock.zone($0, max: heartMax) }))
                } else if i == guide.index {
                    out.append(WorkoutStop(id: "step\(i)", title: title, detail: step.target, figure: guide.left(at: at).map { WorkoutWords.clock($0.rounded(.up)) }, state: .now, hard: step.kind == .work))
                } else {
                    out.append(WorkoutStop(id: "step\(i)", title: title, detail: step.target, figure: WorkoutWords.clock(step.seconds), state: .later, hard: step.kind == .work))
                }
            }
        } else {
            for split in splits {
                out.append(WorkoutStop(id: "km\(split.n)", title: "\(split.n * (sport.isRide ? 5 : 1)) km", detail: split.bpm.map { "\(Int($0.rounded())) bpm" },
                                       figure: WorkoutWords.clock(split.seconds), state: .done, zone: split.bpm.flatMap { ZoneClock.zone($0, max: heartMax) }))
            }
            if guide?.finished != true {
                out.append(WorkoutStop(id: "now", title: "Now", detail: steps.first?.target, figure: sport.travels ? "\(WorkoutWords.km(metres)) km" : WorkoutWords.clock(at), state: .now))
            }
        }
        if let guide, guide.finished {
            out.append(WorkoutStop(id: "end", title: "Done", detail: "Still recording", figure: WorkoutWords.clock(at), state: .now))
        } else if let left = guide?.leftOfAll(at: at) {
            out.append(WorkoutStop(id: "end", title: "Done", detail: "in \(WorkoutWords.clock(left.rounded(.up)))", figure: Self.time(clock.addingTimeInterval(left), calendar), state: .later))
        }
        return out
    }

    private func summary(from: Double, to: Double, sport: WristSport) -> (words: String?, bpm: Double?) {
        let part = samples.filter { $0.at >= from && $0.at <= to }
        let beats = part.compactMap(\.bpm)
        let bpm = beats.isEmpty ? nil : beats.reduce(0, +) / Double(beats.count)
        var words: [String] = []
        if sport.travels, let a = part.first, let b = part.last, b.metres - a.metres > 30, b.at > a.at {
            let speed = (b.metres - a.metres) / (b.at - a.at)
            words.append(sport.isRide ? "\(WorkoutWords.one(speed * 3.6)) km/h" : "\(WorkoutWords.pace(1000 / speed)) /km")
        }
        if let bpm { words.append("\(Int(bpm.rounded())) bpm") }
        return (words.isEmpty ? nil : words.joined(separator: " · "), bpm)
    }

    static func time(_ date: Date, _ calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}
