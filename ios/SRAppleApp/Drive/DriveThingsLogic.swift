import Foundation

// The site's one search, as the phone reads it: everything the owner has, as
// names (people, places, organisations) and things (a trip, an email, a file)
// in one shape. SR-Jkai-Core answers `api/jkai/intel/things`; Drive on the site
// and its `/` menu ask the same question. Foundation only, so its tests run
// anywhere.

struct ThingNameRef: Decodable, Equatable, Hashable, Identifiable {
    let id: String
    let name: String
    let group: String
}

struct ThingName: Decodable, Equatable, Hashable, Identifiable {
    let id: String
    let name: String
    let type: String
    let group: String
    let summary: String?
    let things: Int
}

struct ThingPhotos: Decodable, Equatable, Hashable {
    let count: Int
    let assets: [String]
}

struct Thing: Decodable, Equatable, Hashable, Identifiable {
    let ref: String
    let kind: String
    let title: String
    let says: String
    let day: String?
    let until: String?
    let href: String?
    let names: [ThingNameRef]
    let photos: ThingPhotos?
    /// Why it goes with the one being read; only in that list.
    let why: String?

    var id: String { ref }
}

struct ThingTie: Decodable, Equatable, Hashable, Identifiable {
    let id: String
    let label: String
    /// A name's group, or "thing".
    let group: String
    let kind: String?
    let how: String?

    /// A thing says what sort it is, so an email and a trip can be told apart.
    var drawn: String { kind.map { "\(ThingsLogic.word($0)): \(label)" } ?? label }
}

struct ThingCount: Decodable, Equatable, Hashable, Identifiable {
    let kind: String
    let label: String
    let count: Int
    var id: String { kind }
}

struct ThingsFound: Decodable, Equatable {
    let q: String
    let names: [ThingName]
    let kinds: [ThingCount]
    let total: Int
    let things: [Thing]
    let loose: Bool
    let missing: [String]
    /// Emails that say it in their own text, and things about it that do not say
    /// it. Asked for apart, for they take longer.
    var near: [Thing]? = nil
    /// The site can keep to a stretch of days. One that cannot would take no
    /// notice of being asked to, so it is not offered.
    var dates: Bool? = nil
}

struct ThingAbout: Decodable, Equatable {
    let name: ThingName?
    let thing: Thing?
    let ties: [ThingTie]
    let with: [Thing]

    var id: String { name?.id ?? thing?.ref ?? "" }
    var label: String { name?.name ?? thing?.title ?? "" }
    var group: String { name?.group ?? "thing" }
}

/// One thing as it stands where it is kept: an email's own words, or an event's
/// times and place (`?read=`). The site may not have this yet, and then the page
/// tells what the search already knew.
struct ThingRead: Decodable, Equatable {
    struct Message: Decodable, Equatable {
        let from: String
        let to: [String]
        let at: String?
        let text: String
        let cut: Bool
    }
    struct File: Decodable, Equatable, Hashable {
        let name: String
        /// Its id in Drive, when it was kept there.
        let file: String?
    }
    let ref: String
    let kind: String
    let start: String?
    let end: String?
    let allDay: Bool?
    let `where`: String?
    let messages: [Message]?
    let files: [File]?
}

/// Where a thing opens on the phone. `page` is the page of its own any thing
/// has (`DriveThingScreen`); the rest have a better one already.
enum ThingPlace: Equatable {
    case file(String), trip(String), recording(String), chat(String), page
}

/// Where it came from, outside this page.
struct ThingSource: Equatable {
    let label: String
    /// A web address, a path on the site, or the phone's own calendar.
    let link: String
}

enum ThingsLogic {
    static let path = "api/jkai/intel/things"
    static let page = 24
    /// The most that can be picked at once; Core reads no more.
    static let picksMax = 8

    private static let words: [String: String] = [
        "trip": "Trip", "calendar": "Calendar", "photos": "Photos", "email": "Email", "file": "File", "chat": "Chat",
        "note": "Note", "recording": "Recording", "research": "Research", "activity": "Activity", "route": "Route",
        "place": "Place", "project": "Project", "post": "Post", "article": "Saved article", "workflow": "Workflow",
        "build": "Build", "collection": "Collection", "finding": "Daydream", "memory": "Memory",
    ]
    /// A kind this build has not heard of still reads as a word.
    static func word(_ kind: String) -> String { words[kind] ?? kind.prefix(1).uppercased() + kind.dropFirst() }

    static func search(_ q: String, names: [String] = [], any: Bool = false, kind: String? = nil, since: String? = nil, until: String? = nil, from: Int = 0, deeper: Bool = false) -> String {
        var items: [(String, String)] = []
        let words = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty { items.append(("q", String(words.prefix(200)))) }
        if !names.isEmpty { items.append(("names", names.prefix(picksMax).joined(separator: ","))) }
        if any && names.count > 1 { items.append(("match", "any")) }
        if let kind { items.append(("kind", kind)) }
        if let since { items.append(("since", since)) }
        if let until { items.append(("until", until)) }
        items.append(("limit", String(page)))
        if from > 0 { items.append(("from", String(from))) }
        if deeper { items.append(("meaning", "1")) }
        return path + "?" + items.map { "\($0.0)=\(escape($0.1))" }.joined(separator: "&")
    }

    /// A day as the site writes it, "2026-12-26".
    static func day(_ d: Date, zone: TimeZone = .current) -> String { said(d, "yyyy-MM-dd", zone) }

    /// The stretch of days asked for, in words: "since 1 Dec 2026".
    static func stretch(_ since: String?, _ until: String?) -> String? {
        func words(_ day: String) -> String { parts(day).map { "\($0.d) \($0.m) \($0.y)" } ?? day }
        switch (since, until) {
        case let (a?, b?): return a == b ? words(a) : "\(words(a)) to \(words(b))"
        case let (a?, nil): return "since \(words(a))"
        case let (nil, b?): return "up to \(words(b))"
        default: return nil
        }
    }

    /// Whether what was found the slower way is what the filters ask for: the
    /// site looks for that by its words alone.
    static func fits(_ t: Thing, kind: String?, since: String?, until: String?) -> Bool {
        if let kind, t.kind != kind { return false }
        guard since != nil || until != nil else { return true }
        guard let day = t.day?.prefix(10) else { return false }
        let last = t.until?.prefix(10) ?? day
        return last >= (since ?? "") && day <= (until ?? "9999")
    }

    /// "Person, in 12 things".
    static func known(_ n: ThingName) -> String {
        "\(n.group.prefix(1).uppercased() + n.group.dropFirst()), in \(n.things) \(n.things == 1 ? "thing" : "things")"
    }

    /// `me` for the owner.
    static func about(_ id: String) -> String { "\(path)?about=\(escape(id))" }

    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    private static func escape(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }

    static func place(_ t: Thing) -> ThingPlace {
        let id = String(t.ref.drop { $0 != ":" }.dropFirst())
        switch t.kind {
        case "file": return .file(id)
        case "trip": return .trip(id)
        case "recording": return .recording(id)
        case "chat": return .chat(id)
        default: return .page
        }
    }

    static func read(_ ref: String) -> String { "\(path)?read=\(escape(ref))" }
    /// The kinds with more to them where they are kept.
    static func reads(_ t: Thing) -> Bool { t.kind == "email" || t.kind == "calendar" }

    static func source(_ t: Thing, read: ThingRead? = nil, zone: TimeZone = .current) -> ThingSource? {
        if t.kind == "calendar" {
            // The phone's calendar opens at a moment, not at an entry.
            guard let at = moment(read?.allDay == true ? nil : read?.start) ?? noon(t.day, zone) else { return nil }
            return ThingSource(label: "Open in Calendar", link: "calshow:\(Int(at.timeIntervalSinceReferenceDate))")
        }
        guard let href = t.href, !href.isEmpty else { return nil }
        if t.kind == "email" { return ThingSource(label: "Open in Gmail", link: href) }
        return ThingSource(label: href.hasPrefix("/") ? "Open it on the site" : "Open the page", link: href)
    }

    static func moment(_ iso: String?) -> Date? {
        guard let iso else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: iso)
    }

    private static func noon(_ day: String?, _ zone: TimeZone) -> Date? {
        let n = (day ?? "").prefix(10).split(separator: "-").compactMap { Int($0) }
        guard n.count == 3 else { return nil }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c.date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: 12))
    }

    private static func said(_ d: Date, _ format: String, _ zone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = zone
        f.dateFormat = format
        return f.string(from: d)
    }

    /// "Thu 14 Jan 2027, 17:30 to 18:15"; its days alone when it is all day.
    static func times(_ t: Thing, _ read: ThingRead?, zone: TimeZone = .current) -> String {
        guard let read, read.allDay != true, let from = moment(read.start) else { return when(t) }
        let first = said(from, "EEE d MMM yyyy, HH:mm", zone)
        guard let to = moment(read.end), to > from else { return first }
        let same = said(from, "yyyyMMdd", zone) == said(to, "yyyyMMdd", zone)
        return "\(first) to \(said(to, same ? "HH:mm" : "EEE d MMM yyyy, HH:mm", zone))"
    }

    static func sent(_ m: ThingRead.Message, zone: TimeZone = .current) -> String {
        moment(m.at).map { said($0, "EEE d MMM yyyy, HH:mm", zone) } ?? ""
    }

    /// The line the search has for it, less the place once that is shown on its own.
    static func saysBeside(_ t: Thing, _ read: ThingRead?) -> String {
        guard let place = read?.where else { return t.says }
        return t.says.components(separatedBy: " · ").filter { $0 != place }.joined(separator: " · ")
    }

    /// Somewhere to find on a map; a video call's link is not.
    static func map(_ place: String?) -> String? {
        guard let place, !place.isEmpty, !place.contains("://") else { return nil }
        return "https://maps.apple.com/?q=\(escape(place))"
    }

    /// The small picture of a photo in the library; nil for an id that is not one.
    static func thumb(_ asset: String) -> String? {
        UUID(uuidString: asset) == nil ? nil : "api/native/drive/photos/thumb/\(asset)"
    }

    /// The words of a search a pick has not already answered.
    static func wordsLeft(_ q: String, picked: [String]) -> String {
        let names = picked.map { " " + $0.lowercased() }
        return q.split(whereSeparator: \.isWhitespace).filter { w in !names.contains { $0.contains(" " + w.lowercased()) } }.joined(separator: " ")
    }

    /// "11 Feb 2027", or "11 to 15 Feb 2027".
    static func when(_ t: Thing) -> String {
        guard let from = parts(t.day) else { return "" }
        guard let to = parts(t.until), t.until != t.day else { return "\(from.d) \(from.m) \(from.y)" }
        if from.y != to.y { return "\(from.d) \(from.m) \(from.y) to \(to.d) \(to.m) \(to.y)" }
        if from.m != to.m { return "\(from.d) \(from.m) to \(to.d) \(to.m) \(to.y)" }
        return "\(from.d) to \(to.d) \(to.m) \(to.y)"
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]
    private static func parts(_ day: String?) -> (y: Int, m: String, d: Int)? {
        let n = (day ?? "").prefix(10).split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, (1...12).contains(n[1]) else { return nil }
        return (n[0], months[n[1] - 1], n[2])
    }
}

// MARK: - The graph

/// Where each one is drawn. The same placing as Drive's on the site
/// (`src/lib/drive/graph.ts` in SR-Drive), held to it by shared answers in
/// `DriveThingsTests`: what is already drawn never moves. The phone's is the
/// same placing in another `Shape`: taller than wide, with names on two lines.
struct ThingGraph: Equatable {
    /// How a ring is stretched and how much room a name takes.
    struct Shape: Equatable {
        var across: Double
        var down: Double
        /// The first ring tried, and how much further out each next one is.
        var ring: Double
        var further: Double
        /// Letters on a line, lines to a name, and how wide a letter is.
        var letters: Int
        var lines: Int
        var letter: Double
        /// Above the middle of the dot, below it, and for each line after the first.
        var above: Double
        var below: Double
        var line: Double

        /// Drive's on the site.
        static let site = Shape(across: 1.3, down: 1, ring: 130, further: 38, letters: 22, lines: 1, letter: 7.6, above: 17, below: 36, line: 0)
        /// A phone held upright: three names across, at a size to read.
        static let phone = Shape(across: 0.85, down: 1.5, ring: 126, further: 16, letters: 13, lines: 2, letter: 8, above: 19, below: 39, line: 17)
    }

    struct Node: Equatable, Identifiable {
        let id: String
        let label: String
        let group: String
        let x: Double
        let y: Double
        /// The one it was added from; nil for the middle.
        let from: String?
        var opened = false
        /// Ties not drawn yet, once it has been opened.
        var more = 0
    }

    struct Edge: Equatable, Hashable, Identifiable {
        let a: String
        let b: String
        var id: String { "\(a) \(b)" }
    }

    struct Tie: Equatable {
        let id: String
        let label: String
        let group: String
    }

    struct Box: Equatable {
        var x1, y1, x2, y2: Double
        func overlaps(_ b: Box) -> Bool { x1 < b.x2 && b.x1 < x2 && y1 < b.y2 && b.y1 < y2 }
    }

    /// How many are added at a press: enough to be worth it, few enough to read.
    static let step = 8
    /// The middle of a search's graph: the words, which cannot be picked.
    static let words = "search:words"

    private(set) var nodes: [Node]
    private(set) var edges: [Edge] = []
    let shape: Shape

    init(id: String, label: String, group: String, shape: Shape = .phone) {
        self.shape = shape
        nodes = [Node(id: id, label: label, group: group, x: 0, y: 0, from: nil)]
    }

    static func clip(_ s: String, _ max: Int = 22) -> String {
        guard s.utf16.count > max else { return s }
        var out = String(s.prefix(max - 1))
        while out.last?.isWhitespace == true { out.removeLast() }
        return out + "…"
    }

    /// A name as it is drawn: broken between words, and clipped where it still
    /// does not fit.
    static func lines(_ label: String, _ shape: Shape) -> [String] {
        guard shape.lines > 1, label.count > shape.letters else { return [clip(label, shape.letters)] }
        var out: [String] = []
        var rest = label.split(separator: " ").map(String.init)
        while !rest.isEmpty && out.count < shape.lines - 1 {
            var row = rest.removeFirst()
            while let next = rest.first, row.count + 1 + next.count <= shape.letters { row += " " + next; rest.removeFirst() }
            out.append(clip(row, shape.letters))
        }
        if !rest.isEmpty { out.append(clip(rest.joined(separator: " "), shape.letters)) }
        return out
    }

    static func box(x: Double, y: Double, label: String, shape: Shape) -> Box {
        let rows = lines(label, shape)
        let half = Swift.max(30, Double(rows.map(\.utf16.count).max() ?? 0) * shape.letter / 2 + 8)
        return Box(x1: x - half, y1: y - shape.above, x2: x + half, y2: y + shape.below + Double(rows.count - 1) * shape.line)
    }

    func box(_ n: Node) -> Box { Self.box(x: n.x, y: n.y, label: n.label, shape: shape) }

    /// `id` and all it has a line to.
    func around(_ id: String) -> [Node] {
        let near = Set(edges.flatMap { $0.a == id ? [$0.b] : $0.b == id ? [$0.a] : [] } + [id])
        return nodes.filter { near.contains($0.id) }
    }

    /// The room all of these take; nil for none.
    func box(of some: [Node]) -> Box? {
        guard let first = some.first else { return nil }
        return some.dropFirst().reduce(box(first)) { all, n in
            let b = box(n)
            return Box(x1: Swift.min(all.x1, b.x1), y1: Swift.min(all.y1, b.y1), x2: Swift.max(all.x2, b.x2), y2: Swift.max(all.y2, b.y2))
        }
    }

    func node(_ id: String) -> Node? { nodes.first { $0.id == id } }

    private typealias Point = (x: Double, y: Double)

    /// Does the line from p to q pass through this box?
    private static func crosses(_ p: Point, _ q: Point, _ b: Box) -> Bool {
        var t0 = 0.0, t1 = 1.0
        for (o, dir, lo, hi) in [(p.x, q.x - p.x, b.x1, b.x2), (p.y, q.y - p.y, b.y1, b.y2)] {
            if dir == 0 {
                if o < lo || o > hi { return false }
                continue
            }
            let u = (lo - o) / dir, v = (hi - o) / dir
            t0 = Swift.max(t0, Swift.min(u, v))
            t1 = Swift.min(t1, Swift.max(u, v))
            if t0 > t1 { return false }
        }
        return true
    }

    /// Somewhere free near `parent`, nearest first. If no spot keeps every line
    /// clear of every name, the line gives way before the name does.
    private func free(near parent: Node, label: String, want: Double, spread: Double) -> Point {
        let boxes = nodes.map { (id: $0.id, box: box($0)) }
        let at = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let lines: [(Point, Point)] = edges.compactMap { e in
            guard let a = at[e.a], let b = at[e.b] else { return nil }
            return ((a.x, a.y), (b.x, b.y))
        }
        for strict in [true, false] {
            var r = shape.ring
            while r <= (strict ? 700 : 4000) {
                var k = 0
                while Double(k) * 0.14 <= spread {
                    for side in k > 0 ? [1.0, -1.0] : [1.0] {
                        let angle = want + side * Double(k) * 0.14
                        // On the site names are wide and short, so the ring is too.
                        let p: Point = (parent.x + cos(angle) * r * shape.across, parent.y + sin(angle) * r * shape.down)
                        let box = Self.box(x: p.x, y: p.y, label: label, shape: shape)
                        if boxes.contains(where: { box.overlaps($0.box) }) { continue }
                        if strict {
                            if boxes.contains(where: { $0.id != parent.id && Self.crosses((parent.x, parent.y), p, $0.box) }) { continue }
                            if lines.contains(where: { Self.crosses($0.0, $0.1, box) }) { continue }
                        }
                        return p
                    }
                    k += 1
                }
                r += shape.further
            }
        }
        return (parent.x + 4000, parent.y)
    }

    private mutating func line(_ a: String, _ b: String) {
        guard a != b, !edges.contains(where: { ($0.a == a && $0.b == b) || ($0.a == b && $0.b == a) }) else { return }
        edges.append(Edge(a: a, b: b))
    }

    /// `id` opened: up to `step` of its ties not drawn yet are added around it,
    /// and lines drawn to those that are. Gives back how many were added.
    @discardableResult
    mutating func grow(_ id: String, _ ties: [Tie], step: Int = ThingGraph.step) -> [String] {
        guard let i = nodes.firstIndex(where: { $0.id == id }) else { return [] }
        let parent = nodes[i]
        var fresh: [Tie] = []
        var seen: Set<String> = [id]
        for t in ties where seen.insert(t.id).inserted {
            if node(t.id) != nil { line(id, t.id) } else { fresh.append(t) }
        }
        let adding = Array(fresh.prefix(step))
        let from = parent.from.flatMap { node($0) }
        let out = from.map { atan2((parent.y - $0.y) / shape.down, (parent.x - $0.x) / shape.across) } ?? -Double.pi / 2
        for (n, t) in adding.enumerated() {
            let share = Double(n)
            let want: Double
            if from != nil {
                want = out + (adding.count == 1 ? 0 : (share / Double(adding.count - 1) - 0.5) * 2.2)
            } else {
                want = out + share / Double(adding.count) * 2 * Double.pi
            }
            let p = free(near: parent, label: t.label, want: want, spread: from != nil ? 1.6 : Double.pi)
            nodes.append(Node(id: t.id, label: t.label, group: t.group, x: p.x, y: p.y, from: id))
            line(id, t.id)
        }
        nodes[i].opened = true
        nodes[i].more = fresh.count - adding.count
        return adding.map(\.id)
    }

    /// One added from a list leaves the count of what is still to come as it was.
    mutating func add(_ t: Tie, to id: String) {
        let more = node(id)?.more ?? 0
        grow(id, [t], step: 1)
        if let i = nodes.firstIndex(where: { $0.id == id }) { nodes[i].more = more }
    }
}
