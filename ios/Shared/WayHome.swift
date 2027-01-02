import Foundation

// Back the way you came. PURE: the track so far becomes a path to follow the
// other way, and each fix says how far is left, which way, and when to turn.
//
// It needs no map and no signal, which is where it's wanted: in a wood. So it
// only ever follows ground already walked on, and never cuts across to save any.

struct WayHome: Codable, Equatable {
    struct Turn: Equatable { let metres: Double; let degrees: Double }

    struct Reading: Equatable {
        /// Metres still to walk, along the path.
        let left: Double
        /// Degrees from north to go in now.
        let bearing: Double
        /// Metres off the path. Worth saying only when `astray`.
        let off: Double
        let astray: Bool
        let turn: Turn?
        /// Straight there, over whatever is between.
        let straight: Double
        let home: Bool
    }

    enum Event: Equatable { case turn(Turn), astray, back, home }

    let ground: FlatGround
    /// From where it was asked for to where the outing began.
    let path: [Flat]
    private let along: [Double]
    private(set) var at: Double = 0
    private(set) var here: Flat
    private(set) var arrived = false
    private var offSince: Int = 0
    private var saidAstray = false
    private var saidTurn: Double = -1000

    private static let lost = 35.0

    /// Nil with too little of a track to follow.
    init?(track: [(lat: Double, lon: Double)]) {
        guard let last = track.last, track.count > 2 else { return nil }
        let ground = FlatGround(lat: last.lat, lon: last.lon)
        let path = Self.trodden(track.reversed().map { ground.flat($0.lat, $0.lon) })
        guard path.count > 1 else { return nil }
        self.ground = ground
        self.path = path
        here = path[0]
        var run = [0.0]
        for (a, b) in zip(path, path.dropFirst()) { run.append(run[run.count - 1] + (b - a).length) }
        along = run
    }

    var length: Double { along[along.count - 1] }

    /// Without the loops: where the track comes back to a spot it had been at,
    /// what was in between is left out. That's still ground walked on.
    static func trodden(_ all: [Flat]) -> [Flat] {
        var thin: [Flat] = []
        for p in all where thin.last.map({ (p - $0).length >= 10 }) ?? true { thin.append(p) }
        // Where it began is kept whatever it was near.
        if let end = all.last, let last = thin.last, last != end { thin.append(end) }
        var out: [Flat] = [], i = 0
        while i < thin.count {
            out.append(thin[i])
            // The furthest on that is this same spot, past the next few, which always are.
            var j = thin.count - 1
            while j > i + 3, (thin[j] - thin[i]).length > 12 { j -= 1 }
            i = j > i + 3 ? j : i + 1
        }
        return out
    }

    mutating func add(lat: Double, lon: Double) -> [Event] {
        guard !arrived else { return [] }
        let p = ground.flat(lat, lon)
        here = p
        var out: [Event] = []
        // Near where it was first. Lost, or after a short cut of their own, anywhere.
        let hit = place(p, from: at - 60, to: at + 250).flatMap { $0.off <= Self.lost ? $0 : nil } ?? place(p, from: 0, to: length)
        if let hit, hit.off <= Self.lost {
            at = hit.along
            offSince = 0
            if saidAstray { saidAstray = false; out.append(.back) }
        } else {
            offSince += 1
            // Once could be the trees.
            if offSince >= 3, !saidAstray { saidAstray = true; out.append(.astray) }
        }
        if length - at < 25, (p - path[path.count - 1]).length < 30 {
            arrived = true
            return [.home]
        }
        if !saidAstray, let turn, turn.metres < 35, at + turn.metres - saidTurn > 30 {
            saidTurn = at + turn.metres
            out.append(.turn(turn))
        }
        return out
    }

    private func place(_ p: Flat, from: Double, to: Double) -> (along: Double, off: Double)? {
        var best: (along: Double, off: Double)?
        for i in 1..<path.count where along[i] >= from && along[i - 1] <= to {
            let hit = p.onto(path[i - 1], path[i])
            if best.map({ hit.off < $0.off }) ?? true { best = (along[i - 1] + (along[i] - along[i - 1]) * hit.share, hit.off) }
        }
        return best
    }

    /// The point this far along it.
    func point(_ d: Double) -> Flat {
        guard let i = along.firstIndex(where: { $0 >= d }), i > 0 else { return d <= 0 ? path[0] : path[path.count - 1] }
        let a = path[i - 1], b = path[i], t = along[i] > along[i - 1] ? (d - along[i - 1]) / (along[i] - along[i - 1]) : 0
        return Flat(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    /// The next real corner, within a hundred and fifty metres. Measured over
    /// twenty either side of it, so a wobble in the GPS isn't one.
    var turn: Turn? {
        var d = at + 8, found: Turn?
        while d < min(length - 20, at + 150) {
            let here = point(d), degrees = Flat.turn(from: (here - point(max(0, d - 20))).bearing, to: (point(d + 20) - here).bearing)
            if abs(degrees) >= 50 {
                // The middle of the bend is where it's sharpest.
                if found.map({ abs(degrees) > abs($0.degrees) }) ?? true { found = Turn(metres: d - at, degrees: degrees) }
            } else if found != nil { break }
            d += 5
        }
        return found
    }

    var reading: Reading {
        let off = (here - point(at)).length, end = path[path.count - 1]
        // Off it, the way is back to it. On it, a little ahead.
        let to = off > Self.lost ? point(at) : point(min(length, at + 20))
        let way = to - here
        return Reading(left: length - at, bearing: way.length > 1 ? way.bearing : (end - here).bearing, off: off, astray: off > Self.lost,
                       turn: turn, straight: (end - here).length, home: arrived)
    }

    /// The path still to come, for drawing.
    var ahead: [Flat] { [point(at)] + path.indices.filter { along[$0] > at }.map { path[$0] } }
    var behind: [Flat] { path.indices.filter { along[$0] <= at }.map { path[$0] } + [point(at)] }
}

extension WayHome {
    /// "340 m", "1.24 km"
    static func words(_ metres: Double) -> String { metres < 995 ? "\(Int((metres / 10).rounded()) * 10) m" : "\(WorkoutWords.km(metres)) km" }
    static func spell(_ metres: Double) -> String {
        metres < 995 ? "\(Int((metres / 10).rounded()) * 10) metres" : String(format: "%.1f kilometres", metres / 1000)
    }
}

extension WayHome.Turn {
    /// "Left", "Sharp right"
    var word: String { (abs(degrees) > 150 ? "Turn round" : (abs(degrees) > 110 ? "Sharp " : "") + (degrees > 0 ? "right" : "left")).capitalizedFirst }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension WayHome.Event {
    var cue: WorkoutGuide.Cue {
        switch self {
        case .turn(let t):
            let near = max(10, Int((t.metres / 10).rounded()) * 10)
            return .init(kind: .way, say: abs(t.degrees) > 150 ? "Turn round." : "\(t.word) in \(near) metres.", word: t.word, line: "in \(near) m")
        case .astray: return .init(kind: .astray, say: "You’re off the way you came. Follow the arrow back to it.", word: "Off the path", line: "Follow the arrow")
        case .back: return .init(kind: .way, say: "You’re back on it.", word: "Back on it", line: "Carry on")
        case .home: return .init(kind: .good, say: "You’re back where you started.", word: "Back", line: "Where you started")
        }
    }
}
