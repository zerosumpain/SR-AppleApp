import Foundation

// The site's research, as the phone reads it (SR-Main `$lib/research/phone-wire`,
// examples in `ios/SRAppleAppTests/Fixtures/Research`). Decoded leniently: an
// enum may gain values (so they are plain strings), any field may be null or
// missing, and one bad row in a list costs that row and not the list.
// Foundation only, so `scripts/research-check.sh` compiles and tests it.

// MARK: - Reading leniently

protocol ResearchEmpty { static var empty: Self { get } }
extension String: ResearchEmpty { static var empty: String { "" } }
extension Int: ResearchEmpty { static var empty: Int { 0 } }
extension Double: ResearchEmpty { static var empty: Double { 0 } }
extension Bool: ResearchEmpty { static var empty: Bool { false } }

/// A value the site may leave out or send as null: then its empty one.
@propertyWrapper
struct Lax<Value: Decodable & Hashable & ResearchEmpty>: Decodable, Hashable {
    var wrappedValue: Value
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    init(from decoder: Decoder) throws { wrappedValue = (try? Value(from: decoder)) ?? Value.empty }
}

/// A list: none when missing, and a row that cannot be read is left out.
@propertyWrapper
struct LaxList<Element: Decodable & Hashable>: Decodable, Hashable {
    var wrappedValue: [Element]
    init(wrappedValue: [Element]) { self.wrappedValue = wrappedValue }

    private struct Maybe: Decodable {
        let value: Element?
        init(from decoder: Decoder) throws { value = try? Element(from: decoder) }
    }

    init(from decoder: Decoder) throws {
        wrappedValue = ((try? [Maybe](from: decoder)) ?? []).compactMap(\.value)
    }
}

extension KeyedDecodingContainer {
    func decode<V>(_ type: Lax<V>.Type, forKey key: Key) throws -> Lax<V> {
        ((try? decodeIfPresent(type, forKey: key)) ?? nil) ?? Lax(wrappedValue: V.empty)
    }
    func decode<E>(_ type: LaxList<E>.Type, forKey key: Key) throws -> LaxList<E> {
        ((try? decodeIfPresent(type, forKey: key)) ?? nil) ?? LaxList(wrappedValue: [])
    }
}

// MARK: - The board

/// A run in a list.
struct ResearchRow: Decodable, Hashable, Identifiable {
    let id: String
    @Lax var topic: String
    @Lax var way: String
    @Lax var status: String
    @Lax var live: Bool
    @Lax var sentence: String
    @Lax var summary: String
    let createdAt: String?
    let completedAt: String?
    @Lax var newCount: Int
    @Lax var sources: Int
    @Lax var findings: Int
    /// Links and questions can be added to it (the share sheet's "recent run").
    @Lax var canAdd: Bool
}

/// One of the five ways to find something out, in the site's words.
struct ResearchWay: Decodable, Hashable, Identifiable {
    let id: String
    @Lax var label: String
    @Lax var gets: String
    @Lax var long: Bool
    @Lax var takes: String
}

struct ResearchChoice: Decodable, Hashable, Identifiable {
    let id: String
    @Lax var label: String
    @Lax var blurb: String
}

struct ResearchLead: Decodable, Hashable {
    let run: ResearchRow
    @Lax var headline: String
    @Lax var body: String
    @Lax var material: Bool
    let at: String?
}

struct ResearchBoardCan: Decodable, Hashable {
    @Lax var add: Bool
    @Lax var watch: Bool
    @Lax var make: Bool
    @Lax var draft: Bool
}

/// `GET /research`.
struct ResearchBoard: Decodable, Hashable {
    @Lax var owner: Bool
    let can: ResearchBoardCan?
    @LaxList var ways: [ResearchWay]
    @LaxList var kinds: [ResearchChoice]
    @LaxList var grounding: [ResearchChoice]
    let lead: ResearchLead?
    @LaxList var live: [ResearchRow]
    @LaxList var recent: [ResearchRow]
    @Lax var total: Int
    @LaxList var runs: [ResearchRow]
    let nextCursor: String?
}

/// `GET /research?q=…`: the list alone.
struct ResearchLibrary: Decodable, Hashable {
    @LaxList var runs: [ResearchRow]
    let nextCursor: String?
}

/// `POST /research`.
struct ResearchStarted: Decodable, Hashable {
    let id: String
    let run: ResearchRow?
}

/// `GET /research/new`, and `research` on `/today`.
struct ResearchNew: Decodable, Hashable {
    struct Latest: Decodable, Hashable {
        let id: String
        @Lax var topic: String
        @Lax var line: String
    }
    @Lax var runs: Int
    let latest: Latest?
}

// MARK: - One run

struct ResearchRunReply: Decodable, Hashable {
    @Lax var changed: Bool
    @Lax var version: String
    let run: ResearchRun?
}

struct ResearchRun: Decodable, Hashable, Identifiable {
    struct Parent: Decodable, Hashable {
        let id: String
        @Lax var topic: String
    }
    struct Can: Decodable, Hashable {
        @Lax var pause: Bool
        @Lax var resume: Bool
        @Lax var stop: Bool
        @Lax var add: Bool
        @Lax var followUp: Bool
        @Lax var watch: Bool
        @Lax var make: Bool
        @Lax var dismiss: Bool
        @Lax var delete: Bool
    }
    struct Counts: Decodable, Hashable {
        @Lax var sources: Int
        @Lax var newSources: Int
        @Lax var findings: Int
        @Lax var counterFindings: Int
        @Lax var updates: Int
    }

    let id: String
    @Lax var topic: String
    @Lax var way: String
    @Lax var mode: String
    @Lax var engine: String
    @Lax var status: String
    @Lax var live: Bool
    @Lax var sentence: String
    let now: String?
    let error: String?
    @LaxList var goals: [String]
    let createdAt: String?
    let completedAt: String?
    @Lax var elapsedMs: Double
    @Lax var round: Int
    let nextRoundAt: String?
    let endsAt: String?
    let everyHours: Double?
    let parent: Parent?
    let can: Can?
    let counts: Counts?
    let report: ResearchReport?
    @LaxList var standings: [ResearchStandingCount]
    /// What each [n] in the answer is.
    @LaxList var refs: [ResearchCitationRef]
    @LaxList var updates: [ResearchUpdate]
    @LaxList var things: [ResearchThingSummary]
    @LaxList var watches: [ResearchWatch]
    let ran: ResearchRan?
}

struct ResearchReport: Decodable, Hashable {
    struct Section: Decodable, Hashable {
        @Lax var key: String
        @Lax var title: String
        @Lax var markdown: String
    }
    struct Table: Decodable, Hashable {
        @Lax var title: String
        @LaxList var columns: [String]
        @LaxList var rows: [[String]]
    }
    struct Dispute: Decodable, Hashable {
        @Lax var headline: String
        @LaxList var factIds: [String]
    }

    @Lax var summary: String
    @Lax var answer: String
    @LaxList var sections: [Section]
    @LaxList var tables: [Table]
    @LaxList var disputes: [Dispute]
    @LaxList var openQuestions: [String]
    @LaxList var wouldChange: [String]
}

struct ResearchStandingCount: Decodable, Hashable, Identifiable {
    let id: String
    @Lax var label: String
    @Lax var n: Int
}

struct ResearchCitationRef: Decodable, Hashable {
    let number: Int
    @Lax var sourceId: String
    @Lax var title: String
    let publisher: String?
    let url: String?
}

struct ResearchUpdate: Decodable, Hashable, Identifiable {
    let id: String
    @Lax var kind: String
    @Lax var headline: String
    @Lax var body: String
    @Lax var material: Bool
    let at: String?
    @LaxList var factIds: [String]
    @LaxList var sourceIds: [String]
    @Lax var isNew: Bool
}

struct ResearchThingSummary: Decodable, Hashable, Identifiable {
    let id: String
    @Lax var kind: String
    @Lax var kindLabel: String
    @Lax var title: String
    @Lax var status: String
    @Lax var statusWords: String
    let error: String?
    let stale: String?
}

struct ResearchWatch: Decodable, Hashable, Identifiable {
    let id: String
    let sourceId: String?
    @Lax var title: String
    let url: String?
    @Lax var status: String
    let everyHours: Double?
    @Lax var important: Bool
    let lastCheckedAt: String?
    let lastChangedAt: String?
    let error: String?
}

/// How it ran. `used` and `limits` are the owner's alone.
struct ResearchRan: Decodable, Hashable {
    struct Step: Decodable, Hashable {
        @Lax var kind: String
        @Lax var status: String
        @Lax var note: String
        let at: String?
    }
    struct Search: Decodable, Hashable {
        @Lax var query: String
        @Lax var status: String
        let reason: String?
    }
    struct Used: Decodable, Hashable {
        @Lax var paidSearches: Int
        @Lax var paidToday: Int
        @Lax var modelCalls: Int
        @Lax var modelToday: Int
    }
    struct Limits: Decodable, Hashable {
        @Lax var paidPerRun: Int
        @Lax var paidPerDay: Int
        @Lax var modelCallsPerRun: Int
        @Lax var modelCallsPerDay: Int
        @Lax var maxDocuments: Int
        @Lax var maxRounds: Int
    }
    @Lax var rounds: Int
    @Lax var documents: Int
    @LaxList var steps: [Step]
    @LaxList var searches: [Search]
    let used: Used?
    let limits: Limits?
}

// MARK: - Findings, sources, updates

struct ResearchFinding: Decodable, Hashable, Identifiable {
    struct Quote: Decodable, Hashable {
        @Lax var sourceId: String
        let number: Int?
        @Lax var stance: String
        @Lax var quote: String
    }
    let id: String
    @Lax var text: String
    let standing: String?
    let standingLabel: String?
    @Lax var dismissed: Bool
    @Lax var isCounter: Bool
    let round: Int?
    let eventDate: String?
    @LaxList var backing: [Int]
    @LaxList var against: [Int]
    @LaxList var quotes: [Quote]
}

struct ResearchFindingPage: Decodable, Hashable {
    @LaxList var items: [ResearchFinding]
    @Lax var total: Int
    let next: Int?
}

struct ResearchSourceRow: Decodable, Hashable, Identifiable {
    let id: String
    let number: Int?
    @Lax var title: String
    let publisher: String?
    let url: String?
    @Lax var isFile: Bool
    @Lax var readState: String
    let publishedAt: String?
    let fetchedAt: String?
    @Lax var isNew: Bool
    @Lax var findings: Int
    @Lax var watched: Bool
}

struct ResearchSourcePage: Decodable, Hashable {
    @LaxList var items: [ResearchSourceRow]
    @Lax var total: Int
    let next: Int?
}

struct ResearchSource: Decodable, Hashable, Identifiable {
    struct Quote: Decodable, Hashable {
        @Lax var factId: String
        @Lax var finding: String
        @Lax var stance: String
        @Lax var quote: String
    }
    struct Can: Decodable, Hashable {
        @Lax var watch: Bool
        @Lax var keep: Bool
    }
    let id: String
    let number: Int?
    @Lax var title: String
    let publisher: String?
    let author: String?
    let url: String?
    @Lax var isFile: Bool
    let publishedAt: String?
    let fetchedAt: String?
    let snippet: String?
    @LaxList var quotes: [Quote]
    @Lax var hasText: Bool
    let text: String?
    @Lax var textCut: Bool
    @Lax var watched: Bool
    let can: Can?
}

struct ResearchSourceReply: Decodable, Hashable { let source: ResearchSource }

struct ResearchUpdatePage: Decodable, Hashable {
    @LaxList var items: [ResearchUpdate]
    @Lax var total: Int
    let next: Int?
}

// MARK: - What is answered to a write

struct ResearchControlled: Decodable, Hashable {
    @Lax var status: String
    @Lax var note: String
}

struct ResearchAdded: Decodable, Hashable {
    @Lax var added: Int
    @Lax var already: Int
    @Lax var rejected: Int
    @Lax var message: String
}

struct ResearchFollowed: Decodable, Hashable {
    let runId: String
    @Lax var newRun: Bool
    @Lax var message: String
}

struct ResearchKept: Decodable, Hashable {
    @Lax var folder: String
}

// MARK: - Connections

/// `GET /research/{id}/connections`. The graph itself is Drive's shape
/// (`ThingAbout`).
struct ResearchConnections: Decodable, Hashable {
    struct Run: Decodable, Hashable {
        @Lax var runId: String
        let linkId: String?
        @Lax var title: String
        @Lax var reason: String
    }
    struct Elsewhere: Decodable, Hashable {
        let linkId: String?
        @Lax var kind: String
        @Lax var title: String
        @Lax var path: String
        @Lax var reason: String
    }
    struct Dismissed: Decodable, Hashable {
        let linkId: String?
        @Lax var title: String
        @Lax var reason: String
    }
    @LaxList var runs: [Run]
    @LaxList var things: [Elsewhere]
    @LaxList var dismissed: [Dismissed]
}

// MARK: - Things made

struct ResearchThingPreview: Decodable, Hashable {
    @Lax var type: String
    let text: String?
    let alt: String?
    let chapters: [String]?
    let minutes: Double?
}

struct ResearchThing: Decodable, Hashable, Identifiable {
    struct Can: Decodable, Hashable {
        @Lax var remake: Bool
        @Lax var delete: Bool
        @Lax var share: Bool
        @Lax var drive: Bool
    }
    let id: String
    let runId: String?
    @LaxList var runIds: [String]
    @Lax var kind: String
    @Lax var kindLabel: String
    @Lax var title: String
    @Lax var status: String
    @Lax var statusWords: String
    let error: String?
    let stale: String?
    @LaxList var unsupported: [String]
    @Lax var shared: Bool
    let createdAt: String?
    let updatedAt: String?
    let preview: ResearchThingPreview?
    let costUsd: Double?
    let can: Can?
}

/// What a made thing holds. `type`: page (`html`, shown with JavaScript off),
/// markdown, chapters, or link (`path`, opened on the site).
struct ResearchContent: Decodable, Hashable {
    struct Chapter: Decodable, Hashable {
        @Lax var title: String
        @Lax var text: String
    }
    @Lax var type: String
    let html: String?
    let alt: String?
    let markdown: String?
    @LaxList var unsupported: [String]
    @LaxList var chapters: [Chapter]
    let path: String?
}

struct ResearchThingReply: Decodable, Hashable {
    let thing: ResearchThing
    let content: ResearchContent?
}

struct ResearchRunThings: Decodable, Hashable { @LaxList var things: [ResearchThing] }

struct ResearchThingPage: Decodable, Hashable {
    @LaxList var items: [ResearchThing]
    @Lax var total: Int
    let next: Int?
}

struct ResearchShared: Decodable, Hashable { @Lax var path: String }

// MARK: - Studio

struct ResearchStudio: Decodable, Hashable {
    struct Length: Decodable, Hashable {
        @Lax var words: Int
        @Lax var label: String
    }
    struct Run: Decodable, Hashable, Identifiable {
        let id: String
        @Lax var topic: String
        @Lax var findings: Int
    }
    struct Finding: Decodable, Hashable, Identifiable {
        struct Source: Decodable, Hashable {
            @Lax var title: String
            let url: String?
        }
        let id: String
        @Lax var text: String
        let standing: String?
        let standingLabel: String?
        let date: String?
        @Lax var runId: String
        @Lax var runTopic: String
        let number: Int?
        let source: Source?
    }
    struct Findings: Decodable, Hashable {
        @LaxList var items: [Finding]
        @Lax var total: Int
        let next: Int?
    }
    @Lax var canDraft: Bool
    @LaxList var forms: [ResearchChoice]
    @LaxList var lengths: [Length]
    @LaxList var runs: [Run]
    let findings: Findings?
    @LaxList var drafts: [ResearchThing]
}

struct ResearchDraftChecked: Decodable, Hashable {
    @Lax var checked: Int
    @LaxList var unsupported: [String]
}

// MARK: - Claim checks

struct ResearchCheck: Decodable, Hashable, Identifiable {
    struct Evidence: Decodable, Hashable {
        @Lax var url: String
        @Lax var title: String
        let publisher: String?
        @Lax var stance: String
        @Lax var quote: String
    }
    let id: String
    @Lax var claim: String
    @Lax var status: String
    let verdict: String?
    let verdictLabel: String?
    let summary: String?
    @LaxList var evidence: [Evidence]
    let runId: String?
    let error: String?
    let createdAt: String?
    let checkedAt: String?
}

struct ResearchCheckReply: Decodable, Hashable { let check: ResearchCheck }

struct ResearchCheckPage: Decodable, Hashable {
    @LaxList var items: [ResearchCheck]
    @Lax var total: Int
    let next: Int?
}

/// `factCheck` on a jkai message: what sources say about words in the reply.
/// Quote and title are web text, shown as plain text.
struct ResearchFactCheck: Decodable, Hashable {
    struct Found: Decodable, Hashable {
        @Lax var said: String
        let claim: String?
        @Lax var verdict: String
        @Lax var line: String
        @Lax var quote: String
        @Lax var title: String
        let url: String?
        let date: String?
    }
    @LaxList var found: [Found]
}
