import Foundation

// The goals, already put into words by SR-Health (`goals/summary.ts` there):
// each one's poster, what could be raced today, what is within reach in a few
// weeks, and what can be aimed at. PURE, Foundation only.

/// What is being aimed at and the week there is to do it in. Sent back as it
/// is to set one.
struct GoalSpec: Codable, Hashable {
    var metric: String
    var metres: Double?
    var sport: String
    /// In the metric's own unit: seconds for a race, kg, hours, km a week.
    var target: Double
    /// "2027-03-14"
    var due: String
    /// Training days a week.
    var days: Int
    /// The long one's weekday, 0 is Monday.
    var long: Int
    /// The most minutes a week there is room for.
    var most: Int
    var ground: String
}

/// Where a goal has got to and where carrying on takes it.
struct GoalRoad: Decodable, Hashable {
    struct Point: Hashable {
        let day: Int
        let value: Double
        let low: Double
        let high: Double
    }

    let so: [Point]
    let ahead: [Point]
    let target: Double

    private enum CodingKeys: String, CodingKey { case so, ahead, target }

    init(so: [Point], ahead: [Point], target: Double) {
        self.so = so
        self.ahead = ahead
        self.target = target
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        so = try c.decode([Row].self, forKey: .so).compactMap(\.point)
        ahead = ((try? c.decode([Row].self, forKey: .ahead)) ?? []).compactMap(\.point)
        target = try c.decode(Double.self, forKey: .target)
    }

    /// ["2026-12-31", 2885] or ["2027-01-07", 2880, 2850, 2910].
    private struct Row: Decodable {
        let point: Point?

        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            let day = try c.decode(String.self), value = try c.decode(Double.self)
            let low = c.isAtEnd ? value : try c.decode(Double.self)
            let high = c.isAtEnd ? value : try c.decode(Double.self)
            point = ReadWords.Day(day).map { Point(day: $0.number, value: value, low: low, high: high) }
        }
    }
}

struct GoalCard: Decodable, Hashable {
    struct Last: Decodable, Hashable {
        let activityId: String
        let name: String
        let day: String
        let word: String
        let line: String
    }

    struct Fact: Decodable, Hashable {
        let value: String
        let note: String
    }

    /// Nil for one that is only being tried.
    let id: String?
    let name: String
    let ground: String
    let leads: Bool
    /// [["48:05", ""]], [["7", "h"], ["30", "m"]]
    let figure: [[String]]
    let word: String
    let line: String
    let due: String
    let dueWords: String
    let target: String
    let come: Double?
    let spec: GoalSpec
    @CoachList var facts: [Fact]
    @CoachPart var last: Last?
    @CoachPart var road: GoalRoad?

    var said: String { GoalWords.joined(figure) }
}

struct GoalRace: Decodable, Hashable {
    let name: String
    let figure: String
    let line: String
    let ready: Bool
}

struct GoalOffer: Decodable, Hashable {
    let name: String
    let figure: String
    let line: String
    let spec: GoalSpec
}

struct GoalOffers: Decodable, Hashable, Identifiable {
    let weeks: Int
    @CoachList var all: [GoalOffer]

    var id: Int { weeks }
}

/// Something that can be aimed at, and what its target can be.
struct GoalAim: Decodable, Hashable, Identifiable {
    let metric: String
    let metres: Double?
    let name: String
    let step: Double
    let min: Double
    let max: Double
    let now: Double?
    let nowWords: String?

    var id: String { "\(metric)-\(Int(metres ?? 0))" }
}

struct GoalsRead: Decodable, Hashable, ReadDated {
    struct Done: Decodable, Hashable {
        let id: String
        let name: String
    }

    let today: String
    let generatedAt: String
    @CoachList var goals: [GoalCard]
    @CoachList var done: [Done]
    @CoachList var races: [GoalRace]
    @CoachList var offers: [GoalOffers]
    @CoachList var aims: [GoalAim]
}

/// What a goal would come to, or why there isn't the time and what would do.
enum GoalTried: Decodable, Hashable {
    struct Refusal: Decodable, Hashable {
        let error: String
        let due: String?
        let dueWords: String?
        let target: Double?
        let targetWords: String?
    }

    case yes(GoalCard)
    case no(Refusal)

    private enum CodingKeys: String, CodingKey { case ok, card }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self = try c.decode(Bool.self, forKey: .ok) ? .yes(c.decode(GoalCard.self, forKey: .card)) : .no(Refusal(from: decoder))
    }
}
