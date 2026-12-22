import Foundation

// MARK: - The valley in figures, as the site sends them
//
//   GET api/native/wildmind/stats
//
// One document for a phone: how both people are, what they have left, how
// today is going, this life's counts and trends, and every life before it.
// The valley works all of it out; the site passes it through with the same
// field names and its own `state`, as it does Talk and Chronicle.
//
// What the valley does not know is null, and stays nil here: nothing on a
// page may draw a nought for it. A row that will not read is dropped and the
// rest kept.
//
// Foundation only: these and the words made from them (`WildmindLine.swift`)
// are compiled and run on Linux by `scripts/home-check.sh`.

/// A reading that may be missing. `null`, and anything that is not a number,
/// is nil and keeps its place in the run, so the days still line up.
struct WildmindReading: Decodable, Sendable, Equatable {
    let value: Double?

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        value = (try? c.decode(Double.self)).flatMap { $0.isFinite ? $0 : nil }
    }
}

extension KeyedDecodingContainer {
    func wmReadings(_ key: Key) -> [Double?] {
        ((try? decodeIfPresent([WildmindReading].self, forKey: key)) ?? []).map(\.value)
    }

    /// Words with something in them.
    func wmText(_ key: Key) -> String? {
        wmString(key).flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// The two people, by the ids the valley gives them.
enum WildmindWho {
    static let main = "main"
    static let companion = "companion"
}

struct WildmindDigest: Sendable, Equatable {
    var offline = false
    var valley: WildmindValley? = nil
    var life: Life? = nil
    var now: Now? = nil
    /// JKai, then Wren.
    var people: [Person] = []
    var trends: Trends? = nil
    /// Every life that counts, oldest first, this one last.
    var lives: [Past] = []
    /// How the ones before this ended, most often first.
    var causes: [Cause] = []
    var made: Made? = nil

    /// How this life stands.
    enum Run: String, Sendable, Equatable {
        case alive
        /// JKai has died and the valley runs on.
        case kin
        /// It has ended, and another starts by itself.
        case betweenLives = "between-lives"
        case over
        case unknown

        init(raw: String?) { self = raw.flatMap(Run.init(rawValue:)) ?? .unknown }

        var ended: Bool { self == .betweenLives || self == .over }
    }

    struct Life: Sendable, Equatable {
        /// Which life of the line: 28.
        var n: Int
        var days: Double
        var run: Run = .alive
        /// Halted or paused.
        var stopped = false
        /// The longest there has been.
        var record = false
        /// The longest before it.
        var best: Best? = nil
        /// Its place among the lives that count, and how many those are.
        var place: Int? = nil
        var of: Int? = nil
    }

    struct Best: Sendable, Equatable {
        var life: Int?
        var days: Double
    }

    struct Now: Sendable, Equatable {
        var season: String? = nil
        var weather: String? = nil
        var temperature: Double? = nil
        var night = false
    }

    struct Person: Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        var alive = true
        var died: Death? = nil
        /// "going to the Stone hearth": follows "is".
        var doing: String? = nil
        var asleep = false
        var mood: String? = nil
        var goal: String? = nil
        var vitals: [Vital] = []
        /// Out of 100, the valley's own measure of a life going well.
        var thriving: Double? = nil
        /// °C, as they feel it.
        var feels: Double? = nil
        var stores: [Store] = []
        var today: [Spent] = []
        var totals: [Total] = []

        func vital(_ key: String) -> Double? { vitals.first { $0.key == key }?.value }
        func store(_ key: String) -> Store? { stores.first { $0.key == key } }
    }

    struct Death: Sendable, Equatable {
        /// `died`, or `left` for one who left the valley for good.
        var how: String? = nil
        var day: Int? = nil
        /// Follows "died of": "the cold". Nil when the valley named no cause.
        var words: String? = nil

        var left: Bool { how == "left" }
    }

    /// Out of 100.
    struct Vital: Sendable, Equatable {
        var key: String
        var label: String
        var value: Double
    }

    enum Band: String, Sendable, Equatable { case tight, mid, easy }

    struct Store: Sendable, Equatable {
        /// food, water, fuel.
        var key: String
        var label: String
        /// "days", or "nights" for firewood.
        var unit: String
        /// At the rate they use it. Nil when that is not known.
        var left: Double? = nil
        var band: Band? = nil
        /// Always near, as a stream is: `left` is what is in hand, not a shortage.
        var flow = false
        var held: Double? = nil
        /// What is held: "portions of berries".
        var of: String? = nil
        /// The last fourteen days, oldest first.
        var recent: [Double?] = []
    }

    struct Spent: Sendable, Equatable {
        var key: String
        var label: String
        var minutes: Double
    }

    struct Total: Sendable, Equatable {
        var key: String
        var label: String
        var unit: String
        var n: Double
    }

    struct Trends: Sendable, Equatable {
        /// This whole life, thinned to at most sixty points.
        var life: Days
        /// The last thirty days, one by one.
        var recent: Days
        var list: [Trend]
    }

    /// The day each point of a trend stands for.
    struct Days: Sendable, Equatable {
        var from: Int?
        var to: Int?
        var days: [Double]
    }

    struct Trend: Sendable, Equatable, Identifiable {
        var key: String
        var label: String
        /// "out of 100", "days", "hours a day", or nothing.
        var unit: String
        /// body, stores, time, making.
        var group: String
        /// Decimal places worth showing.
        var places: Int
        var people: [Line]

        var id: String { key }
        func line(_ who: String) -> Line? { people.first { $0.id == who } }
    }

    struct Line: Sendable, Equatable {
        var id: String
        var life: [Double?]
        var recent: [Double?]
    }

    /// One life, whole.
    struct Past: Sendable, Equatable, Identifiable {
        var n: Int
        var days: Double
        var who: String? = nil
        var name: String? = nil
        var how: String? = nil
        var words: String? = nil
        var current = false

        var id: Int { n }
    }

    struct Cause: Sendable, Equatable {
        var words: String
        var n: Int
    }

    struct Made: Sendable, Equatable {
        var count: Int
        var newest: Newest?
    }

    struct Newest: Sendable, Equatable {
        var id: String
        var name: String
        var by: String?
        var day: Int?
    }

    func person(_ who: String) -> Person? { people.first { $0.id == who } }
}

// MARK: - Reading it

extension WildmindDigest: Decodable {
    private enum CodingKeys: String, CodingKey {
        case state, valley, life, now, people, trends, lives, causes, inventions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        offline = WildmindLane.isOffline(c.wmString(.state))
        valley = try? c.decodeIfPresent(WildmindValley.self, forKey: .valley)
        life = try? c.decodeIfPresent(Life.self, forKey: .life)
        now = try? c.decodeIfPresent(Now.self, forKey: .now)
        people = c.wmList(.people)
        trends = try? c.decodeIfPresent(Trends.self, forKey: .trends)
        lives = c.wmList(.lives)
        causes = c.wmList(.causes)
        made = try? c.decodeIfPresent(Made.self, forKey: .inventions)
    }
}

/// Something without which a row is nothing to show.
private func missing(_ decoder: Decoder, _ what: String) -> DecodingError {
    .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no \(what)"))
}

extension WildmindDigest.Life: Decodable {
    private enum CodingKeys: String, CodingKey { case n, days, state, stopped, record, best, place, of }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let n = c.wmInt(.n), let days = c.wmNumber(.days) else { throw missing(decoder, "life") }
        self.n = n
        self.days = max(0, days)
        run = .init(raw: c.wmString(.state))
        stopped = c.wmBool(.stopped) ?? false
        record = c.wmBool(.record) ?? false
        best = try? c.decodeIfPresent(WildmindDigest.Best.self, forKey: .best)
        place = c.wmInt(.place)
        of = c.wmInt(.of)
    }
}

extension WildmindDigest.Best: Decodable {
    private enum CodingKeys: String, CodingKey { case life, days }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let days = c.wmNumber(.days) else { throw missing(decoder, "days") }
        life = c.wmInt(.life)
        self.days = days
    }
}

extension WildmindDigest.Now: Decodable {
    private enum CodingKeys: String, CodingKey { case season, weather, temperature, night }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        season = c.wmText(.season)
        weather = c.wmText(.weather)
        temperature = c.wmNumber(.temperature)
        night = c.wmBool(.night) ?? false
    }
}

extension WildmindDigest.Person: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, name, alive, died, doing, mood, goal, vitals, thriving, feels, stores, today, totals
    }

    private enum DoingKeys: String, CodingKey { case says, asleep }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id) else { throw missing(decoder, "id") }
        self.id = id
        name = c.wmText(.name) ?? (id == WildmindWho.companion ? "Wren" : "JKai")
        alive = c.wmBool(.alive) ?? true
        died = try? c.decodeIfPresent(WildmindDigest.Death.self, forKey: .died)
        if let now = try? c.nestedContainer(keyedBy: DoingKeys.self, forKey: .doing) {
            doing = now.wmText(.says)
            asleep = now.wmBool(.asleep) ?? false
        }
        mood = c.wmText(.mood)
        goal = c.wmText(.goal)
        vitals = c.wmList(.vitals)
        thriving = c.wmNumber(.thriving)
        feels = c.wmNumber(.feels)
        stores = c.wmList(.stores)
        today = c.wmList(.today)
        totals = c.wmList(.totals)
    }
}

extension WildmindDigest.Death: Decodable {
    private enum CodingKeys: String, CodingKey { case how, day, words }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        how = c.wmText(.how)
        day = c.wmInt(.day)
        words = c.wmText(.words)
    }
}

extension WildmindDigest.Vital: Decodable {
    private enum CodingKeys: String, CodingKey { case key, label, value }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = c.wmText(.key), let value = c.wmNumber(.value) else { throw missing(decoder, "vital") }
        self.key = key
        label = c.wmText(.label) ?? key.uppercasedFirst
        self.value = min(100, max(0, value))
    }
}

extension WildmindDigest.Store: Decodable {
    private enum CodingKeys: String, CodingKey { case key, label, unit, left, band, flow, held, of, recent }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = c.wmText(.key) else { throw missing(decoder, "store") }
        self.key = key
        label = c.wmText(.label) ?? key.uppercasedFirst
        unit = c.wmText(.unit) ?? "days"
        left = c.wmNumber(.left).map { max(0, $0) }
        band = c.wmString(.band).flatMap(WildmindDigest.Band.init(rawValue:))
        flow = c.wmBool(.flow) ?? false
        held = c.wmNumber(.held)
        of = c.wmText(.of)
        recent = c.wmReadings(.recent)
    }
}

extension WildmindDigest.Spent: Decodable {
    private enum CodingKeys: String, CodingKey { case key, label, minutes }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = c.wmText(.key), let minutes = c.wmNumber(.minutes) else { throw missing(decoder, "minutes") }
        self.key = key
        label = c.wmText(.label) ?? key.uppercasedFirst
        self.minutes = max(0, minutes)
    }
}

extension WildmindDigest.Total: Decodable {
    private enum CodingKeys: String, CodingKey { case key, label, unit, n }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = c.wmText(.key), let n = c.wmNumber(.n) else { throw missing(decoder, "count") }
        self.key = key
        label = c.wmText(.label) ?? key.uppercasedFirst
        unit = c.wmString(.unit) ?? ""
        self.n = n
    }
}

extension WildmindDigest.Trends: Decodable {
    private enum CodingKeys: String, CodingKey { case life, recent, list }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        life = (try? c.decodeIfPresent(WildmindDigest.Days.self, forKey: .life)) ?? .init(from: nil, to: nil, days: [])
        recent = (try? c.decodeIfPresent(WildmindDigest.Days.self, forKey: .recent)) ?? .init(from: nil, to: nil, days: [])
        list = c.wmList(.list)
    }
}

extension WildmindDigest.Days: Decodable {
    private enum CodingKeys: String, CodingKey { case from, to, days }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = c.wmInt(.from)
        to = c.wmInt(.to)
        days = c.wmList(.days)
    }
}

extension WildmindDigest.Trend: Decodable {
    private enum CodingKeys: String, CodingKey { case key, label, unit, group, places, people }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = c.wmText(.key) else { throw missing(decoder, "trend") }
        self.key = key
        label = c.wmText(.label) ?? key.uppercasedFirst
        unit = c.wmString(.unit) ?? ""
        group = c.wmText(.group) ?? "body"
        places = min(2, max(0, c.wmInt(.places) ?? 0))
        people = c.wmList(.people)
    }
}

extension WildmindDigest.Line: Decodable {
    private enum CodingKeys: String, CodingKey { case id, life, recent }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id) else { throw missing(decoder, "id") }
        self.id = id
        life = c.wmReadings(.life)
        recent = c.wmReadings(.recent)
    }
}

extension WildmindDigest.Past: Decodable {
    private enum CodingKeys: String, CodingKey { case n, days, who, name, how, words, current }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let n = c.wmInt(.n), let days = c.wmNumber(.days) else { throw missing(decoder, "life") }
        self.n = n
        self.days = max(0, days)
        who = c.wmText(.who)
        name = c.wmText(.name)
        how = c.wmText(.how)
        words = c.wmText(.words)
        current = c.wmBool(.current) ?? false
    }
}

extension WildmindDigest.Cause: Decodable {
    private enum CodingKeys: String, CodingKey { case words, n }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let words = c.wmText(.words), let n = c.wmInt(.n) else { throw missing(decoder, "cause") }
        self.words = words
        self.n = n
    }
}

extension WildmindDigest.Made: Decodable {
    private enum CodingKeys: String, CodingKey { case count, newest }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        count = c.wmInt(.count) ?? 0
        newest = try? c.decodeIfPresent(WildmindDigest.Newest.self, forKey: .newest)
    }
}

extension WildmindDigest.Newest: Decodable {
    private enum CodingKeys: String, CodingKey { case id, name, by, day }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id), let name = c.wmText(.name) else { throw missing(decoder, "invention") }
        self.id = id
        self.name = name
        by = c.wmText(.by)
        day = c.wmInt(.day)
    }
}
