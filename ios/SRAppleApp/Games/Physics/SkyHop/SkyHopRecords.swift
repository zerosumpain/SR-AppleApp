import Foundation

enum SkyHopMode: String, Codable, CaseIterable, Identifiable {
    /// The same sky for everyone, new each day.
    case today
    /// A new sky every time.
    case endless

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Today\u{2019}s climb"
        case .endless: return "Endless"
        }
    }

    var line: String {
        switch self {
        case .today: return "The same sky for everyone, all day. A new one tomorrow."
        case .endless: return "A new sky every time you play."
        }
    }

    var icon: String {
        switch self {
        case .today: return "calendar"
        case .endless: return "infinity"
        }
    }
}

enum SkyHopSteering: String, Codable, CaseIterable, Identifiable {
    case tilt, touch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tilt: return "Tilt"
        case .touch: return "Buttons"
        }
    }

    var icon: String {
        switch self {
        case .tilt: return "iphone.gen3.radiowaves.left.and.right"
        case .touch: return "hand.tap.fill"
        }
    }
}

/// The day's sky. A day is a day in London, wherever the phone is, so the
/// whole family changes over at the same moment.
enum SkyHopDaily {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London") ?? TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    /// "2026-12-27".
    static func key(for date: Date) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }

    /// The day's seed: FNV-1a over the key. Changing this changes everyone's
    /// sky, and two versions of the app would then disagree on the same day.
    static func seed(for key: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in "sky-hop:\(key)".utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}

/// The best of a day, or of every endless climb.
struct SkyHopBest: Codable, Equatable {
    var score = 0
    /// The highest climbed, in metres: not always the climb with the best score.
    var metres = 0
    var climbs = 0
}

/// How a climb went.
struct SkyHopResult: Equatable {
    let mode: SkyHopMode
    /// The London day of a `today` climb; nil for endless.
    let day: String?
    let score: Int
    let metres: Int
    let stars: Int
    /// A cloud ended it, rather than a fall.
    let zapped: Bool
    /// The best score in this mode, this climb included.
    let best: Int
    let newBest: Bool
}

/// Everything Sky Hop keeps on this phone.
struct SkyHopRecords: Codable, Equatable {
    var endless = SkyHopBest()
    /// By London day. Only the latest `daysKept`.
    var days: [String: SkyHopBest] = [:]
    var climbs = 0
    var stars = 0
    var mode: SkyHopMode = .today
    var steering: SkyHopSteering = .tilt

    static let daysKept = 30

    init() {}

    /// Lenient: a field added in a later version leaves the rest readable.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        endless = (try? c.decodeIfPresent(SkyHopBest.self, forKey: .endless)) ?? SkyHopBest()
        days = (try? c.decodeIfPresent([String: SkyHopBest].self, forKey: .days)) ?? [:]
        climbs = (try? c.decodeIfPresent(Int.self, forKey: .climbs)) ?? 0
        stars = (try? c.decodeIfPresent(Int.self, forKey: .stars)) ?? 0
        mode = (try? c.decodeIfPresent(SkyHopMode.self, forKey: .mode)) ?? .today
        steering = (try? c.decodeIfPresent(SkyHopSteering.self, forKey: .steering)) ?? .tilt
    }

    func best(_ mode: SkyHopMode, day: String) -> SkyHopBest {
        switch mode {
        case .today: return days[day] ?? SkyHopBest()
        case .endless: return endless
        }
    }

    /// The height to draw the best line at; nil before there is one.
    func marker(_ mode: SkyHopMode, day: String) -> Int? {
        let metres = best(mode, day: day).metres
        return metres > 0 ? metres : nil
    }

    /// A finished climb. Files it and says how it went.
    mutating func record(mode: SkyHopMode, day: String, score: Int, metres: Int, stars taken: Int,
                         zapped: Bool) -> SkyHopResult {
        var entry = best(mode, day: day)
        let newBest = score > entry.score
        entry.climbs += 1
        entry.score = max(entry.score, score)
        entry.metres = max(entry.metres, metres)
        switch mode {
        case .today:
            days[day] = entry
            // The keys are dates written year first, so they sort as dates.
            for old in days.keys.sorted().dropLast(Self.daysKept) { days[old] = nil }
        case .endless:
            endless = entry
        }
        climbs += 1
        stars += taken
        return SkyHopResult(mode: mode, day: mode == .today ? day : nil, score: score, metres: metres,
                            stars: taken, zapped: zapped, best: entry.score, newBest: newBest)
    }
}

/// Where the records live: one small JSON value in UserDefaults.
struct SkyHopRecordStore {
    var defaults: UserDefaults = .standard

    static let key = "sky-hop.records.v1"

    func load() -> SkyHopRecords {
        guard let data = defaults.data(forKey: Self.key),
              let records = try? JSONDecoder().decode(SkyHopRecords.self, from: data) else { return SkyHopRecords() }
        return records
    }

    func save(_ records: SkyHopRecords) {
        if let data = try? JSONEncoder().encode(records) { defaults.set(data, forKey: Self.key) }
    }
}
