import Foundation

// Chasing a best, from wherever somebody is on a segment. PURE: fixes go in, and
// which one it is and how far off the best come out. The Watch does the saying.
//
// The best is laid along the ground (`line`, from SR-Health's `segments/live`),
// so a hill that was slow last time is allowed to be slow this time. That is why
// it can say from halfway what the rest would have to be.

/// A stretch done before, with the best go at it laid along it.
struct LiveSegment: Codable, Equatable, Identifiable {
    struct Best: Codable, Equatable { let seconds: Double; let bpm: Double? }
    let id: Int
    let name: String
    let metres: Double
    let climbM: Double
    let efforts: Int
    let best: Best
    /// The middle of every go at it.
    let usual: Double
    /// Latitude, longitude, metres from its start, seconds into the best go.
    let line: [[Double]]

    /// "muntjac apricot verge": the dots are for reading, not for saying.
    var said: String { name.replacingOccurrences(of: ".", with: " ") }

    /// Seconds into the best go at this far along it.
    func bestAt(_ along: Double) -> Double {
        guard let i = line.firstIndex(where: { $0[2] >= along }) else { return best.seconds }
        guard i > 0 else { return line[0][3] }
        let a = line[i - 1], b = line[i]
        return a[3] + (b[3] - a[3]) * (b[2] > a[2] ? (along - a[2]) / (b[2] - a[2]) : 0)
    }

    /// How far along it the best go was after this many seconds.
    func bestPlace(at seconds: Double) -> Double {
        guard let i = line.firstIndex(where: { $0[3] >= seconds }) else { return metres }
        guard i > 0 else { return line[0][2] }
        let a = line[i - 1], b = line[i]
        return a[2] + (b[2] - a[2]) * (b[3] > a[3] ? (seconds - a[3]) / (b[3] - a[3]) : 0)
    }
}

struct LiveSegments: Codable, Equatable {
    let segments: [LiveSegment]

    /// Only whole ones: a point short of its four numbers would be read past its end.
    var sound: [LiveSegment] {
        segments.filter { $0.line.count > 1 && $0.line.allSatisfy { $0.count == 4 } && $0.best.seconds > 0 && $0.metres > 0 }
    }
}

/// A point on flat ground, in metres from wherever the first fix was.
struct Flat: Equatable, Codable {
    var x: Double
    var y: Double

    static func - (a: Flat, b: Flat) -> Flat { Flat(x: a.x - b.x, y: a.y - b.y) }
    var length: Double { (x * x + y * y).squareRoot() }
    /// Degrees from north, clockwise.
    var bearing: Double { let d = atan2(x, y) * 180 / .pi; return d < 0 ? d + 360 : d }

    /// How far apart two bearings are, −180 to 180. Right is over nought.
    static func turn(from a: Double, to b: Double) -> Double {
        let d = (b - a).truncatingRemainder(dividingBy: 360)
        return d > 180 ? d - 360 : d < -180 ? d + 360 : d
    }

    /// The nearest point on a stretch, as a share of it, and how far off that is.
    func onto(_ a: Flat, _ b: Flat) -> (share: Double, off: Double) {
        let ab = b - a, long = ab.x * ab.x + ab.y * ab.y
        let t = long > 0 ? max(0, min(1, ((x - a.x) * ab.x + (y - a.y) * ab.y) / long)) : 0
        return (t, (self - Flat(x: a.x + ab.x * t, y: a.y + ab.y * t)).length)
    }
}

struct FlatGround: Equatable, Codable {
    let lat: Double
    let lon: Double
    private var squash: Double { cos(lat * .pi / 180) }
    func flat(_ lat: Double, _ lon: Double) -> Flat { Flat(x: (lon - self.lon) * squash * 111_320, y: (lat - self.lat) * 111_320) }
}

struct SegmentChase: Equatable {
    /// What a best would take, from here.
    struct Standing: Equatable {
        enum Hope: Equatable { case on, near, hard, unlikely, gone }
        let segment: LiveSegment
        /// Metres to its start. Nil once on it.
        let ahead: Double?
        let left: Double
        /// Seconds behind the best at this spot, or ahead of it under nought.
        let gap: Double?
        /// How much quicker than now the rest has to be: 0.06 is 6%. Nil when
        /// there's nothing to go by yet, or no going quick enough.
        let quicker: Double?
        /// The pace the rest has to be done at, seconds a kilometre.
        let pace: Double?
        let hope: Hope
    }

    enum Event: Equatable {
        case began(LiveSegment)
        /// Seconds off the best. Under nought is a new one.
        case ended(LiveSegment, seconds: Double, off: Double)
    }

    private struct Run: Equatable { var along: Double; var began: Double; var lastOn: Double }
    private struct Laid: Equatable { let segment: LiveSegment; let points: [Flat]; let heading: Double }

    private(set) var ground: FlatGround?
    private var all: [Laid] = []
    private var runs: [Int: Run] = [:]
    private var done: [Int: Double] = [:]
    private var here: Flat?
    private var heading: Double?
    private var at: Double = 0
    /// Where they were asked for, to know when to ask again.
    private var asked: Flat?

    private static let near = 30.0, lost = 45.0

    var isEmpty: Bool { all.isEmpty }

    /// Ones already being run are kept as they are.
    mutating func take(_ segments: [LiveSegment], lat: Double, lon: Double) {
        let ground = self.ground ?? FlatGround(lat: lat, lon: lon)
        self.ground = ground
        asked = ground.flat(lat, lon)
        let going = all.filter { runs[$0.segment.id] != nil }, ids = Set(going.map(\.segment.id))
        all = going + segments.filter { !ids.contains($0.id) }.map { s in
            let points = s.line.map { ground.flat($0[0], $0[1]) }
            // The way it sets off, over its first forty metres or so.
            let on = points.first { ($0 - points[0]).length > 40 } ?? points[points.count - 1]
            return Laid(segment: s, points: points, heading: (on - points[0]).bearing)
        }
    }

    /// Far enough from where they were last asked for that there will be others.
    func wantsMore(lat: Double, lon: Double) -> Bool {
        guard let ground, let asked else { return true }
        return (ground.flat(lat, lon) - asked).length > 2_500
    }

    /// `at` is the clock on the wall, in seconds: a best isn't stopped for a pause.
    mutating func add(lat: Double, lon: Double, at: Double) -> [Event] {
        self.at = at
        guard let ground else { return [] }
        let p = ground.flat(lat, lon)
        if let here {
            let step = p - here
            guard step.length >= 4 else { return [] }
            heading = step.bearing
        }
        here = p
        var out: [Event] = []
        for laid in all {
            let id = laid.segment.id
            if var run = runs[id] {
                if let found = Self.place(p, on: laid, from: run.along) {
                    // Near the start isn't past it: the clock is from the line.
                    if run.along < 1, found < 1 { run.began = at }
                    run.along = max(run.along, found)
                    run.lastOn = at
                    runs[id] = run
                    if run.along >= laid.segment.metres - 12 {
                        // The last few metres, at the rate of the rest.
                        let s = laid.segment, was = s.bestAt(run.along), gone = at - run.began
                        let took = was > 0 ? gone * s.best.seconds / was : gone
                        runs[id] = nil
                        done[id] = at
                        out.append(.ended(laid.segment, seconds: took, off: took - laid.segment.best.seconds))
                    }
                } else if at - run.lastOn > 25 {
                    runs[id] = nil
                }
            } else if (p - laid.points[0]).length <= Self.near, let heading, abs(Flat.turn(from: heading, to: laid.heading)) <= 60, done[id].map({ at - $0 > 60 }) ?? true {
                runs[id] = Run(along: 0, began: at, lastOn: at)
                // They lie over one another. Only the one that will be shown is worth saying.
                if focus?.segment.id == id { out.append(.began(laid.segment)) }
            }
        }
        return out
    }

    /// Metres along it, near where it was. A path that crosses itself is the
    /// same place twice, so only the next stretch of it is looked at.
    private static func place(_ p: Flat, on laid: Laid, from: Double) -> Double? {
        let line = laid.segment.line
        var best: (along: Double, off: Double)?
        for i in 1..<line.count where line[i][2] >= from - 40 && line[i - 1][2] <= from + 200 {
            let hit = p.onto(laid.points[i - 1], laid.points[i])
            if best.map({ hit.off < $0.off }) ?? true { best = (line[i - 1][2] + (line[i][2] - line[i - 1][2]) * hit.share, hit.off) }
        }
        return best.flatMap { $0.off <= lost ? $0.along : nil }
    }

    /// Of those being run, the one begun first, then the longer. It stays the same one to its end.
    private var focus: Laid? {
        all.filter { runs[$0.segment.id] != nil }.min { a, b in
            let (one, two) = (runs[a.segment.id]!.began, runs[b.segment.id]!.began)
            return one == two ? a.segment.metres > b.segment.metres : one < two
        }
    }

    /// The nearest to come, in front and not behind.
    private var coming: (laid: Laid, away: Double)? {
        guard let here else { return nil }
        return all.compactMap { laid -> (laid: Laid, away: Double)? in
            let to = laid.points[0] - here
            guard runs[laid.segment.id] == nil, to.length <= 600, done[laid.segment.id] == nil else { return nil }
            if let heading, to.length > Self.near, abs(Flat.turn(from: heading, to: to.bearing)) > 80 { return nil }
            return (laid, to.length)
        }.min { $0.away < $1.away }
    }

    /// `speed` is metres a second just now.
    func standing(at now: Double, speed: Double?) -> Standing? {
        if let laid = focus, let run = runs[laid.segment.id] {
            let s = laid.segment, gone = now - run.began, was = s.bestAt(run.along)
            let left = max(0, s.metres - run.along), rest = s.best.seconds - was, have = s.best.seconds - gone
            guard have > 1, rest > 0 else {
                return Standing(segment: s, ahead: nil, left: left, gap: gone - was, quicker: nil, pace: nil, hope: have > 1 ? .on : .gone)
            }
            // Going as it has so far, the rest takes the best's own time for it,
            // stretched by as much. Over the first minute that's all noise.
            let quicker: Double? = gone >= 60 && was >= 30 ? gone / was * rest / have - 1 : speed.flatMap { $0 > 0.4 ? left / have / $0 - 1 : nil }
            return Standing(segment: s, ahead: nil, left: left, gap: gone - was, quicker: quicker, pace: left > 20 ? have / left * 1000 : nil, hope: Self.hope(quicker))
        }
        guard let next = coming else { return nil }
        let s = next.laid.segment, need = s.metres / s.best.seconds
        let quicker = speed.flatMap { $0 > 0.4 ? need / $0 - 1 : nil }
        return Standing(segment: s, ahead: next.away, left: s.metres, gap: nil, quicker: quicker, pace: 1000 / need, hope: Self.hope(quicker))
    }

    /// Rough, and only a word for the figure beside it.
    static func hope(_ quicker: Double?) -> Standing.Hope {
        guard let q = quicker else { return .near }
        return q <= 0.005 ? .on : q <= 0.05 ? .near : q <= 0.15 ? .hard : .unlikely
    }
}

extension SegmentChase.Standing {
    var word: String {
        switch hope {
        case .on: return ahead == nil ? "on for it" : "quick enough"
        case .near: return "close"
        case .hard: return "hard"
        case .unlikely: return "a long way off"
        case .gone: return "gone this time"
        }
    }

    /// "6% quicker"
    var ask: String? {
        guard let quicker, hope != .gone else { return nil }
        let share = Int((quicker * 100).rounded())
        return share > 0 ? "\(share)% quicker" : "hold this"
    }

    /// "+0:12", behind, or "−0:05".
    var gapWords: String? {
        gap.map { g in
            let s = g.rounded()
            return (s > 0 ? "+" : s < 0 ? "\u{2212}" : "") + WorkoutWords.clock(abs(s))
        }
    }

    /// How far along each has got, 0 to 1, a moment apart: this go and the best.
    var race: (you: Double, best: Double)? {
        guard let gap else { return nil }
        let along = segment.metres - left
        return (Self.share(along / segment.metres), Self.share(segment.bestPlace(at: segment.bestAt(along) + gap) / segment.metres))
    }

    /// Where `quicker` comes on a dial of four equal parts: on for it, close,
    /// hard, and a long way off.
    var dial: Double? {
        guard let quicker, hope != .gone else { return nil }
        let edges = [-0.10, 0.005, 0.05, 0.15, 0.30]
        let q = min(edges[4], max(edges[0], quicker)), i = min(3, edges.lastIndex { q >= $0 } ?? 0)
        return (Double(i) + (q - edges[i]) / (edges[i + 1] - edges[i])) / 4
    }

    private static func share(_ x: Double) -> Double { min(1, max(0, x)) }
}

extension SegmentChase.Event {
    /// What the coach says, and the poster it is on.
    var cue: WorkoutGuide.Cue {
        switch self {
        case .began(let s):
            return .init(kind: .chase, say: "You’re on \(s.said). Your best is \(WorkoutWords.spellPace(s.best.seconds)).", word: "Segment", line: "\(s.name) · best \(WorkoutWords.clock(s.best.seconds))")
        case .ended(let s, let seconds, let off):
            let by = WorkoutWords.counted(Int(abs(off).rounded()), "second")
            return abs(off) < 1 ? .init(kind: .chase, say: "That equals your best.", word: "Level", line: "\(s.name) · \(WorkoutWords.clock(seconds.rounded()))")
                : off < 0 ? .init(kind: .best, say: "That’s a new best on \(s.said), by \(by).", word: "New best", line: "\(s.name) · \(WorkoutWords.clock(seconds.rounded()))")
                : .init(kind: .chase, say: "\(by) off your best on \(s.said).", word: "+\(WorkoutWords.clock(off.rounded()))", line: "\(s.name) · \(WorkoutWords.clock(seconds.rounded()))")
        }
    }
}
