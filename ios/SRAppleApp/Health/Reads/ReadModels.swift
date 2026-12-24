import Foundation

// What the health pages behind the front one are drawn from, as SR-Health
// sends it (`src/lib/health/reads/contract.ts` there, passed on unread by the
// site's `/api/native/health/…`).
//
// The words are the site's, by the code that owns the numbers: this app cannot
// know that a falling resting heart rate is good and a falling HRV is not. What
// comes besides is arrays to draw, and enough to write the value a finger lands
// on (`ReadFormat`).
//
// Tolerant, as the trails models are: each part may be missing, null or a shape
// this build has not met, and then the page does without that part. Foundation
// only, so the Linux harness runs its tests (`scripts/home-check.sh`).

private extension KeyedDecodingContainer {
    /// An array that may be absent, null or malformed: all three are empty.
    func list<T: Decodable>(_ key: Key) -> [T] { (try? decodeIfPresent([T].self, forKey: key)) ?? [] }
    /// An optional that may be the wrong type as well.
    func maybe<T: Decodable>(_ key: Key) -> T? { try? decodeIfPresent(T.self, forKey: key) }
    func text(_ key: Key) -> String { (maybe(key) as String?) ?? "" }
    func number(_ key: Key) -> Double { (maybe(key) as Double?) ?? 0 }
    func count(_ key: Key) -> Int { (maybe(key) as Int?) ?? 0 }
}

/// Part of a sentence, and how strongly it is said.
struct ReadRun: Decodable, Hashable {
    let text: String
    let weight: String

    var run: LineSentence.Run {
        switch weight {
        case "strong": return .init(text, .strong)
        case "good": return .init(text, .good)
        case "bad": return .init(text, .bad)
        default: return .init(text)
        }
    }
}

extension LineSentence {
    init(_ read: [ReadRun]) { self.init(runs: read.map(\.run)) }
}

/// How a value is written. One this build has not heard of prints the number.
enum ReadFormat: String, Hashable {
    case percent, ms, bpm, hours, minutes, clock, steps, strain, breaths, vo2, km, pace, speed, duration, degrees, metres, count
    case number
}

extension ReadFormat: Decodable {
    init(from decoder: Decoder) throws {
        self = ReadFormat(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .number
    }
}

/// Good news, something to keep an eye on, bad news, or none of them.
enum ReadTone: String, Hashable {
    case good, watch, bad
    /// "none" to the site; `.none` here would read as no value at all.
    case plain = "none"

    var tone: HomeInsight.Tone {
        switch self {
        case .good: return .good
        case .watch: return .warn
        case .bad: return .bad
        case .plain: return .plain
        }
    }
}

extension ReadTone: Decodable {
    init(from decoder: Decoder) throws {
        self = ReadTone(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .plain
    }
}

/// One stop on a page's line, already worded.
struct ReadStop: Decodable, Hashable, Identifiable {
    struct Trend: Decodable, Hashable {
        let kind: String
        let values: [Double]
    }

    let key: String
    let title: String
    let detail: String?
    let figure: String?
    let tone: ReadTone
    let trend: Trend?

    var id: String { key }

    var line: LineTrend? {
        guard let trend else { return nil }
        let drawn: LineTrend = trend.kind == "bars" ? .bars(trend.values) : .days(trend.values)
        return drawn.drawable ? drawn : nil
    }

    /// "The last seven days, 53%. Level with the four weeks before"
    var spoken: String { ReadWords.spoken(title, figure, detail) }

    private enum CodingKeys: String, CodingKey { case key, title, detail, figure, tone, trend }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        title = try c.decode(String.self, forKey: .title)
        detail = c.maybe(.detail)
        figure = c.maybe(.figure)
        tone = c.maybe(.tone) ?? .plain
        trend = c.maybe(.trend)
    }

    init(key: String, title: String, detail: String? = nil, figure: String? = nil, tone: ReadTone = .plain, trend: Trend? = nil) {
        self.key = key
        self.title = title
        self.detail = detail
        self.figure = figure
        self.tone = tone
        self.trend = trend
    }
}

/// One value a month, oldest first; `days` is how many readings are behind it.
struct ReadMonth: Decodable, Hashable, Identifiable {
    /// "2026-12"
    let month: String
    let value: Double?
    let days: Int

    var id: String { month }
}

/// Something that goes with something else, day by day. A description, never a
/// cause.
struct ReadLink: Decodable, Hashable, Identifiable {
    struct Third: Decodable, Hashable {
        let label: String
        let value: Double
        let figure: String
        let days: Int
    }

    struct Axis: Decodable, Hashable {
        let label: String
        let format: ReadFormat
    }

    enum Strength: String { case strong, clear, slight }

    let key: String
    let title: String
    let detail: String
    let figure: String
    let tone: ReadTone
    let strength: Strength
    /// The two rise together.
    let rises: Bool
    /// The measure about the other half, where it has a page.
    let opens: String?
    /// How many it was tried on, and what each of them was: "days", "walks".
    let days: Int
    let each: String
    let thirds: [Third]
    /// A dot for each: the other measure, then this one against your normal then.
    let points: [[Double]]
    let x: Axis
    let y: Axis
    let words: [String]

    var id: String { key }
    var spoken: String { ReadWords.spoken(title, figure, detail) }

    private enum CodingKeys: String, CodingKey {
        case key, title, detail, figure, tone, strength, rises, opens, days, each, thirds, points, x, y, words
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        title = try c.decode(String.self, forKey: .title)
        detail = c.text(.detail)
        figure = c.text(.figure)
        tone = c.maybe(.tone) ?? .plain
        strength = (c.maybe(.strength) as String?).flatMap(Strength.init) ?? .slight
        rises = c.maybe(.rises) ?? true
        opens = c.maybe(.opens)
        days = c.count(.days)
        each = c.maybe(.each) ?? "days"
        thirds = c.list(.thirds)
        points = (c.list(.points) as [[Double]]).filter { $0.count == 2 }
        x = c.maybe(.x) ?? Axis(label: "", format: .number)
        y = c.maybe(.y) ?? Axis(label: "", format: .number)
        words = c.list(.words)
    }
}

extension ReadLink {
    /// What the figures of its thirds are held against. A day is held against
    /// the days around it; an outing says its own way ("your normal for the
    /// distance").
    var against: String {
        each == "days" || y.label.isEmpty ? "Each figure is against your own normal around that day, so a good season and a poor one do not hide it."
            : "Each figure is \(y.label.lowercasedFirst)."
    }
}

/// Where something is heading, and how far out this has been before.
struct ReadAhead: Decodable, Hashable {
    struct Point: Decodable, Hashable {
        let date: String
        let value: Double
        let low: Double
        let high: Double
    }

    /// Now, then the week ending one, two, three and four weeks from now.
    let points: [Point]
    let stops: [ReadStop]
    let record: String
    let method: String

    private enum CodingKeys: String, CodingKey { case points, stops, record, method }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        points = c.list(.points)
        stops = c.list(.stops)
        record = c.text(.record)
        method = c.text(.method)
    }
}

// MARK: - One measure

/// `GET api/native/health/measures/<key>`: recovery, HRV, resting heart rate,
/// sleep, strain, steps, breathing rate or VO₂max, for as long as there is.
struct MeasureRead: Decodable, Equatable {
    struct Days: Decodable, Equatable {
        /// "2025-12-26", the first of them.
        let from: String
        /// One a day; nil where there is no reading.
        let values: [Double?]
        /// The days behind each day, averaged: `over` of them.
        let mean: [Double?]
        /// A week, or four of them for a slow measure.
        let over: Int
        /// Your normal range as it stood.
        let low: [Double?]
        let high: [Double?]

        private enum CodingKeys: String, CodingKey { case from, values, mean, over, low, high }

        /// Beside the days, or not at all: a short array would be drawn on the
        /// wrong ones.
        private static func beside(_ days: [Double?], _ other: [Double?]) -> [Double?] {
            other.count == days.count ? other : days.map { _ in nil }
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let days: [Double?] = c.list(.values)
            from = c.text(.from)
            values = days
            mean = Self.beside(days, c.list(.mean))
            over = c.maybe(.over) ?? 7
            low = Self.beside(days, c.list(.low))
            high = Self.beside(days, c.list(.high))
        }
    }

    struct Weekday: Decodable, Hashable, Identifiable {
        let day: String
        let value: Double
        var id: String { day }
    }

    struct About: Decodable, Hashable {
        let what: String
        let moves: String
        let source: String
    }

    let key: String
    let generatedAt: String
    let label: String
    let format: ReadFormat
    /// Nil when neither way is the good one.
    let higherIsBetter: Bool?
    /// A total has a floor, so its axis starts there. An average has none.
    let fromZero: Bool
    let lead: [ReadRun]
    let days: Days
    let normal: String?
    let lately: [ReadStop]
    let months: [ReadMonth]
    let weekdays: [Weekday]
    let long: [ReadStop]
    let links: [ReadLink]
    let unlinked: String?
    let ahead: ReadAhead?
    let aheadShort: String?
    let about: About?

    private enum CodingKeys: String, CodingKey {
        case key, generatedAt, label, format, higherIsBetter, fromZero, lead, days, normal, lately, months, weekdays, long
        case links, unlinked, ahead, aheadShort, about
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        label = try c.decode(String.self, forKey: .label)
        days = try c.decode(Days.self, forKey: .days)
        generatedAt = c.text(.generatedAt)
        format = c.maybe(.format) ?? .number
        higherIsBetter = c.maybe(.higherIsBetter)
        fromZero = c.maybe(.fromZero) ?? false
        lead = c.list(.lead)
        normal = c.maybe(.normal)
        lately = c.list(.lately)
        months = c.list(.months)
        weekdays = c.list(.weekdays)
        long = c.list(.long)
        links = c.list(.links)
        unlinked = c.maybe(.unlinked)
        ahead = c.maybe(.ahead)
        aheadShort = c.maybe(.aheadShort)
        about = c.maybe(.about)
    }
}

/// `GET api/native/health/measures`: every measure at a glance, and the web of
/// what goes with what.
struct MeasuresRead: Decodable, Equatable {
    struct Ahead: Decodable, Hashable {
        let figure: String
        let detail: String
        let values: [Double]
    }

    struct Measure: Decodable, Hashable, Identifiable {
        let key: String
        let label: String
        let figure: String?
        let detail: String?
        let tone: ReadTone
        let trend: [Double]
        let ahead: Ahead?

        var id: String { key }

        private enum CodingKeys: String, CodingKey { case key, label, figure, detail, tone, trend, ahead }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            label = try c.decode(String.self, forKey: .label)
            figure = c.maybe(.figure)
            detail = c.maybe(.detail)
            tone = c.maybe(.tone) ?? .plain
            trend = c.list(.trend)
            ahead = c.maybe(.ahead)
        }
    }

    struct Node: Decodable, Hashable, Identifiable {
        let key: String
        let label: String
        let opens: String?
        var id: String { key }
    }

    struct Edge: Decodable, Hashable, Identifiable {
        let from: String
        /// The one it is about, whose page writes it up under `link`.
        let to: String
        let link: String?
        let strength: String
        let rises: Bool
        let detail: String
        let figure: String
        var id: String { "\(from)|\(to)" }
    }

    let generatedAt: String
    let lead: [ReadRun]
    let measures: [Measure]
    /// Everything with a link, in the order to draw them round.
    let nodes: [Node]
    let links: [Edge]
    /// How many pairs were tried.
    let tried: Int

    private enum CodingKeys: String, CodingKey { case generatedAt, lead, measures, nodes, links, tried }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = c.text(.generatedAt)
        lead = c.list(.lead)
        measures = c.list(.measures)
        let nodes: [Node] = c.list(.nodes)
        self.nodes = nodes
        // An edge to nowhere has nowhere to be drawn.
        let known = Set(nodes.map(\.key))
        links = (c.list(.links) as [Edge]).filter { known.contains($0.from) && known.contains($0.to) }
        tried = c.count(.tried)
    }
}

// MARK: - The year's training

/// `GET api/native/health/training`
struct TrainingRead: Decodable, Equatable {
    struct Ahead: Decodable, Hashable {
        let value: Double
        let low: Double
        let high: Double
        let detail: String
    }

    struct Year: Decodable, Equatable {
        let label: String
        let lastLabel: String
        /// Kilometres by the end of each day of this year, up to today.
        let days: [Double]
        /// And of the whole of last year.
        let last: [Double]
        let figure: String
        let against: String?
        let ahead: Ahead?

        private enum CodingKeys: String, CodingKey { case label, lastLabel, days, last, figure, against, ahead }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            label = c.text(.label)
            lastLabel = c.text(.lastLabel)
            days = c.list(.days)
            last = c.list(.last)
            figure = c.text(.figure)
            against = c.maybe(.against)
            ahead = c.maybe(.ahead)
        }
    }

    struct Sport: Decodable, Hashable, Identifiable {
        let sport: String
        let label: String
        let outings: Int
        let figure: String
        let detail: String
        /// This one's part of the year's moving time.
        let share: Double
        /// Twelve months of its hours, oldest first.
        let trend: [Double]

        var id: String { sport }
    }

    let generatedAt: String
    let lead: [ReadRun]
    let year: Year
    let lately: [ReadStop]
    let months: [ReadMonth]
    let long: [ReadStop]
    let sports: [Sport]
    let links: [ReadLink]
    let unlinked: String?
    let ahead: [ReadStop]

    private enum CodingKeys: String, CodingKey { case generatedAt, lead, year, lately, months, long, sports, links, unlinked, ahead }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = try c.decode(Year.self, forKey: .year)
        generatedAt = c.text(.generatedAt)
        lead = c.list(.lead)
        lately = c.list(.lately)
        months = c.list(.months)
        long = c.list(.long)
        sports = c.list(.sports)
        links = c.list(.links)
        unlinked = c.maybe(.unlinked)
        ahead = c.list(.ahead)
    }
}

// MARK: - One outing beside the outings like it

/// `GET api/native/health/activities/<id>/beside`
struct OutingRead: Decodable, Equatable {
    struct Place: Decodable, Hashable, Identifiable {
        let key: String
        let title: String
        let figure: String
        let detail: String
        let tone: ReadTone
        /// How far along the others it comes, 0 to 1; half of them either side
        /// of the middle.
        let place: Double
        let low: String
        let high: String
        let middle: String

        var id: String { key }
        var spoken: String { ReadWords.spoken(title, figure, detail) }
    }

    struct Other: Decodable, Hashable, Identifiable {
        let id: String
        let name: String
        let day: String
        let value: Double
        let figure: String
        let me: Bool
    }

    struct Like: Decodable, Equatable {
        let title: String
        let format: ReadFormat
        /// Lower is quicker: a pace.
        let lowerIsBetter: Bool
        let outings: [Other]
    }

    struct Worth: Decodable, Hashable {
        let title: String
        let figure: String
    }

    let generatedAt: String
    let lead: [ReadRun]?
    let against: String?
    let places: [Place]
    let like: Like?
    let body: [ReadStop]
    let worth: [Worth]

    private enum CodingKeys: String, CodingKey { case generatedAt, lead, against, places, like, body, worth }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = c.text(.generatedAt)
        lead = c.maybe(.lead)
        against = c.maybe(.against)
        places = c.list(.places)
        like = c.maybe(.like)
        body = c.list(.body)
        worth = c.list(.worth)
    }
}

// MARK: - Segments

/// `GET api/native/health/segments/overview`
struct SegmentsRead: Decodable, Equatable {
    struct Forms: Decodable, Hashable {
        let improving: Int
        let holding: Int
        let slipping: Int
        let noRead: Int
        let total: Int
    }

    let generatedAt: String
    let lead: [ReadRun]
    let forms: Forms?
    /// Personal bests set in each of the last twelve months.
    let bests: [ReadMonth]
    let lately: [ReadStop]
    let long: [ReadStop]

    private enum CodingKeys: String, CodingKey { case generatedAt, lead, forms, bests, lately, long }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = c.text(.generatedAt)
        lead = c.list(.lead)
        forms = c.maybe(.forms)
        bests = c.list(.bests)
        lately = c.list(.lately)
        long = c.list(.long)
    }
}

/// `GET api/native/health/segments/<id>/trend`
struct SegmentRead: Decodable, Equatable {
    struct Year: Decodable, Hashable, Identifiable {
        let year: String
        let best: Double
        let middle: Double
        let efforts: Int
        var id: String { year }
    }

    struct Next: Decodable, Hashable {
        /// Seconds.
        let value: Double
        let low: Double
        let high: Double
        let detail: String
        let record: String
    }

    /// One of them: the quickest of an outing.
    struct Go: Decodable, Hashable {
        /// The outing's.
        let id: String
        /// "2026-12-23", as it was lived.
        let day: String
        let seconds: Double
    }

    let generatedAt: String
    let lead: [ReadRun]
    /// Every one there has been, oldest first, in the segment's own sport.
    let goes: [Go]
    let lately: [ReadStop]
    let years: [Year]
    let long: [ReadStop]
    let links: [ReadLink]
    let unlinked: String?
    let next: Next?
    let nextShort: String?

    private enum CodingKeys: String, CodingKey { case generatedAt, lead, goes, lately, years, long, links, unlinked, next, nextShort }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = c.text(.generatedAt)
        lead = c.list(.lead)
        goes = c.list(.goes)
        lately = c.list(.lately)
        years = c.list(.years)
        long = c.list(.long)
        links = c.list(.links)
        unlinked = c.maybe(.unlinked)
        next = c.maybe(.next)
        nextShort = c.maybe(.nextShort)
    }
}

// MARK: - When they were worked out

/// Every one of them says when, so that one kept overnight can say so too.
protocol ReadDated { var generatedAt: String { get } }

extension MeasureRead: ReadDated {}
extension MeasuresRead: ReadDated {}
extension TrainingRead: ReadDated {}
extension OutingRead: ReadDated {}
extension SegmentsRead: ReadDated {}
extension SegmentRead: ReadDated {}

// MARK: - Where they come from

/// The paths of the reads, beside `TrailPath`.
enum ReadPath {
    static let measures = "api/native/health/measures"
    static let training = "api/native/health/training"
    static let segments = "api/native/health/segments/overview"

    static func measure(_ key: String) -> String { "\(measures)/\(key)" }
    static func segment(_ id: Int) -> String { "api/native/health/segments/\(id)/trend" }
}
