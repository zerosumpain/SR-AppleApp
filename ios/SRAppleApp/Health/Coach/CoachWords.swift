import Foundation

// What the coach's and the goals' pages work out for themselves: which colour a
// tone is, what there is to tap, a target in words while it is being chosen,
// and where a goal's line goes. Everything else is the site's. PURE.

enum CoachPath {
    static let coach = "api/native/health/coach"
    static let log = "api/native/health/coach/log"
    static let profile = "api/native/health/coach/profile"
    static let goals = "api/native/health/goals"
    static let tryGoal = "api/native/health/goals/try"

    static func goal(_ id: String) -> String { "\(goals)/\(id)" }
}

enum CoachWords {
    struct Choice: Hashable, Identifiable {
        let id: String
        let label: String
    }

    static let places: [Choice] = [
        .init(id: "foot", label: "Foot"), .init(id: "ankle", label: "Ankle"), .init(id: "calf", label: "Calf"),
        .init(id: "knee", label: "Knee"), .init(id: "thigh", label: "Thigh"), .init(id: "hip", label: "Hip"),
        .init(id: "back", label: "Back"), .init(id: "shoulder", label: "Shoulder"), .init(id: "other", label: "Elsewhere"),
    ]
    static let ills: [Choice] = [
        .init(id: "no", label: "No"), .init(id: "head", label: "A cold in the head"), .init(id: "body", label: "Fever, chest or aching"),
    ]
    static let kits: [Choice] = [
        .init(id: "none", label: "Nothing"), .init(id: "bands", label: "Bands"), .init(id: "dumbbells", label: "Dumbbells"), .init(id: "gym", label: "A gym"),
    ]
    /// A phrase as it goes in the middle of a sentence: "I" and names keep
    /// their capital.
    static func within(_ text: String) -> String {
        text.hasPrefix("Romanian") ? text : text.prefix(1).lowercased() + text.dropFirst()
    }

    /// What a weights routine can be done with.
    static let heavy: Set<String> = ["gym", "dumbbells"]
    /// The most strength days the site takes.
    static let mostStrengthDays = 4

    /// The site's name for a poster's colour, as this app paints it. One it has
    /// not heard of is cream.
    static func poster(_ ground: String) -> SRPoster {
        switch ground {
        case "ink": return .ink
        case "orange": return .orange
        case "petrol": return .petrol
        case "pale": return .pale
        case "olive": return .olive
        case "sky": return .sky
        default: return .cream
        }
    }

    static let grounds: [Choice] = [
        .init(id: "orange", label: "Orange"), .init(id: "petrol", label: "Petrol"), .init(id: "olive", label: "Olive"), .init(id: "pale", label: "Pale blue"),
        .init(id: "sky", label: "Night blue"), .init(id: "cream", label: "Cream"), .init(id: "ink", label: "Ink"),
    ]

    /// The colour a verdict is said on.
    static func ground(_ tone: CoachTone) -> String {
        switch tone {
        case .stern: return "orange"
        case .firm: return "pale"
        case .good: return "olive"
        }
    }

    static func strength(_ card: CoachCard) -> String {
        switch card.strength {
        case "strong": return "Strong evidence"
        case "thin": return "Thin evidence"
        default: return "Fair evidence"
        }
    }

    /// What the week's day is, beside its name. Nothing for one that is only ahead.
    static func state(_ day: CoachWeekDay) -> String? {
        switch day.state {
        case "done": return "Done"
        case "missed": return "Missed"
        case "today": return "Today"
        default: return nil
        }
    }

    /// "93%"
    static func share(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    static func build(_ b: CoachHistory.Build) -> String {
        "\(b.weeks) \(b.weeks == 1 ? "week" : "weeks"), \(HomeBriefing.grouped(Int(b.km.rounded()))) km\(b.going ? ", and still going" : "")"
    }

    static func questions(_ brief: CoachBrief) -> [String] {
        [brief.call.kind == "stop" ? "My coach has told me to stop. What should I ask the doctor?"
            : "Why has my coach got me down for \(brief.call.word.lowercased()) today?",
         "Look at my last month as my coach. What\u{2019}s holding me back?",
         "I\u{2019}m away for a week with no kit. How should I change my training?"]
    }

    /// One answer changed. No pain has no place, and nobody limps from it.
    static func answered(_ log: CoachLog, _ change: (inout CoachLog) -> Void) -> CoachLog {
        var next = log
        change(&next)
        if (next.pain ?? 0) == 0 {
            next.place = nil
            next.limp = false
        }
        return next
    }

    static func flipped<T: Equatable>(_ all: [T], _ one: T) -> [T] {
        all.contains(one) ? all.filter { $0 != one } : all + [one]
    }

    /// The numbers of a scale, five or six to a row so each is wide enough to hit.
    static func rows(_ range: ClosedRange<Int>) -> [[Int]] {
        let all = Array(range), wide = all.count <= 6 ? all.count : (all.count + 1) / 2
        return stride(from: 0, to: all.count, by: wide).map { Array(all[$0..<min($0 + wide, all.count)]) }
    }
}

extension SRPoster {
    /// The site's darkest blue: its deep petrol, a little over half way from ink.
    static let sky = SRPoster(ground: 0x0D2B2C, dark: true, mark: 0xE98639, onMark: 0x1A1008,
        two: 0x7DB8C2, three: 0xEDE4D4, line: 0xE98639)

    /// Words set on it, whatever look the rest of the app is in: these posters
    /// are the same in all of them.
    var words: UInt32 { dark ? 0xF4EEE4 : 0x1A1008 }
    /// The same, said more quietly.
    var quiet: UInt32 { SRRGB.mix(words, ground, dark ? 0.78 : 0.86) }
}

enum GoalWords {
    /// [["7", "h"], ["30", "m"]] is "7h 30m"; [["68", "bpm"]] is "68 bpm".
    static func joined(_ pieces: [[String]]) -> String {
        pieces.map { piece in
            let figure = piece.first ?? "", unit = piece.count > 1 ? piece[1] : ""
            return unit.isEmpty ? figure : ["%", "h"].contains(unit) || (unit == "m" && pieces.count > 1) ? figure + unit : "\(figure) \(unit)"
        }.joined(separator: " ")
    }

    /// A target while it is being chosen, as the site will write it.
    static func say(_ metric: String, _ value: Double) -> String {
        switch metric {
        case "race": return ReadWords.duration(value)
        case "weight": return String(format: "%.1f kg", value)
        case "bodyfat": return String(format: "%.1f%%", value)
        case "vo2max": return String(format: "%.1f", value)
        case "km": return ReadWords.figure(value, .km)
        case "climb": return ReadWords.figure(value, .metres)
        case "rhr": return ReadWords.figure(value, .bpm)
        case "hrv": return ReadWords.figure(value, .ms)
        case "recovery": return ReadWords.figure(value, .percent)
        case "bed": return ReadWords.clock(value)
        case "steps": return ReadWords.figure(value, .steps)
        case "sleep": return ReadWords.figure(value, .hours)
        case "minutes", "daylight": return ReadWords.figure(value, .minutes)
        default: return ReadWords.figure(value, .number)
        }
    }

    /// Where the slider runs: a good way either side of today, inside what the
    /// site takes. The buttons go as far as that does.
    static func reach(_ aim: GoalAim) -> ClosedRange<Double> {
        guard let now = aim.now, aim.max > aim.min else { return aim.min...max(aim.max, aim.min + aim.step) }
        let either = aim.metric == "bed" ? 2.5 : max(abs(now) * (aim.metric == "race" || aim.metric == "vo2max" ? 0.25 : 0.4), aim.step * 10)
        let low = max(aim.min, snapped(now - either, aim)), high = min(aim.max, snapped(now + either, aim))
        return low < high ? low...high : aim.min...aim.max
    }

    /// To the nearest press of the buttons, and never past what is taken.
    static func snapped(_ value: Double, _ aim: GoalAim) -> Double {
        min(aim.max, max(aim.min, (value / aim.step).rounded() * aim.step))
    }

    /// A first target to look at: a little better than now.
    static func first(_ aim: GoalAim) -> Double {
        guard let now = aim.now else { return snapped((aim.min + aim.max) / 2, aim) }
        let lower = ["race", "weight", "bodyfat", "rhr", "bed"].contains(aim.metric)
        let by = aim.metric == "bed" ? 0.5 : max(aim.step, abs(now) * (aim.metric == "race" || aim.metric == "vo2max" ? 0.02 : 0.05))
        return snapped(now + (lower ? -by : by), aim)
    }

    /// Eight weeks off, the site's own middle distance.
    static func start(_ aim: GoalAim, today: String) -> GoalSpec {
        let day = ReadWords.Day(today).map { ReadWords.Day(number: $0.number + 56) }
        let runs = ["race", "vo2max", "km"].contains(aim.metric)
        return GoalSpec(metric: aim.metric, metres: aim.metres, sport: runs ? "run" : "any", target: first(aim), due: day.map(iso) ?? today,
                        days: 4, long: 6, most: 300, ground: ground(aim.metric))
    }

    static func iso(_ day: ReadWords.Day) -> String { String(format: "%04d-%02d-%02d", day.year, day.month, day.day) }

    static func ground(_ metric: String) -> String {
        switch metric {
        case "vo2max", "hrv": return "petrol"
        case "weight", "bodyfat": return "pale"
        case "km", "minutes", "climb": return "olive"
        case "rhr": return "ink"
        case "sleep", "bed": return "sky"
        case "daylight": return "cream"
        default: return "orange"
        }
    }

    /// Whether the days there are to train in mean anything to it.
    static func trained(_ metric: String) -> Bool { ["race", "vo2max", "km", "minutes", "climb", "weight", "rhr", "hrv"].contains(metric) }
}

/// A goal's line, placed: 0 to 1 across, and 0 to 1 down.
struct GoalRoadChart: Equatable {
    struct Spot: Equatable {
        let x: Double
        let y: Double
    }

    let so: [Spot]
    let ahead: [Spot]
    /// Round the outside of where it could land: along the top, back along the foot.
    let band: [Spot]
    let target: Double
    /// Where today is.
    let now: Double

    /// Nil with nothing to draw a line through.
    init?(_ road: GoalRoad) {
        guard road.so.count > 1, let first = road.so.first?.day, let today = road.so.last else { return nil }
        let end = max(road.ahead.last?.day ?? today.day, today.day), wide = Double(max(1, end - first))
        let values = road.so.map(\.value) + road.ahead.flatMap { [$0.low, $0.high, $0.value] } + [road.target]
        guard let low = values.min(), let high = values.max(), values.allSatisfy(\.isFinite) else { return nil }
        let tall = max(high - low, 1e-6), room = 0.08
        func spot(_ day: Int, _ value: Double) -> Spot {
            Spot(x: Double(day - first) / wide, y: room + (1 - 2 * room) * (high - value) / tall)
        }
        so = road.so.map { spot($0.day, $0.value) }
        ahead = road.ahead.isEmpty ? [] : [spot(today.day, today.value)] + road.ahead.filter { $0.day > today.day }.map { spot($0.day, $0.value) }
        let later = road.ahead.filter { $0.day >= today.day }
        band = later.isEmpty ? [] : later.map { spot($0.day, $0.high) } + later.reversed().map { spot($0.day, $0.low) }
        target = spot(first, road.target).y
        now = spot(today.day, today.value).x
    }
}
