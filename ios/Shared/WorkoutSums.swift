import Foundation

// The small sums a recording needs that Apple's sensors don't do. PURE.

/// How fast, over the last half a minute of ground covered. The Watch adds to a
/// distance every few seconds and not every second, so it is measured between
/// the times it was added to: to now would be slower every second until the next.
struct PaceWindow: Codable, Equatable {
    private struct Mark: Codable, Equatable { let at: Double; let metres: Double }
    private var marks: [Mark] = []
    private var now: Double = 0
    var window: Double = 30

    init(window: Double = 30) { self.window = window }

    mutating func add(at: Double, metres: Double) {
        now = at
        if let last = marks.last, at <= last.at || metres == last.metres { return }
        marks.append(Mark(at: at, metres: metres))
        // One from before the window is kept, so it always spans the whole of it.
        while marks.count > 2, marks[1].at <= at - window { marks.removeFirst() }
    }

    /// A stop breaks it: the gap is not slow running.
    mutating func clear() { marks.removeAll() }

    /// Metres a second, or nil until there is enough to say.
    var speed: Double? {
        guard let a = marks.first, let b = marks.last, b.at - a.at >= window / 3 else { return nil }
        // Nothing added for this long is standing still.
        guard now - b.at < 15 else { return 0 }
        return max(0, b.metres - a.metres) / (b.at - a.at)
    }

    /// Seconds a kilometre. Nil standing still: that is no pace at all.
    var pace: Double? { speed.flatMap { $0 > 0.4 ? 1000 / $0 : nil } }
}

/// Climb from the barometer. It wanders by a metre or so sat on a table, and
/// counting that would give a flat run a hill.
struct ClimbCounter: Codable, Equatable {
    private(set) var up: Double = 0
    private var from: Double?
    private static let step = 1.5

    mutating func add(_ height: Double) {
        guard let from else { self.from = height; return }
        if height - from >= Self.step { up += height - from; self.from = height }
        else if height < from - Self.step { self.from = height }
    }
    /// The height is counted from wherever the sensor was last started.
    mutating func restart() { from = nil }
}

/// Seconds in each of five zones, cut where the site's own are (`hr-zones.ts`).
struct ZoneClock: Codable, Equatable {
    static let bounds: [Double] = [0.5, 0.6, 0.7, 0.8, 0.9]
    static let names = ["Very easy", "Easy", "Steady", "Hard", "Flat out"]
    private(set) var seconds: [Double] = [0, 0, 0, 0, 0]

    /// 0 to 4, or nil under half of the most.
    static func zone(_ bpm: Double, max: Double) -> Int? {
        guard max > 0 else { return nil }
        return bounds.lastIndex { bpm / max >= $0 }
    }

    mutating func add(_ dt: Double, bpm: Double?, max: Double) {
        // A long gap is the Watch having lost the pulse, and nobody knows what it did.
        guard dt > 0, dt < 15, let bpm, let z = Self.zone(bpm, max: max) else { return }
        seconds[z] += dt
    }

    var total: Double { seconds.reduce(0, +) }
}

/// Each kilometre, or each five on a bike.
struct SplitBook: Codable, Equatable {
    struct Split: Codable, Equatable, Identifiable { let n: Int; let seconds: Double; let bpm: Double?; var id: Int { n } }
    let every: Double
    private(set) var splits: [Split] = []
    private var began: Double = 0
    private var beats: Double = 0
    private var beatSeconds: Double = 0

    init(every: Double) { self.every = every }

    /// The split just finished, if one was. `at` is moving time, so a stop isn't in it.
    mutating func add(at: Double, dt: Double, metres: Double, bpm: Double?) -> Split? {
        if let bpm, dt > 0, dt < 15 { beats += bpm * dt; beatSeconds += dt }
        let n = Int(metres / every)
        guard n > splits.count else { return nil }
        // Two at once only after a gap in the distance, where the time between is shared.
        let each = (at - began) / Double(n - splits.count)
        let mean = beatSeconds > 0 ? beats / beatSeconds : nil
        while splits.count < n { splits.append(Split(n: splits.count + 1, seconds: each, bpm: mean)) }
        (began, beats, beatSeconds) = (at, 0, 0)
        return splits.last
    }
}
