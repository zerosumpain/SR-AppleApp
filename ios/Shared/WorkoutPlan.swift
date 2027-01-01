import Foundation

// What a wrist can be asked to do today. Written by the coach in SR-Health
// (`src/lib/health/coach/wrist.ts` there), passed on by the site and the phone,
// and followed by the Watch. Nobody on the way decides anything: a page and a
// voice that disagreed about the same run would be worse than no voice.
//
// Foundation only, like the rest of this folder, so Linux tests it.

/// The day's sessions, in steps.
struct WristPlan: Codable, Hashable {
    struct Heart: Codable, Hashable {
        let rest: Double
        let max: Double
        /// The band the coach's own easy ones go by.
        let easy: [Double]?
    }

    let day: String
    /// The coach's word and line for the day, which still stand on a day off.
    let word: String
    let line: String
    /// The poster it's on: "orange", "petrol". The site's name for the colour.
    var ground: String?
    /// Told not to train. Nothing is offered, and the line is shown first.
    let stop: Bool
    let heart: Heart
    let sessions: [WristSession]

    func isFor(_ date: Date, calendar: Calendar = .current) -> Bool { day == WristPlan.day(of: date, calendar: calendar) }

    static func day(of date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

struct WristSession: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    /// What picks it out of a list: "Only 20 minutes". The title is what it is.
    var label: String?
    let sport: String
    let minutes: Double
    let km: Double?
    let how: String
    /// To be done before it is started.
    let first: String?
    let steps: [WristStep]
    let lifts: [String]

    var seconds: Double { steps.reduce(0) { $0 + $1.seconds } }
}

/// A stretch with one thing asked of it.
struct WristStep: Codable, Hashable {
    enum Kind: String, Codable { case warm, steady, work, ease, cool }

    let kind: Kind
    let seconds: Double
    /// Nil where nothing should be held to: between repeats the heart is still coming down.
    let bpm: [Double]?
    /// Seconds a kilometre, quicker first.
    let pace: [Double]?

    init(kind: Kind, seconds: Double, bpm: [Double]? = nil, pace: [Double]? = nil) {
        self.kind = kind
        self.seconds = seconds
        self.bpm = bpm
        self.pace = pace
    }

    /// A step kind a newer site invents is followed as plain time, not refused.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .steady
        seconds = try c.decode(Double.self, forKey: .seconds)
        bpm = Self.pair(try? c.decodeIfPresent([Double].self, forKey: .bpm))
        pace = Self.pair(try? c.decodeIfPresent([Double].self, forKey: .pace))
    }

    private static func pair(_ v: [Double]??) -> [Double]? {
        guard let v = v ?? nil, v.count == 2, v[0] > 0, v[0] <= v[1] else { return nil }
        return v
    }

    /// What it's held to, as a wrist shows it.
    var target: String? {
        if let b = bpm { return kind == .work ? "\(Int(b[0]))–\(Int(b[1])) bpm" : "under \(Int(b[1]))" }
        if let p = pace { return "\(WorkoutWords.pace(p[0]))–\(WorkoutWords.pace(p[1])) /km" }
        return nil
    }

    var name: String {
        switch kind {
        case .warm: return "Warm up"
        case .steady: return "Steady"
        case .work: return "Hard"
        case .ease: return "Easy"
        case .cool: return "Cool down"
        }
    }
}

/// What is being recorded. The raw value is the coach's own word for it.
enum WristSport: String, Codable, CaseIterable, Identifiable {
    case run, trailRun = "trail_run", walk, hike, ride, mtb, strength, hiit, row, elliptical, yoga, other

    var id: String { rawValue }

    /// `any` is a goal that doesn't mind, and a run is what the coach writes for it.
    init(coach: String) { self = WristSport(rawValue: coach) ?? .run }

    var name: String {
        switch self {
        case .run: return "Run"
        case .trailRun: return "Trail run"
        case .walk: return "Walk"
        case .hike: return "Hike"
        case .ride: return "Ride"
        case .mtb: return "Mountain bike"
        case .strength: return "Weights"
        case .hiit: return "Intervals class"
        case .row: return "Row"
        case .elliptical: return "Elliptical"
        case .yoga: return "Yoga"
        case .other: return "Something else"
        }
    }

    var symbol: String {
        switch self {
        case .run, .trailRun: return "figure.run"
        case .walk: return "figure.walk"
        case .hike: return "figure.hiking"
        case .ride, .mtb: return "figure.outdoor.cycle"
        case .strength: return "figure.strengthtraining.traditional"
        case .hiit: return "figure.highintensity.intervaltraining"
        case .row: return "figure.rower"
        case .elliptical: return "figure.elliptical"
        case .yoga: return "figure.yoga"
        case .other: return "figure.mixed.cardio"
        }
    }

    var isRide: Bool { self == .ride || self == .mtb }
    var isRun: Bool { self == .run || self == .trailRun }
    var onFoot: Bool { isRun || self == .walk || self == .hike }
    /// Goes somewhere, so a distance, a pace and a route mean something.
    var travels: Bool { onFoot || isRide }
    /// Can be done on a machine, so it has to be asked which.
    var canBeIndoors: Bool { self == .run || self == .walk || self == .ride }
    var alwaysIndoors: Bool { !travels }
}

/// What was picked on the wrist, kept beside the recording so a restart of the
/// app in the middle of a run picks the same thing up.
struct WorkoutChoice: Codable, Equatable {
    var sport: WristSport
    var indoors: Bool
    var title: String
    var steps: [WristStep]
    var lifts: [String] = []
    var heartMax: Double?

    static func planned(_ s: WristSession, heart: WristPlan.Heart, indoors: Bool) -> WorkoutChoice {
        let sport = WristSport(coach: s.sport)
        return WorkoutChoice(sport: sport, indoors: indoors || sport.alwaysIndoors, title: s.title, steps: s.steps, lifts: s.lifts, heartMax: heart.max)
    }

    /// An outing nobody planned. A time makes it one step; kept easy, it is held
    /// to the coach's own easy band, and with no time the step has no end.
    static func free(_ sport: WristSport, indoors: Bool, minutes: Double?, easy: Bool, heart: WristPlan.Heart?) -> WorkoutChoice {
        let band = easy ? heart?.easy.flatMap { $0.count == 2 ? $0 : nil } : nil
        let steps = minutes != nil || band != nil ? [WristStep(kind: .steady, seconds: minutes.map { $0 * 60 } ?? .greatestFiniteMagnitude, bpm: band)] : []
        return WorkoutChoice(sport: sport, indoors: indoors || sport.alwaysIndoors, title: sport.name, steps: steps, heartMax: heart?.max)
    }
}
