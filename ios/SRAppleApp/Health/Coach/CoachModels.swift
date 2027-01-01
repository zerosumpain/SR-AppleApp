import Foundation

// The coach's answer, as SR-Health sends it (`src/lib/health/coach/contract.ts`
// there, passed on unread by the site's `/api/native/health/coach`).
//
// Every rule, sentence and study is the site's. What to do about a sore knee is
// not something two programs should each have an opinion on, so the app draws
// what it is told, sends back what was tapped, and draws the answer to that.
//
// Tolerant, as the other reads are: a part that is missing or has changed shape
// is left out and the rest of the page stands. Foundation only, so the Linux
// harness runs its tests (`scripts/home-check.sh`).

/// A list that may be absent, null, or hold something this build cannot read:
/// what can be read is kept.
@propertyWrapper
struct CoachList<Item: Decodable & Hashable>: Decodable, Hashable {
    var wrappedValue: [Item]

    init(wrappedValue: [Item]) { self.wrappedValue = wrappedValue }

    init(from decoder: Decoder) throws {
        wrappedValue = ((try? [CoachKept<Item>](from: decoder)) ?? []).compactMap(\.item)
    }
}

/// One of a list, or nothing where it could not be read.
private struct CoachKept<Item: Decodable>: Decodable {
    let item: Item?

    init(from decoder: Decoder) throws { item = try? Item(from: decoder) }
}

/// A part that may be absent, null or another shape by now.
@propertyWrapper
struct CoachPart<Item: Decodable & Hashable>: Decodable, Hashable {
    var wrappedValue: Item?

    init(wrappedValue: Item?) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws { wrappedValue = try? Item(from: decoder) }
}

extension KeyedDecodingContainer {
    func decode<Item>(_ type: CoachList<Item>.Type, forKey key: Key) throws -> CoachList<Item> {
        (try? decodeIfPresent(type, forKey: key)) ?? CoachList(wrappedValue: [])
    }

    func decode<Item>(_ type: CoachPart<Item>.Type, forKey key: Key) throws -> CoachPart<Item> {
        (try? decodeIfPresent(type, forKey: key)) ?? CoachPart(wrappedValue: nil)
    }
}

/// How a thing is said. `stern` is kept for what somebody chose and shouldn't
/// do again.
enum CoachTone: String, Hashable, Decodable {
    case good, firm, stern

    init(from decoder: Decoder) throws {
        self = CoachTone(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .good
    }
}

struct CoachFact: Decodable, Hashable {
    let label: String
    let value: String
}

struct CoachReason: Decodable, Hashable {
    let text: String
    let evidence: String?
}

/// One published study, in plain words, with who was in it and why to doubt it.
struct CoachCard: Decodable, Hashable, Identifiable {
    let id: String
    let title: String
    /// "strong", "fair" or "thin".
    let strength: String
    let source: String
    let who: String
    let means: String
    let careful: String
    let url: String
}

struct CoachCall: Decodable, Hashable {
    /// "stop", "rest", "train", "strength" or "done".
    let kind: String
    let ground: String
    /// A word or two, set as big as it goes.
    let word: String
    let line: String
    @CoachList var figures: [CoachFact]
}

/// Another way of doing today.
struct CoachOption: Decodable, Hashable, Identifiable {
    let id: String
    let label: String
    let line: String
    let evidence: String?
    @CoachList var figures: [CoachFact]
}

struct CoachLift: Decodable, Hashable {
    let name: String
    let sets: String
    let how: String
}

struct CoachStrength: Decodable, Hashable {
    let title: String
    let minutes: Int
    let how: String
    @CoachList var lifts: [CoachLift]
}

/// A lift as it is to be done this time.
struct CoachWay: Decodable, Hashable {
    let id: String
    let name: String
    let sets: String
    let how: String
    let reps: Int
    /// Nil until there is a weight to go on.
    let kg: Double?
    /// The weight is for each hand.
    let each: Bool
    let step: Double
    let rest: String
    let last: String?
    let next: String
}

/// One of the routine's, with another that does the same job where there is one.
struct CoachWeightLift: Decodable, Hashable, Identifiable {
    let way: CoachWay
    let swap: CoachWay?

    var id: String { way.id }

    private enum Key: String, CodingKey { case swap }

    init(from decoder: Decoder) throws {
        way = try CoachWay(from: decoder)
        swap = try? decoder.container(keyedBy: Key.self).decodeIfPresent(CoachWay.self, forKey: .swap)
    }

    func shown(swapped: Bool) -> CoachWay { swapped ? swap ?? way : way }
    func other(than shown: CoachWay) -> String? { swap.map { shown.id == way.id ? $0.name : way.name } }
}

struct CoachWeightSession: Decodable, Hashable {
    let title: String
    let minutes: Int
    let how: String
    @CoachList var lifts: [CoachWeightLift]
}

/// The weights routine. Always worked out, and only in the week once `on`.
struct CoachWeights: Decodable, Hashable {
    struct Progress: Decodable, Hashable {
        let name: String
        let from: String
        let to: String
        let change: String
    }

    let on: Bool
    /// The gym, in its owner's words.
    let place: String?
    let day: String?
    /// "Today", "Thursday", or why not.
    let when: String
    let session: CoachWeightSession
    @CoachList var why: [CoachReason]
    @CoachList var progress: [Progress]

    private enum CodingKeys: String, CodingKey {
        case on, day, when, session, why, progress
        case place = "where"
    }
}

/// What was done of one lift, as it is being put in.
struct CoachWeightEntry: Hashable {
    /// The kilos as typed, in whatever way this phone writes a half.
    var text: String
    var reps: Int
    /// How many more there were, 3 being three or more.
    var left: Int?

    static let tank: [CoachWords.Choice] = [.init(id: "0", label: "None left"), .init(id: "1", label: "1 left"), .init(id: "2", label: "2 left"), .init(id: "3", label: "3 or more")]

    init(_ way: CoachWay) {
        text = way.kg.map(Self.plain) ?? ""
        reps = way.reps
    }

    var kg: Double? { Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 && $0 <= 400 ? ($0 * 4).rounded() / 4 : nil } }

    mutating func bump(_ by: Double, least: Double) { text = Self.plain(min(400, max(least, (kg ?? 0) + by))) }

    /// Nothing until it has been said how many were left: the weight and the
    /// count are filled in to start with, so on their own they say nothing.
    func lifted(_ id: String) -> CoachLifted? {
        guard let kg, kg > 0, let left else { return nil }
        return CoachLifted(id: id, kg: kg, reps: reps, left: left)
    }

    /// A few either side of what was asked for.
    static func counts(_ reps: Int) -> ClosedRange<Int> { let low = max(1, reps - 5); return low...(low + 9) }
    static func plain(_ kg: Double) -> String { kg == kg.rounded() ? String(Int(kg)) : String(format: "%g", kg) }
    static func kilos(_ kg: Double) -> String { "\(plain(kg)) kg" }
}

struct CoachLifted: Codable, Hashable {
    let id: String
    let kg: Double
    let reps: Int
    let left: Int
}

struct CoachWeekDay: Decodable, Hashable, Identifiable {
    let day: String
    let name: String
    let what: String
    /// "done", "missed", "today", "ahead" or "rest".
    let state: String
    let strength: Bool

    var id: String { day }
}

/// One outing against the session it was for.
struct CoachOuting: Decodable, Hashable, Identifiable {
    let activityId: String
    let name: String
    let day: String
    let asked: String?
    let did: String
    let word: String
    let tone: CoachTone
    let line: String
    let evidence: String?

    var id: String { activityId }
}

/// The training so far against what the target asks.
struct CoachTrack: Decodable, Hashable {
    let goalId: String
    let goal: String
    let now: String
    let target: String
    let heading: String?
    let share: Double?
    let word: String
    let tone: CoachTone
    let line: String
    let evidence: String?
}

/// A day the plan moved, before and after.
struct CoachChange: Decodable, Hashable {
    let day: String
    let was: String
    let now: String
    let why: String
    let evidence: String?
}

/// The first thing to be said about what was done.
struct CoachHeadline: Decodable, Hashable {
    let word: String
    let tone: CoachTone
    let line: String
    let evidence: String?
    let about: String
}

struct CoachVerdict: Decodable, Hashable {
    @CoachPart var headline: CoachHeadline?
    @CoachPart var track: CoachTrack?
    @CoachList var outings: [CoachOuting]
    @CoachList var changes: [CoachChange]
}

/// Every run there has been, summed up.
struct CoachHistory: Decodable, Hashable {
    struct Build: Decodable, Hashable {
        let label: String
        let weeks: Int
        let km: Double
        let going: Bool
    }

    let title: String
    @CoachList var figures: [CoachFact]
    @CoachList var points: [CoachReason]
    @CoachList var builds: [Build]
}

struct CoachFinding: Decodable, Hashable, Identifiable {
    let id: String
    let title: String
    let value: String
    let line: String
    /// "good", "warn" or "plain".
    let tone: String
    let evidence: String?
}

struct CoachReview: Decodable, Hashable {
    struct Focus: Decodable, Hashable {
        let title: String
        let line: String
        let evidence: String?
    }

    let span: String
    let focus: Focus
    @CoachList var findings: [CoachFinding]
}

struct CoachAsk: Decodable, Hashable {
    let id: String
    let line: String
    let activityId: String?
}

struct CoachBrief: Decodable, Hashable {
    let day: String
    let checked: Bool
    let goal: String?
    let call: CoachCall
    let verdict: CoachVerdict
    let advice: String
    @CoachList var reasons: [CoachReason]
    @CoachList var options: [CoachOption]
    @CoachList var watch: [String]
    @CoachList var week: [CoachWeekDay]
    @CoachList var asks: [CoachAsk]
    @CoachPart var strength: CoachStrength?
    @CoachPart var weights: CoachWeights?
    @CoachPart var history: CoachHistory?
    @CoachPart var review: CoachReview?
    /// Today in steps, for the Watch. Passed on as it comes.
    @CoachPart var wrist: WristPlan?
}

/// What was said about a morning. Sent whole each time; the site keeps what an
/// answer leaves out.
struct CoachLog: Codable, Hashable {
    var kind: String
    var activityId: String?
    /// 1 to 5, 5 is best.
    var energy: Int?
    var legs: Int?
    /// 0 to 10.
    var pain: Int?
    var place: String?
    var limp: Bool?
    var ill: String?
    var flag: Bool?
    var effort: Int?
    var minutes: Int?
    var lifts: [CoachLifted]?

    static let morning = CoachLog(kind: "morning")
}

struct CoachProfile: Codable, Hashable {
    var kit = "none"
    /// Weekdays for strength, 0 is Monday. Empty leaves it to the coach.
    var strengthDays: [Int] = []
    /// Places to leave out of strength work.
    var avoid: [String] = []
    /// A doctor has said to take care.
    var careful = false
    /// The day a doctor last said training was fine again.
    var cleared: String?
    /// A weights routine has been asked for.
    var weights = false
    var gym: String?
}

struct CoachRead: Decodable, Hashable, ReadDated {
    let brief: CoachBrief
    let generatedAt: String
    /// The check-ins could not be read, so this is off the readings alone.
    let blind: Bool
    @CoachPart var profile: CoachProfile?
    /// What has been said today.
    @CoachList var today: [CoachLog]
    /// By id. A write is answered without them, so the page's own are kept.
    @CoachPart var evidence: [String: CoachCard]?

    func card(_ id: String?) -> CoachCard? { id.flatMap { evidence?[$0] } }

    func with(_ profile: CoachProfile) -> CoachRead {
        var read = self
        read.profile = profile
        return read
    }

    func keeping(_ cards: [String: CoachCard]?) -> CoachRead {
        guard evidence?.isEmpty ?? true else { return self }
        var read = self
        read.evidence = cards
        return read
    }
}
