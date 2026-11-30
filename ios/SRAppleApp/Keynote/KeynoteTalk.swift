import Foundation

/// The talk John is giving in Casebook, as `GET /api/native/keynote` sends it
/// (SR-Main relays Casebook's `/talk` over its service lane). The screen is
/// `KeynoteScreen`; this is its data and its words.
///
/// Foundation only and TOLERANT, like the morning report: a missing field is
/// its empty value, so a Casebook that says more (or less) never empties the
/// speaker's screen in the middle of a talk. The rules here run on Linux
/// (`scripts/home-check.sh`, `KeynoteTalkTests`).
struct KeynoteTalk: Decodable, Equatable, Sendable {
    var live: Bool
    var slug: String
    var deck: String
    var title: String
    /// Rises on every move: the next poll asks for news past it.
    var seq: Int
    /// The main slide, 1-based, of `slides`.
    var slide: Int
    var slides: Int
    /// How far down the slide's stack (0 is the slide itself).
    var down: Int
    /// On the claims behind the slide, at the bottom of its stack.
    var proof: Bool
    /// The slide's own words, shown when it has no notes.
    var heading: String
    var notes: String
    /// Points from practice (Casebook rehearsals), beside the notes.
    var cues: [String]
    /// When the talk started, in milliseconds since 1970.
    var startedAt: Double
    var minutes: Int?
    var canBack: Bool
    var canNext: Bool

    static let none = KeynoteTalk(live: false, slug: "", deck: "", title: "", seq: 0, slide: 0, slides: 0, down: 0,
                                  proof: false, heading: "", notes: "", cues: [], startedAt: 0, minutes: nil,
                                  canBack: false, canNext: false)

    init(live: Bool, slug: String, deck: String, title: String, seq: Int, slide: Int, slides: Int, down: Int,
         proof: Bool, heading: String, notes: String, cues: [String], startedAt: Double, minutes: Int?,
         canBack: Bool, canNext: Bool) {
        self.live = live; self.slug = slug; self.deck = deck; self.title = title; self.seq = seq
        self.slide = slide; self.slides = slides; self.down = down; self.proof = proof; self.heading = heading
        self.notes = notes; self.cues = cues; self.startedAt = startedAt; self.minutes = minutes
        self.canBack = canBack; self.canNext = canNext
    }

    private enum K: String, CodingKey {
        case live, slug, deck, title, seq, slide, slides, down, proof, heading, notes, cues, startedAt, minutes, canBack, canNext
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        func s(_ k: K) -> String { (try? c.decodeIfPresent(String.self, forKey: k)) ?? "" }
        func i(_ k: K) -> Int { (try? c.decodeIfPresent(Int.self, forKey: k)) ?? 0 }
        func b(_ k: K) -> Bool { (try? c.decodeIfPresent(Bool.self, forKey: k)) ?? false }
        live = b(.live)
        slug = s(.slug); deck = s(.deck); title = s(.title)
        seq = i(.seq); slide = i(.slide); slides = i(.slides); down = i(.down)
        proof = b(.proof)
        heading = s(.heading); notes = s(.notes)
        cues = (try? c.decodeIfPresent([String].self, forKey: .cues)) ?? []
        startedAt = (try? c.decodeIfPresent(Double.self, forKey: .startedAt)) ?? 0
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes)).flatMap { $0 }
        canBack = b(.canBack); canNext = b(.canNext)
        // A talk with nowhere to send Next and Back is not one the phone can drive.
        if slug.isEmpty || deck.isEmpty { live = false }
    }
}

/// The words on the black screen.
enum KeynoteWords {
    /// "4 / 12", "4 / 12 · 2 down", "4 / 12 · proof".
    static func place(_ t: KeynoteTalk) -> String {
        let base = "\(t.slide) / \(t.slides)"
        if t.proof { return base + " · proof" }
        return t.down > 0 ? base + " · \(t.down) down" : base
    }

    /// "3:07", or "3:07 / 20:00" against the talk's length.
    static func clock(_ t: KeynoteTalk, now: Date) -> String {
        guard t.startedAt > 0 else { return "" }
        let gone = max(0, Int(now.timeIntervalSince1970 - t.startedAt / 1000))
        let shown = String(format: "%d:%02d", gone / 60, gone % 60)
        guard let m = t.minutes, m > 0 else { return shown }
        return shown + " / \(m):00"
    }

    /// The notes, or the slide's own words when it has none: the screen is never blank mid-talk.
    static func body(_ t: KeynoteTalk) -> (text: String, isNotes: Bool) {
        let notes = t.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { return (notes, true) }
        return (t.heading.isEmpty ? "No notes for this slide." : t.heading, false)
    }

    /// Notes size to fit: very large for a line or two, never small enough to squint at.
    static func noteSize(_ text: String) -> Double {
        switch text.count {
        case ..<80: return 40
        case ..<180: return 34
        case ..<360: return 28
        default: return 24
        }
    }
}
