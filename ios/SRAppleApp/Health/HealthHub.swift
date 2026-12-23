import Foundation
import Combine

// MARK: - /health's summary intelligence
//
// The digest SR-Health writes for the phone (`GET /api/health/hub`, passed
// through by SR-Main at `/api/native/health/hub`). Every number AND every
// sentence is decided there, by the code that owns them — the phone renders and
// never re-derives. It cannot know that a falling RHR is good and a falling HRV
// is not, and it should not try.
//
// Every section can be missing on its own: one service failing on the server
// costs its own section, as it does on the page.

enum HubTone: String, Decodable {
    case good, watch, bad, none

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = HubTone(rawValue: raw) ?? .none
    }
}

struct HubDigest: Decodable {
    struct Readiness: Decodable, Hashable {
        struct Factor: Decodable, Hashable, Identifiable {
            let key: String
            let label: String
            let score: Double
            let weight: Double
            var id: String { key }
        }
        let score: Double
        let label: String
        let recommendation: String
        let factors: [Factor]
    }

    struct Instrument: Decodable, Hashable, Identifiable {
        let key: String
        let label: String
        let window: String
        let display: String
        let unit: String?
        let tone: HubTone
        let reading: String
        let meaning: String
        var id: String { key }
    }

    struct Move: Decodable, Hashable, Identifiable {
        let rank: Int
        let title: String
        let buys: String
        let costs: String
        let leverage: String
        var id: Int { rank }
    }

    struct Tripwire: Decodable, Hashable, Identifiable {
        let key: String
        let state: String
        let signal: String
        let window: String
        let trigger: String
        let now: String
        let meaning: String
        var id: String { key }

        var tripped: Bool { state == "tripped" }
        var close: Bool { state == "close" }
        /// The ones that need a look.
        var live: Bool { tripped || close }
    }

    struct Segments: Decodable, Hashable {
        struct Gettable: Decodable, Hashable, Identifiable {
            let name: String
            let gapPct: Double
            let detail: String?
            /// Its number, for its page. Servers before 2026-12-23 do not send it.
            let segment: Int?
            var id: String { name }

            private enum CodingKeys: String, CodingKey { case name, gapPct, detail, segment = "id" }
        }
        let improving: Int
        let holding: Int
        let slipping: Int
        let noRead: Int
        let gettable: [Gettable]
    }

    struct Experiment: Decodable, Hashable, Identifiable {
        let status: String
        let title: String
        let change: String
        let hold: String
        let measure: String
        let stop: String
        let counter: String?
        var id: String { title }
        var live: Bool { status == "live" }
    }

    struct Verdict: Decodable, Hashable {
        let headline: [String]
        let body: [String]
        let quote: String?
        let reviewOn: String?
    }

    let generatedAt: String
    let syncedAgoSeconds: Int
    let isMock: Bool
    let lede: String?
    let readiness: Readiness?
    let instruments: [Instrument]
    let moves: [Move]
    let tripwires: [Tripwire]
    let segments: Segments?
    let experiments: [Experiment]
    let verdict: Verdict?
    /// Overnight vitals, the Watch beside the WHOOP strap. Optional: servers
    /// before 2026-10-04 do not send it, and a section that fails on the
    /// server arrives as null — neither may cost the rest of the digest.
    let vitals: Vitals?
    /// The night's sleep — WHOOP's last staged night beside the Watch's, and
    /// the week from both. Optional: servers before 2026-10-05 do not send it.
    let sleep: Sleep?

    struct Sleep: Decodable, Hashable {
        struct Stage: Decodable, Hashable, Identifiable {
            let key: String
            let label: String
            let minutes: Double
            let display: String
            var id: String { key }
        }

        struct LastNight: Decodable, Hashable {
            /// YYYY-MM-DD, the day the night ended on.
            let date: String
            /// WHOOP asleep: "7h12m".
            let asleep: String
            /// WHOOP sleep performance, 0–100.
            let score: Double?
            let stages: [Stage]
            /// "9 disturbances", "5 sleep cycles".
            let detail: [String]
            /// The Watch's asleep for the same night.
            let watch: String?
        }

        struct Night: Decodable, Hashable, Identifiable {
            let date: String
            /// Hours asleep, each device's own staging.
            let whoop: Double?
            let watch: Double?
            let score: Double?
            var id: String { date }
        }

        let lastNight: LastNight?
        let nights: [Night]
        let note: String

        private enum CodingKeys: String, CodingKey { case lastNight, nights, note }

        /// Never throws: a block that is not what this phone expects costs
        /// the sleep screen its section, not the rest of the digest.
        init(from decoder: Decoder) throws {
            guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
                lastNight = nil; nights = []; note = ""; return
            }
            lastNight = try? c.decodeIfPresent(LastNight.self, forKey: .lastNight)
            nights = c.lossy(Night.self, .nights)
            note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
        }
    }

    struct Vitals: Decodable, Hashable {
        /// One device's reading. `display` is already a deviation for
        /// temperature ("+0.31"); the phone prints it as given.
        struct Reading: Decodable, Hashable {
            let display: String
            let unit: String?
            /// "vs 51 baseline", "vs its own baseline", "first readings".
            let baseline: String
            /// YYYY-MM-DD when older than yesterday; nil when fresh.
            let asOf: String?
            let series: [Double]

            var displayWithUnit: String {
                guard let unit, !unit.isEmpty else { return display }
                return unit == "%" ? display + unit : "\(display) \(unit)"
            }
        }

        struct Row: Decodable, Hashable, Identifiable {
            let key: String
            let label: String
            /// Whose reading single-number surfaces take: "apple", "whoop", or
            /// nil where the two are never substituted (temperature).
            let primary: String?
            let apple: Reading?
            let whoop: Reading?
            /// "Usually level ± 2 bpm over 28 nights"; nil until there is history.
            let agreement: String?
            /// Set when last night sits outside the usual gap.
            let disagree: String?
            let tone: HubTone
            var id: String { key }
        }

        let note: String
        /// The section in a few words ("Watch and strap agree") — the Today
        /// tile's title. Nil from servers before 2026-10-05.
        let headline: String?
        /// One pair, Watch then WHOOP: "RHR 47 · 46 bpm".
        let brief: String?
        let rows: [Row]

        private enum CodingKeys: String, CodingKey { case note, headline, brief, rows }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            note = (try? c.decode(String.self, forKey: .note)) ?? ""
            headline = try? c.decodeIfPresent(String.self, forKey: .headline)
            brief = try? c.decodeIfPresent(String.self, forKey: .brief)
            // One malformed row costs that row, not the section.
            rows = c.lossy(Row.self, .rows)
        }

        init(note: String, headline: String? = nil, brief: String? = nil, rows: [Row]) {
            self.note = note
            self.headline = headline
            self.brief = brief
            self.rows = rows
        }
    }
}

/// The deep read, made after the hero has drawn.
///
/// Separate from `HealthStore` because the two answer at different speeds: the
/// summary is one small request the Today tab shares; the hub is eleven services
/// and the coach. The tab draws its hero from the first and fills in beneath it
/// from the second, rather than waiting on the slower one for everything.
@MainActor
final class HealthHubStore: ObservableObject {
    @Published private(set) var hub: HubDigest?
    @Published private(set) var loading = false
    @Published private(set) var failed = false
    /// Today's was asked for and did not come, so an older one has to do.
    @Published private(set) var stuck = false

    private let client = SiteClient.shared
    /// Opening a page behind Health's front one ends the front one's own task,
    /// and that page draws from the read it had begun.
    private let reading = SharedRead()

    var asOf: String? { hub?.asOf }

    /// The hub, but not another day's while today's is on its way: that one's
    /// "last night" is not last night.
    var current: HubDigest? { asOf == nil || stuck ? hub : nil }

    func load(fresh: Bool = false) async {
        guard AccessStore.ownerSite else { return }
        await reading.join(again: fresh) { await self.read(fresh: fresh) }
    }

    private func read(fresh: Bool) async {
        loading = true
        defer { loading = false }
        do {
            let payload: HubDigest = try await client.send("api/native/health/hub\(fresh ? "?fresh=1" : "")")
            hub = payload
            failed = false
            stuck = false
        } catch {
            stuck = true
            // The hero still stands on the summary; the sections below it say
            // they could not load rather than vanishing.
            if hub == nil { failed = true }
        }
    }
}

extension HubDigest {
    /// "Tue 22 Dec at 22:14", when it is another day's. The demo's is always
    /// today's.
    var asOf: String? { SRDemo.isOn ? nil : ReadWords.asOf(generatedAt) }
}

// MARK: - Heart rate, today

/// The companion's own heart-rate samples, binned by its server
/// (`GET /api/apple/timeline`) — the same read the web movement map draws.
///
/// Binned THERE, not here: a day is ~800 samples, and a 350-point axis cannot
/// honestly show them. Fifteen-minute bins over the last twenty-four hours is
/// 96 points, which it can.
struct HeartTimeline: Decodable {
    struct Series: Decodable {
        let seconds: Int
        /// `[epochSeconds, bpm]` pairs, gaps left out.
        let bins: [[Double]]
    }
    struct Resting: Decodable { let value: Double; let at: String }
    struct Workout: Decodable { let activity: String?; let start: String; let end: String }
    struct Sleep: Decodable { let stage: String?; let start: String; let end: String }

    let from: Int
    let to: Int
    let heartRate: Series
    let restingHeartRate: Resting?
    let workouts: [Workout]
    let sleep: [Sleep]

    struct Point: Identifiable {
        let at: Date
        let bpm: Double
        var id: Date { at }
    }

    var points: [Point] {
        heartRate.bins.compactMap { pair in
            guard pair.count == 2 else { return nil }
            return Point(at: Date(timeIntervalSince1970: pair[0]), bpm: pair[1])
        }
    }
}

@MainActor
final class HeartTimelineStore: ObservableObject {
    @Published private(set) var timeline: HeartTimeline?
    @Published private(set) var loading = false
    @Published private(set) var failed = false

    static let hours = 24
    static let bins = 96

    func load(companion: Companion) async {
        guard !loading else { return }
        // Demo mode (the review demo, or `-SRDemo`): the companion lane has
        // no fixture protocol, and a demo sends nothing to it.
        if SRDemo.isOn {
            timeline = SRDemoFixtures.heartTimeline(now: Date())
            return
        }
        guard companion.paired else { return }
        loading = true
        defer { loading = false }
        let to = Int(Date().timeIntervalSince1970)
        let from = to - Self.hours * 3600
        do {
            timeline = try await companion.api.request("timeline", query: [
                URLQueryItem(name: "from", value: String(from)),
                URLQueryItem(name: "to", value: String(to)),
                URLQueryItem(name: "bins", value: String(Self.bins)),
            ])
            failed = false
        } catch {
            // Left before it came is not an answer: it is asked for again on
            // the way back.
            if timeline == nil, !Task.isCancelled { failed = true }
        }
    }
}
