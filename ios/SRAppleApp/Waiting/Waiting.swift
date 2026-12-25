import Foundation

// Actions, called Waiting on you until John asked for "a new screen … called
// actions, off the main page that takes you to this list of aggregate info"
// (2026-12-25). It began (2026-12-22: "there's a bunch of jkai approvals that
// pop up on the app, and then require me to open jkai on the web"): every
// approval, plan, question, dropped connection, failed workflow, paused build
// and idea in one list, each answered where it is.
//
// The site decides what each one says AND which answers it takes
// (`$lib/today/waiting.ts` in SR-Main), so a new kind of thing, or a better
// word for an old one, needs no new app. What the app adds is the page: how it
// opens, what it calls its parts, and how an answer is given.
//
// The one exception is a jkai turn stopped mid-sentence. Its item carries the
// frame the chat draws (`gate`) and is answered the way the chat answers it.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`).

/// Everything waiting on the owner, on a page of its own. `id`: the one a
/// tapped alert was about, which opens as the page does.
struct WaitingRef: Hashable {
    var id: String? = nil

    /// "Autopilot needs you" and "Ready for you" name their build by its page
    /// on the site: `/jkai/develop/<id>`. "Shipped" names one that waits for
    /// nothing, and "Self-improve" a page beside them, not a build: those two
    /// are for the inbox. PURE.
    static func build(_ url: String?, title: String? = nil) -> WaitingRef? {
        guard title != "Shipped", let url, let start = url.range(of: "/jkai/develop/") else { return nil }
        let id = url[start.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "-" }
        // A build's id is a UUID, which always has a digit; a page's name has none.
        return id.contains(where: \.isNumber) ? WaitingRef(id: "build:\(id)") : nil
    }

    /// A question from a turn with no thread, as the site names it: its card is
    /// on this list. PURE.
    static func turn(_ jobId: String?, _ card: String) -> WaitingRef {
        WaitingRef(id: jobId.map { "gate:\($0):\(card)" })
    }
}

/// `GET /api/native/waiting`.
struct WaitingList: Decodable, Equatable {
    /// What is held up. Ideas and what goes together are on the list and never in this.
    let count: Int
    let items: [WaitingItem]
    /// How many more ideas there are than were sent.
    let moreIdeas: Int
    /// What the site could not read: "your builds".
    let missing: [String]

    private enum Key: String, CodingKey { case count, items, moreIdeas, missing }

    init(count: Int, items: [WaitingItem], moreIdeas: Int = 0, missing: [String] = []) {
        self.count = count
        self.items = items
        self.moreIdeas = moreIdeas
        self.missing = missing
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        // One item this build cannot read costs that item, not the list.
        items = try c.decode(Lossy<WaitingItem>.self, forKey: .items).items
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? items.filter { $0.part != .later }.count
        moreIdeas = try c.decodeIfPresent(Int.self, forKey: .moreIdeas) ?? 0
        missing = try c.decodeIfPresent([String].self, forKey: .missing) ?? []
    }

    /// Whether something is still waiting. Nil when this list cannot say: part
    /// of it could not be read. PURE.
    func holds(_ id: String) -> Bool? {
        if items.contains(where: { $0.id == id }) { return true }
        return missing.isEmpty ? false : nil
    }

    private func holding(_ items: [WaitingItem]) -> WaitingList {
        WaitingList(count: items.filter { $0.part != .later }.count, items: items, moreIdeas: moreIdeas, missing: missing)
    }

    /// Only what is held up: what Home, Chat and More go by. PURE.
    var heldUp: WaitingList { holding(items.filter { $0.part != .later }) }

    /// What daydream has put together from different parts of his life, best
    /// first. PURE.
    var joined: [WaitingItem] { items.filter { $0.kind == .joined } }

    /// With these gone. PURE.
    func without(_ ids: Set<String>) -> WaitingList { holding(items.filter { !ids.contains($0.id) }) }

    /// With this one as it is now, where it was. PURE.
    func with(_ item: WaitingItem) -> WaitingList { holding(items.map { $0.id == item.id ? item : $0 }) }

    /// This list, read while `old` was on the page: the ones he has just
    /// answered are no longer on it, and stay where they were until the page
    /// is left. PURE.
    func keeping(_ answered: Set<String>, from old: WaitingList?) -> WaitingList {
        var kept = items
        for (index, item) in (old?.items ?? []).enumerated() where answered.contains(item.id) && !items.contains(where: { $0.id == item.id }) {
            // After whatever it followed, if that is still here.
            let before = old?.items.prefix(index).last { one in kept.contains { $0.id == one.id } }
            let at = before.flatMap { one in kept.firstIndex { $0.id == one.id } }.map { $0 + 1 } ?? 0
            kept.insert(item, at: at)
        }
        return holding(kept)
    }
}

struct WaitingItem: Decodable, Equatable, Identifiable {
    /// `now`: jkai has stopped mid-turn and is holding. `stopped`: something
    /// gave up and will not move until he looks. `later`: for when he likes.
    enum Part: String, Decodable, CaseIterable { case now, stopped, later }

    enum Kind: String, Decodable {
        case approval, plan, question, key, cut, connection, flow, build, fix, note, idea, joined
        /// Something the site has learned to ask since this app was built. Its
        /// words and answers are all here, so it is drawn and answered anyway.
        case other
        init(from decoder: Decoder) throws {
            self = Kind(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
        }
    }

    /// Laid out as the chat's card lays out its own.
    typealias Row = ApprovalGate.Row

    /// The frame the chat draws, for a turn that is stopped.
    struct Gate: Decodable, Equatable {
        let jobId: String
        let key: String
        /// `confirm`, `plan`, `clarify`, `secret_request`.
        let kind: String
        let payload: JSONValue
    }

    /// A page outside the app.
    struct Web: Decodable, Equatable {
        let label: String
        let url: String
    }

    let id: String
    let kind: Kind
    let part: Part
    let title: String
    var detail: String?
    /// When it began to wait, ISO-8601.
    var at: String?
    var rows: [Row]
    var answers: [WaitingAnswer]
    /// jkai is writing something for it: nothing to answer yet, and worth
    /// another look shortly.
    var writing: Bool
    /// What he is reading: sent back, so a yes to a changed thing is refused.
    var version: String?
    var gate: Gate?
    /// Its conversation, its Daydream note, its workflow.
    var thread: String?
    var note: String?
    var flow: String?
    var link: Web?
    /// A new key or password mends it, typed into the private form.
    var form: KeyAsk?

    private enum Key: String, CodingKey { case id, kind, part, title, detail, at, rows, answers, writing, version, gate, thread, note, flow, link, form }

    init(id: String, kind: Kind, part: Part, title: String, detail: String? = nil, at: String? = nil, rows: [Row] = [],
         answers: [WaitingAnswer] = [], writing: Bool = false, version: String? = nil, gate: Gate? = nil, thread: String? = nil, note: String? = nil,
         flow: String? = nil, link: Web? = nil, form: KeyAsk? = nil) {
        self.id = id
        self.kind = kind
        self.part = part
        self.title = title
        self.detail = detail
        self.at = at
        self.rows = rows
        self.answers = answers
        self.writing = writing
        self.version = version
        self.gate = gate
        self.thread = thread
        self.note = note
        self.flow = flow
        self.link = link
        self.form = form
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(Kind.self, forKey: .kind)
        part = try c.decode(Part.self, forKey: .part)
        title = try c.decode(String.self, forKey: .title)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        at = try c.decodeIfPresent(String.self, forKey: .at)
        rows = try c.decodeIfPresent([Row].self, forKey: .rows) ?? []
        answers = try c.decodeIfPresent([WaitingAnswer].self, forKey: .answers) ?? []
        writing = try c.decodeIfPresent(Bool.self, forKey: .writing) ?? false
        version = try c.decodeIfPresent(String.self, forKey: .version)
        gate = try c.decodeIfPresent(Gate.self, forKey: .gate)
        thread = try c.decodeIfPresent(String.self, forKey: .thread)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        flow = try c.decodeIfPresent(String.self, forKey: .flow)
        link = try c.decodeIfPresent(Web.self, forKey: .link)
        // A form this build cannot read leaves the page on the site, which
        // comes with it.
        form = try? c.decodeIfPresent(KeyAsk.self, forKey: .form)
    }

    /// Whether there is anything to open it for. One with nothing but a page
    /// of its own goes straight there.
    var opens: Bool { gate != nil || note != nil || form != nil || !rows.isEmpty || !answers.isEmpty }

    /// The line under the title. Opened, it goes when it is only the start of
    /// something said in full underneath. PURE.
    func line(open: Bool) -> String? {
        guard open, let detail else { return detail }
        if gate != nil { return nil }
        let start = Self.plain(detail.hasSuffix("…") ? String(detail.dropLast()) : detail)
        return rows.contains { Self.plain($0.value).hasPrefix(start) } ? nil : detail
    }

    private static func plain(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// The card the chat would draw for it, when it is a turn that stopped.
    enum Card: Equatable {
        case approval(ApprovalGate)
        case plan(PlanGate)
        case clarify(ClarifyGate)
        case key(KeyAsk)
    }

    var card: Card? {
        guard let gate, let frame = gate.payload.plain as? [String: Any] else { return nil }
        switch gate.kind {
        case "confirm": return ApprovalGate(frame).map(Card.approval)
        case "plan": return PlanGate(frame).map(Card.plan)
        case "clarify": return ClarifyGate(frame).map(Card.clarify)
        case "secret_request": return KeyAsk(frame: frame).map(Card.key)
        default: return nil
        }
    }
}

struct WaitingAnswer: Decodable, Equatable, Identifiable {
    enum Tone: String, Decodable { case yes, no }

    /// What Face ID signs for: the site's own word for this page.
    static let action = "waiting"

    /// An answer that is only a question for jkai: nothing to tell the site.
    static let ask = "ask"

    let op: String
    let label: String
    var tone: Tone?
    /// It needs words: what the empty box says.
    var text: String?
    var faceId: Bool?
    /// What it opens a chat with, once the site has taken the answer.
    var ask: String?
    /// While it is being carried out, when that takes a while.
    var busy: String?

    var id: String { op }

    /// What Face ID signs: which item, which button, which version he was
    /// reading and a fingerprint of anything he typed. The site builds the
    /// same (`waitingSubject`), and both sides' tests hold the same example.
    static func subject(item: String, op: String, version: String?, fingerprint: String?) -> String {
        [item, op, version ?? "-", fingerprint ?? "-"].joined(separator: "/")
    }
}

/// `POST /api/native/waiting/answer`, taken or refused.
struct WaitingReply: Decodable, Equatable {
    /// What is sent. `version`: what he was reading, so a yes to something
    /// that has changed since is refused rather than spent on the new one.
    struct Ask: Encodable {
        let id: String
        let op: String
        var version: String?
        var text: String?
        var presence: PresenceProof?
    }

    /// "Queued for tonight. It stops at a pull request."
    let message: String?
    let error: String?
    /// Set when the refusal is about Face ID.
    let reason: String?
    /// What is there now; `gone` when the site says nothing is.
    let item: WaitingItem?
    let gone: Bool

    private enum Key: String, CodingKey { case message, error, reason, item }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        message = try c.decodeIfPresent(String.self, forKey: .message)
        error = try c.decodeIfPresent(String.self, forKey: .error)
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        item = try c.decodeIfPresent(WaitingItem.self, forKey: .item)
        gone = c.contains(.item) && item == nil
    }
}

enum WaitingWords {
    static let page = "Actions"
    static let together = "Worth more together"

    /// What each part of the page is called.
    static func heading(_ part: WaitingItem.Part) -> String {
        switch part {
        case .now: return "jkai is holding for you"
        case .stopped: return "Stopped until you look"
        case .later: return "When you like"
        }
    }

    /// The top of the page. No list until the site has answered once: before
    /// that, nothing waiting is not something anybody knows. PURE.
    static func sentence(_ list: WaitingList?, answered: Set<String> = [], failed: Bool = false) -> LineSentence {
        guard let list else { return LineSentence(runs: [.init(failed ? "I couldn’t look just now." : "Finding what needs you…")]) }
        let left = list.items.filter { !answered.contains($0.id) }
        let now = left.filter { $0.part == .now }.count, stopped = left.filter { $0.part == .stopped }.count
        let joined = left.filter { $0.kind == .joined }.count
        let later = left.filter { $0.part == .later }.count - joined + list.moreIdeas
        let together: [LineSentence.Run] = joined == 0 ? [] : [.init(" "), .init(things(joined).uppercasedFirst, .strong), .init(" worth seeing together.")]
        var runs: [LineSentence.Run] = []
        if now > 0 {
            runs = [.init("jkai is waiting on "), .init(now == 1 ? "one answer" : "\(now) answers", .bad)]
            if stopped > 0 { runs += [.init(", and "), .init(things(stopped), .strong), .init(stopped == 1 ? " has stopped" : " have stopped")] }
            return LineSentence(runs: runs + [.init(".")] + together)
        }
        if stopped > 0 {
            runs = [.init(things(stopped).uppercasedFirst, .strong), .init(stopped == 1 ? " has stopped until you look." : " have stopped until you look.")]
            return LineSentence(runs: runs + together)
        }
        // Something could not be read, or this is from before the last look
        // failed, so it cannot say there is nothing.
        guard list.missing.isEmpty, !failed else { return LineSentence(runs: [.init("Nothing is waiting on you that I can see.")] + together) }
        runs = [.init("Nothing is waiting on you", .good), .init(".")]
        if joined > 0 { runs += together } else if later > 0 { runs.append(.init(" There’s plenty for when you like.")) }
        return LineSentence(runs: runs)
    }

    /// "I couldn’t read your builds or the ideas just now." Nil when it all came.
    static func missing(_ what: [String]) -> String? {
        guard let last = what.last else { return nil }
        let list = what.count == 1 ? last : what.dropLast().joined(separator: ", ") + " or " + last
        return "I couldn’t read \(list) just now."
    }

    /// The one that is open when the page is: the first thing jkai is holding
    /// for or, with nothing held up at all, the best of what goes together, so
    /// its buttons are there. Anything else is his to open. PURE.
    static func firstOpen(_ list: WaitingList) -> String? {
        if let held = list.items.first(where: { $0.part == .now }) { return held.id }
        return list.count == 0 ? list.joined.first?.id : nil
    }

    /// The row on Home that is always there and opens the page. PURE.
    static func door(_ held: WaitingList?, joined: [WaitingItem], answered: Set<String> = []) -> (detail: String, figure: String?) {
        let together = joined.filter { !answered.contains($0.id) }
        let left = held?.items.filter { $0.part != .later && !answered.contains($0.id) } ?? []
        let count = together.count + left.count
        return (together.first?.title ?? left.first?.title ?? "Everything for you to decide, in one list", count > 0 ? "\(count)" : nil)
    }

    /// What a stopped turn's row is called while its card is open under it:
    /// the card has the question itself at the top. PURE.
    static func title(_ item: WaitingItem, open: Bool) -> String {
        guard open, let card = item.card else { return item.title }
        switch card {
        case .approval: return "jkai needs a yes or no"
        case .plan: return "jkai has a plan"
        case .key(let ask): return ask.changesReach ? "jkai wants to change a key" : "jkai needs a key"
        case .clarify(let gate): return gate.questions.count == 1 ? "jkai has a question" : "jkai has \(gate.questions.count) questions"
        }
    }

    /// How long it has waited: "Now", "4 min", "2 h", "82 days". Nil when the
    /// site did not say. PURE.
    static func age(_ since: Date?, now: Date) -> String? {
        guard let since else { return nil }
        let minutes = Int(max(0, now.timeIntervalSince(since)) / 60)
        if minutes < 1 { return "Now" }
        if minutes < 60 { return "\(minutes) min" }
        if minutes < 1440 { return "\(minutes / 60) h" }
        return minutes < 2880 ? "1 day" : "\(minutes / 1440) days"
    }

    /// What Home, Chat and More say about it. Nil when nothing is held up.
    /// PURE.
    static func summary(_ list: WaitingList?, answered: Set<String> = []) -> HomeBriefing.Waiting? {
        guard let list else { return nil }
        let left = list.items.filter { $0.part != .later && !answered.contains($0.id) }
        guard let first = left.first else { return nil }
        let holding = first.part == .now, flows = left.contains { $0.kind == .flow }
        if left.count == 1 {
            return .init(title: first.title, detail: holding ? "jkai is holding for your answer" : first.detail ?? "Stopped until you look",
                         holding: holding, count: 1, flows: flows)
        }
        return .init(title: "\(left.count) things need you", detail: first.title, holding: holding, count: left.count, flows: flows)
    }

    private static func things(_ n: Int) -> String { n == 1 ? "one thing" : "\(n) things" }
}

extension JSONValue {
    /// As `JSONSerialization` would have read it, for the chat's own card
    /// readers (`ApprovalGate`, `PlanGate`, `ClarifyGate`).
    var plain: Any {
        switch self {
        case .string(let value): return value
        case .number(let value): return value
        case .bool(let value): return value
        case .object(let value): return value.mapValues(\.plain)
        case .array(let value): return value.map(\.plain)
        case .null: return NSNull()
        }
    }
}
