import Foundation

/// The news desk as the phone receives it from `/api/native/news`.
///
/// Field for field with the projection that endpoint builds. Where the web desk
/// carries a Set of read keys and tests membership while rendering a table, the
/// row here carries `read` and `kept` as booleans — a list that re-renders per
/// row would rebuild that Set on every one.

struct NewsAlso: Decodable, Identifiable, Hashable {
    let source: String
    let sourceLabel: String
    let discussionUrl: String
    let score: Int
    let commentCount: Int

    var id: String { "\(source):\(discussionUrl)" }
}

/// What the news desk says this person may do with a story. Optional per
/// field: absent means the site did not say, and the fallback decides.
struct NewsCan: Decodable, Equatable {
    let graph: Bool?
    let research: Bool?
    let note: Bool?
    let ask: Bool?
}

/// How popular a story is and how fast it is moving, each 0 to 1 against the
/// others on its own source. Nil where the source counts nothing (GOV.UK, ONS).
struct NewsPulse: Decodable, Hashable {
    let popularity: Double?
    let velocity: Double?
    /// Votes and comments gained an hour.
    let perHour: Double?
    /// From readings the site took, or only the total over its age.
    let measured: Bool
    /// "rising", "steady", "cooling". Nil until measured.
    let trend: String?
    /// Votes and comments together, oldest first.
    let line: [Double]
}

/// A story the top of the page names, which the view underneath may not hold.
struct NewsBriefStory: Decodable, Hashable {
    let key: String
    let source: String
    let sourceLabel: String
    let id: String
    let title: String
    let url: String
    let discussionUrl: String
    let domain: String
    let author: String?
    let publishedAt: String
    let score: Int
    let commentCount: Int
    let pulse: NewsPulse?
    let relevance: Double?
    let read: Bool?
    let favourite: Bool?
    let vote: Int?

    /// As a row, so it opens like one.
    var story: NewsStory {
        NewsStory(key: key, source: source, sourceLabel: sourceLabel, storyId: id, title: title, url: url, discussionUrl: discussionUrl,
                  domain: domain, author: author, publishedAt: publishedAt, score: score, commentCount: commentCount, heat: 0, rank: 0,
                  read: read ?? false, kept: false, favourite: favourite, alsoOn: [], correlation: nil, pulse: pulse, relevance: relevance, vote: vote)
    }
}

/// The top of the page, as the site wrote it.
struct NewsBrief: Decodable, Hashable {
    struct Headline: Decodable, Hashable { let key: String; let line: String }
    struct Talk: Decodable, Hashable {
        let key: String
        /// "agree", "split", "against", "aside".
        let mood: String
        let says: String
        /// Comments read, of how many.
        let read: Int
        let of: Int
    }
    struct First: Decodable, Hashable { let key: String; let why: String }

    /// When it was written. Nil: it has not been, and the headlines are titles.
    let at: String?
    let lede: String
    let headlines: [Headline]
    let threads: [Talk]
    let overall: String
    let first: [First]
    let stories: [NewsBriefStory]
}

/// A topic left out, and how many stories it is keeping off this view.
struct NewsLeftOut: Decodable, Hashable { let word: String; let stories: Int }

/// The reader's own topics (`/api/native/news/topics`).
struct NewsTopics: Decodable, Equatable {
    struct Topic: Decodable, Equatable, Identifiable {
        let word: String
        let stories: Int
        var id: String { word }
    }
    struct Mark: Decodable, Equatable, Identifiable {
        let key: String
        let title: String
        let way: Int
        var id: String { key }
    }
    let follow: [Topic]
    let mute: [Topic]
    let marks: [Mark]
    let suggestions: [String]
}

/// Why a row surfaced, and what the knowledge base already holds on it.
struct NewsCorrelation: Decodable, Hashable {
    let score: Double
    let names: [String]
    let why: String
    let evidence: Evidence?

    struct Evidence: Decodable, Hashable {
        let notes: Int
        let lastSeen: String?
    }
}

struct NewsStory: Decodable, Identifiable, Hashable {
    let key: String
    let source: String
    let sourceLabel: String
    /// The wire's own id. NOT unique on its own — two wires can both call a
    /// story `44212`, which is the entire reason the desk keys on `source:id`.
    let storyId: String
    let title: String
    let url: String
    let discussionUrl: String
    let domain: String
    let author: String?
    let publishedAt: String
    let score: Int
    let commentCount: Int
    let heat: Double
    let rank: Int
    let read: Bool
    let kept: Bool
    /// In this reader's saved list. Absent from a site older than it.
    var favourite: Bool? = nil
    let alsoOn: [NewsAlso]
    let correlation: NewsCorrelation?
    /// These three are absent from a site older than 2026-12-28.
    var pulse: NewsPulse? = nil
    /// How much it is about this reader, 0 to 1.
    var relevance: Double? = nil
    /// Marked more like this (1), less (-1), or neither.
    var vote: Int? = nil

    /// `Identifiable` on the COMPOSITE key, never on `storyId`.
    ///
    /// Keying a list on the wire's id means two stories that share a number
    /// across wires collide — `ForEach` reuses one row for both, and a tap on
    /// one opens the other. `key` is `source:id` and is the desk's own unique
    /// key, so it is the only honest answer here.
    var id: String { key }

    private enum CodingKeys: String, CodingKey {
        case key, source, sourceLabel
        case storyId = "id"
        case title, url, discussionUrl, domain, author, publishedAt
        case score, commentCount, heat, rank, read, kept, favourite, alsoOn, correlation, pulse, relevance, vote
    }
}

struct NewsSourceState: Decodable, Identifiable, Hashable {
    let source: String
    let label: String
    let count: Int
    let ok: Bool
    let error: String?

    var id: String { source }
}

struct NewsStats: Decodable, Hashable {
    let read: Int?
    let kept: Int?
    let favourites: Int?
}

struct NewsFeed: Decodable {
    let view: String
    let sort: String
    let updatedAt: String
    let cached: Bool
    let newSinceLast: Int
    let anchorCount: Int
    let sources: [NewsSourceState]
    let stories: [NewsStory]
    /// What this reader may do with a story. Absent from a site older than
    /// member access; `AccessPolicy.newsActions` falls back to the person's
    /// own flags.
    let can: NewsCan?
    /// Absent from a site older than 2026-12-28.
    var brief: NewsBrief? = nil
    var leftOut: [NewsLeftOut]? = nil
}

/// One story, opened.
struct NewsArticle: Decodable {
    let story: Story
    /// `submission` — the wire IS the content. `external` — there is nothing to
    /// render and it must open outside. Anything else carries extracted text.
    let mode: String
    let contentTitle: String
    let content: String
    let summary: String
    let finalUrl: String
    let truncated: Bool
    let message: String?
    let favourite: Bool
    /// As on the feed.
    let can: NewsCan?

    struct Story: Decodable {
        let key: String
        let source: String
        let sourceLabel: String
        let id: String
        let title: String
        let url: String
        let discussionUrl: String
        let domain: String
        let author: String?
        let publishedAt: String
        let score: Int
        let commentCount: Int
        let heat: Double
        let alsoOn: [NewsAlso]
    }
}

/// The five views the desk offers. `forYou` is not a fetch — it is the top wire
/// reordered by what the knowledge graph cares about.
enum NewsView: String, CaseIterable, Identifiable {
    case top, new, best
    case forYou = "for-you"
    case favourites

    var id: String { rawValue }

    var label: String {
        switch self {
        case .top: return "Top"
        case .new: return "New"
        case .best: return "Best"
        case .forYou: return "For you"
        case .favourites: return "Saved"
        }
    }
}

/// The things a row can do, the same verbs the web desk has.
enum NewsAction: String {
    case favourite, graph, note, research, more, less

    var label: String {
        switch self {
        case .favourite: return "Save"
        case .graph: return "Keep in graph"
        case .note: return "Link in note"
        case .research: return "Commission research"
        case .more: return "More like this"
        case .less: return "Less like this"
        }
    }

    /// What a tap on it does now: each of these three is taken off the way it was put on. PURE.
    func label(saved: Bool, vote: Int) -> String {
        switch self {
        case .favourite where saved: return "Remove from saved"
        case .more where vote == 1, .less where vote == -1: return "Take the mark off"
        default: return label
        }
    }

    var icon: String {
        switch self {
        case .favourite: return "bookmark"
        case .graph: return "point.3.connected.trianglepath.dotted"
        case .note: return "note.text"
        case .research: return "magnifyingglass"
        case .more: return "hand.thumbsup"
        case .less: return "hand.thumbsdown"
        }
    }
}

/// Relative time, in the register the ledger's mono column wants.
func shortAgo(_ iso: String) -> String {
    guard let date = isoDate(iso) else { return "" }
    let seconds = max(0, -date.timeIntervalSinceNow)
    if seconds < 3600 { return "\(Int(seconds / 60))m" }
    if seconds < 86_400 { return "\(Int(seconds / 3600))h" }
    return "\(Int(seconds / 86_400))d"
}

func isoDate(_ value: String) -> Date? {
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return withFraction.date(from: value) ?? ISO8601DateFormatter().date(from: value)
}
