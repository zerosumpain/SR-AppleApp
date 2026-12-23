import Foundation

// Wildmind as one line (John, 2026-12-22, of Home: "i want the same design
// system approach to flow through"), in words.
//
// The valley's page answers how the two of them are, then runs down through
// what they are after, what they have left and how long this life has run.
// Stats is the whole of it. Every figure is the valley's own and every phrase
// is put together here by rule: what the valley does not know is left out,
// never guessed and never a nought.
//
// Foundation only and pure (`scripts/home-check.sh`); the inventions have a
// file of their own, `WildmindThings.swift`.
enum WildmindLine {
    typealias Tone = HomeInsight.Tone
    typealias Run = LineSentence.Run

    // MARK: - Numbers

    /// "3.8", "22", "2,356": a tenth below ten, whole from there up.
    static func number(_ value: Double) -> String {
        let tenth = (value * 10).rounded() / 10
        guard abs(tenth) < 10, tenth != tenth.rounded() else { return HomeBriefing.grouped(Int(value.rounded())) }
        return String(format: "%.1f", tenth)
    }

    /// "3.8 days", "1 day", "22 nights".
    static func amount(_ value: Double, _ unit: String) -> String {
        let shown = number(value)
        return "\(shown) \(shown == "1" && unit.hasSuffix("s") ? String(unit.dropLast()) : unit)"
    }

    /// A whole life: "4,306 days".
    static func days(_ value: Double) -> String {
        value < 1 ? "less than a day" : amount(value.rounded(.down), "days")
    }

    // MARK: - How somebody is

    struct Low: Equatable {
        let words: String
        /// About to kill them.
        let grave: Bool
        let value: Double
    }

    /// What a low reading is called, in the valley's own bands: under 15, and
    /// under 35. Nil from there up.
    static func low(_ key: String, _ value: Double) -> Low? {
        guard value < 35 else { return nil }
        let grave = value < 15
        let words: String
        switch key {
        case "health": words = grave ? "close to death" : "in poor health"
        case "satiety": words = grave ? "starving" : "very hungry"
        case "hydration": words = grave ? "parched" : "thirsty"
        case "energy": words = grave ? "collapsing" : "exhausted"
        case "warmth": words = grave ? "freezing" : "cold"
        case "morale": words = grave ? "in despair" : "low in spirits"
        default: return nil
        }
        return Low(words: words, grave: grave, value: value)
    }

    /// What is wrong with them, the worst first.
    static func lows(_ person: WildmindDigest.Person) -> [Low] {
        guard person.alive else { return [] }
        return person.vitals.compactMap { low($0.key, $0.value) }.sorted { $0.value < $1.value }
    }

    /// Under their name, inside their ring: "Asleep", "Very hungry", "Well".
    static func state(_ person: WildmindDigest.Person) -> String {
        guard person.alive else { return person.died?.left == true ? "Gone" : "Dead" }
        if let worst = lows(person).first { return worst.words.uppercasedFirst }
        if person.asleep { return "Asleep" }
        return person.vitals.isEmpty ? "" : "Well"
    }

    // MARK: - The sentence

    /// "Day 4,306, the longest life yet. Both are well: JKai is sleeping and
    /// Wren is going to the Stone hearth." PURE.
    static func sentence(_ d: WildmindDigest) -> LineSentence {
        guard let life = d.life, !d.people.isEmpty else { return LineSentence(runs: [.init("The valley is quiet.")]) }
        let day = "Day \(HomeBriefing.grouped(d.valley?.day ?? Int(life.days)))"
        let dead = d.people.filter { !$0.alive }, here = d.people.filter(\.alive)
        if life.run.ended {
            return LineSentence(runs: dead.flatMap(death) + ended(life))
        }
        guard !life.stopped else {
            return LineSentence(runs: [.init("The valley is paused", .strong), .init(" at \(day.lowercased()).")] + dead.flatMap { [.init(" ")] + death($0) })
        }
        let open: [Run]
        if let last = before(d) {
            open = [.init("\(day) of a new life", .strong), .init(". The last one ended after \(days(last.days)), when \(end(last)).")]
        } else if life.record, life.best != nil {
            open = [.init(day, .strong), .init(", "), .init("the longest life yet", .strong), .init(".")]
        } else {
            open = [.init(day, .strong), .init(".")]
        }
        return LineSentence(runs: open + dead.flatMap { [.init(" ")] + death($0) } + how(here))
    }

    /// The life before this one, while this one is too young to be the news. A
    /// death is told on the phone, and the next life begins a few minutes
    /// after it: whoever taps the alert has come to hear about the last one.
    private static func before(_ d: WildmindDigest) -> WildmindDigest.Past? {
        guard let life = d.life, life.days < 10 else { return nil }
        return d.lives.last { !$0.current }
    }

    /// "JKai died on day 4,308, of the cold."
    private static func death(_ person: WildmindDigest.Person) -> [Run] {
        let left = person.died?.left == true
        let on = person.died?.day.map { " on day \(HomeBriefing.grouped($0))" } ?? ""
        let of = left ? "" : person.died?.words.map { ", of \($0)" } ?? ""
        return [.init("\(person.name) \(left ? "left the valley" : "died")", .bad), .init("\(on)\(of).")]
    }

    private static func ended(_ life: WildmindDigest.Life) -> [Run] {
        let long = life.record ? " It was the longest life yet, at \(days(life.days))." : " That life lasted \(days(life.days))."
        return [.init(long + (life.run == .betweenLives ? " The next one starts by itself in a few minutes." : ""))]
    }

    /// How the living are, whoever is in trouble first.
    private static func how(_ here: [WildmindDigest.Person]) -> [Run] {
        let wrong = here.map { (person: $0, lows: lows($0)) }.filter { !$0.lows.isEmpty }
        let fine = here.filter { lows($0).isEmpty }
        var runs: [Run] = []
        for (person, lows) in wrong.sorted(by: { $0.lows[0].value < $1.lows[0].value }) {
            let words = FamilyLine.listed(lows.prefix(2).map(\.words))
            runs += [.init(" "), .init("\(person.name) is \(words)", lows[0].grave ? .bad : .strong), .init(".")]
        }
        let doing = fine.compactMap { person in person.doing.map { (name: person.name, does: $0) } }
        let well = wrong.isEmpty && fine.count > 1 && fine.allSatisfy { !$0.vitals.isEmpty }
        if well {
            runs += [.init(" "), .init("Both are well", .good), .init(doing.isEmpty ? "." : ": ")]
        } else if !doing.isEmpty {
            runs.append(.init(" "))
        }
        guard let first = doing.first else { return runs }
        // Side by side at the same thing, as they are every night: said once.
        if doing.count > 1, doing.allSatisfy({ $0.does == first.does }) {
            return runs + [.init("\(well ? "they" : "Both") are \(first.does).")]
        }
        let said = doing.map { "\($0.name) is \($0.does)" }
        // "waiting for light, and Wren is asleep": a comma of its own needs one
        // before the next.
        return runs + [.init((doing.contains { $0.does.contains(",") } ? said.joined(separator: ", and ") : FamilyLine.listed(said)) + ".")]
    }

    /// The same page from the public snapshot, for a valley or a site without
    /// its stats: "Day 412. JKai is walking near Heron Lake and Wren is at
    /// work." PURE.
    static func sentence(_ s: WildmindSnapshot, state: WildmindState) -> LineSentence {
        var runs: [Run] = s.time.day.map { [.init("Day \(HomeBriefing.grouped($0))", .strong), .init(".")] } ?? []
        if let note = WildmindWords.stateNote(state, snapshot: s) {
            return LineSentence(runs: runs + [.init((runs.isEmpty ? "" : " ") + note.uppercasedFirst)])
        }
        let gone = s.people.filter { !$0.alive }.map { "\($0.name) has died" }
        let doing = s.people.filter(\.alive).map { person in
            "\(person.name) is \(person.doing)\(person.near.map { " near \($0)" } ?? "")"
        }
        let all = gone + doing
        guard !all.isEmpty else { return LineSentence(runs: runs.isEmpty ? [.init("The valley is quiet.")] : runs) }
        runs.append(.init((runs.isEmpty ? "" : " ") + FamilyLine.listed(all) + "."))
        return LineSentence(runs: runs)
    }

    // MARK: - The stops

    struct Stop: Equatable, Identifiable {
        enum Kind: Equatable, Hashable {
            /// main or companion.
            case person(String)
            /// food, water or fuel.
            case store(String)
            case record
            /// The newest invention, by its id.
            case newest(String)
        }

        let kind: Kind
        let title: String
        var detail: String? = nil
        var figure: String? = nil
        var tone: Tone = .plain
        var trend: LineTrend? = nil

        var id: String {
            switch kind {
            case .person(let who): return who
            case .store(let key): return key
            case .record: return "record"
            case .newest: return "newest"
            }
        }

        var spoken: String {
            [title, figure, detail].compactMap { $0 }.map { $0.hasSuffix(".") ? String($0.dropLast()) : $0 }.joined(separator: ". ")
        }
    }

    /// The two of them, what they have left, this life, and the newest thing
    /// they made. PURE.
    static func stops(_ d: WildmindDigest) -> [Stop] {
        d.people.map(person) + ["food", "water", "fuel"].compactMap { store($0, d) } + [record(d), newest(d)].compactMap { $0 }
    }

    /// What they are after, and how they feel about it.
    static func person(_ p: WildmindDigest.Person) -> Stop {
        guard p.alive else {
            let left = p.died?.left == true
            return Stop(kind: .person(p.id), title: "\(p.name) \(left ? "left the valley" : "died")",
                        detail: left ? nil : p.died?.words.map { "Of \($0)" },
                        figure: p.died?.day.map { "Day \(HomeBriefing.grouped($0))" }, tone: .bad)
        }
        let goal = p.goal.map { "Goal: \($0)" }
        return Stop(kind: .person(p.id), title: p.name, detail: [p.mood.map { "Feeling \($0.midSentence)" }, goal].compactMap { $0 }.joined(separator: ". "),
                    figure: nil, tone: lows(p).first.map { $0.grave ? .bad : .warn } ?? .plain)
    }

    /// The one who runs out first is the figure; both are in the words. PURE.
    static func store(_ key: String, _ d: WildmindDigest) -> Stop? {
        let all = d.people.filter(\.alive).compactMap { person in person.store(key).map { (name: person.name, store: $0) } }
        guard let label = all.first?.store.label else { return nil }
        let known = all.compactMap { one in one.store.left.map { (name: one.name, store: one.store, left: $0) } }
        guard let least = known.min(by: { $0.left < $1.left }) else {
            return Stop(kind: .store(key), title: label, detail: "How long it will last isn’t known yet")
        }
        let flow = all.allSatisfy(\.store.flow)
        let first = known[0]
        var words = "\(first.name) has \(first.left == 0 ? "none" : amount(first.left, first.store.unit))\(flow ? " in hand" : "")"
        if known.count > 1 {
            // The first one's figure has said what it is in, unless it is none.
            let second = known[1].left
            words += " and \(known[1].name) \(second == 0 ? "none" : first.left == 0 ? amount(second, known[1].store.unit) : number(second))"
        }
        if flow { words += ". There is always more near" }
        return Stop(kind: .store(key), title: label, detail: words, figure: least.left == 0 ? "None" : amount(least.left, least.store.unit),
                    tone: flow ? .plain : tone(least.store.band), trend: trend(least.store.recent))
    }

    static func tone(_ band: WildmindDigest.Band?) -> Tone {
        switch band {
        case .tight?: return .bad
        case .mid?: return .warn
        case .easy?, nil: return .plain
        }
    }

    private static func trend(_ recent: [Double?]) -> LineTrend? {
        let trend = LineTrend.days(recent.compactMap { $0 })
        return trend.drawable ? trend : nil
    }

    /// As many lives as there is room for beside the words.
    static let livesShown = 14

    /// This life against the ones before it. PURE.
    static func record(_ d: WildmindDigest) -> Stop? {
        guard let life = d.life else { return nil }
        let bars = LineTrend.bars(d.lives.suffix(livesShown).map(\.days))
        return Stop(kind: .record, title: "Life \(life.n), day \(HomeBriefing.grouped(d.valley?.day ?? Int(life.days)))", detail: against(life),
                    figure: life.place.map(HomeBriefing.ordinal), trend: bars.drawable ? bars : nil)
    }

    /// "The longest yet. The record before it was 2,356 days."
    static func against(_ life: WildmindDigest.Life) -> String {
        guard let best = life.best else { return "The first life of the line" }
        return life.record ? "The longest yet. The record before it was \(days(best.days))"
            : "The record is \(days(best.days))\(best.life.map { ", in life \($0)" } ?? "")"
    }

    static func newest(_ d: WildmindDigest) -> Stop? {
        guard let made = d.made, let newest = made.newest else { return nil }
        let who = [newest.by, newest.day.map { "day \(HomeBriefing.grouped($0))" }].compactMap { $0 }.joined(separator: ", ")
        return Stop(kind: .newest(newest.id), title: newest.name,
                    detail: ["The newest of \(HomeBriefing.grouped(made.count)) inventions", who.isEmpty ? nil : who.uppercasedFirst].compactMap { $0 }.joined(separator: ". "))
    }

    // MARK: - The ways on

    struct Door: Equatable, Identifiable {
        enum Kind: String, CaseIterable { case stats, inventions, talk, chronicle, map, world }

        let kind: Kind
        let title: String
        let detail: String
        var figure: String? = nil

        var id: String { kind.rawValue }
    }

    /// PURE.
    static func doors(main: String, companion: String, invented: Int?) -> [Door] {
        [
            Door(kind: .stats, title: "Stats", detail: "Both of them side by side, trends, and every life so far"),
            Door(kind: .inventions, title: "Inventions", detail: "What each one is for, how it works and what it changed",
                 figure: invented.map(HomeBriefing.grouped)),
            Door(kind: .talk, title: "Talk", detail: "What \(main) and \(companion) say and think, and your whispers"),
            Door(kind: .chronicle, title: "Chronicle", detail: "Each one’s days, and the diaries they keep"),
            Door(kind: .map, title: "Map", detail: "The land they have seen, and where they are on it"),
            Door(kind: .world, title: "The valley in 3D", detail: "Walk round it, with every panel and the controls"),
        ]
    }

    // MARK: - Stats: side by side

    /// One thing measured for both of them.
    struct Pair: Equatable, Identifiable {
        struct Side: Equatable {
            /// How long its bar is, 0…1.
            let share: Double
            let figure: String
            var tone: Tone = .plain
        }

        let id: String
        let label: String
        let main: Side?
        let companion: Side?

        /// "Fed: JKai 70, Wren 31".
        func spoken(_ names: (main: String, companion: String)) -> String {
            let sides = [main.map { "\(names.main) \($0.figure)" }, companion.map { "\(names.companion) \($0.figure)" }].compactMap { $0 }
            return "\(label): \(sides.isEmpty ? "not known" : sides.joined(separator: ", "))"
        }
    }

    /// How they are now, out of 100. PURE.
    static func vitals(_ d: WildmindDigest) -> [Pair] {
        let a = d.person(WildmindWho.main), b = d.person(WildmindWho.companion)
        func side(_ key: String, _ value: Double?) -> Pair.Side? {
            value.map { v in .init(share: v / 100, figure: String(Int(v.rounded())), tone: low(key, v).map { $0.grave ? .bad : .warn } ?? .plain) }
        }
        var rows: [Pair] = []
        if a?.thriving != nil || b?.thriving != nil {
            rows.append(Pair(id: "thriving", label: "Thriving", main: side("thriving", a?.thriving), companion: side("thriving", b?.thriving)))
        }
        for vital in (a?.vitals.isEmpty == false ? a : b)?.vitals ?? [] {
            rows.append(Pair(id: vital.key, label: vital.label, main: side(vital.key, a?.vital(vital.key)), companion: side(vital.key, b?.vital(vital.key))))
        }
        return rows
    }

    /// Where today has gone so far: the most first, the rest in one row. PURE.
    static func today(_ d: WildmindDigest, limit: Int = 7) -> [Pair] {
        struct Row {
            let id: String
            let label: String
            var main: Double
            var companion: Double
            var both: Double { main + companion }
        }
        let a = d.person(WildmindWho.main)?.today ?? [], b = d.person(WildmindWho.companion)?.today ?? []
        var rows: [Row] = []
        for (one, jkai) in a.map({ ($0, true) }) + b.map({ ($0, false) }) {
            let at = rows.firstIndex { $0.id == one.key } ?? rows.count
            if at == rows.count { rows.append(Row(id: one.key, label: one.label, main: 0, companion: 0)) }
            if jkai { rows[at].main += one.minutes } else { rows[at].companion += one.minutes }
        }
        rows = rows.filter { $0.both > 0 }.sorted { $0.both > $1.both }
        // One left over is a row of its own, not "everything else".
        if rows.count > limit + 1 {
            var rest = Row(id: "rest", label: "Everything else", main: 0, companion: 0)
            for row in rows.dropFirst(limit) {
                rest.main += row.main
                rest.companion += row.companion
            }
            rows = Array(rows.prefix(limit)) + [rest]
        }
        let most = rows.reduce(1) { max($0, $1.main, $1.companion) }
        func side(_ minutes: Double, _ any: Bool) -> Pair.Side? {
            any ? Pair.Side(share: minutes / most, figure: minutes > 0 ? HomeBriefing.hours(minutes / 60) : "None") : nil
        }
        return rows.map { row in
            Pair(id: row.id, label: row.label, main: side(row.main, !a.isEmpty), companion: side(row.companion, !b.isEmpty))
        }
    }

    /// This life's counts. PURE.
    static func totals(_ d: WildmindDigest) -> [Pair] {
        let a = d.person(WildmindWho.main)?.totals ?? [], b = d.person(WildmindWho.companion)?.totals ?? []
        var seen = Set<String>()
        return (a + b).filter { seen.insert($0.key).inserted }.map { total in
            let one = a.first { $0.key == total.key }, two = b.first { $0.key == total.key }
            let most = max(one?.n ?? 0, two?.n ?? 0, 1)
            func side(_ t: WildmindDigest.Total?, _ any: Bool) -> Pair.Side? {
                any ? .init(share: (t?.n ?? 0) / most, figure: count(t?.n ?? 0, key: total.key, unit: total.unit)) : nil
            }
            return Pair(id: total.key, label: total.key == "explored" ? "Ground explored" : total.label, main: side(one, !a.isEmpty), companion: side(two, !b.isEmpty))
        }
    }

    /// The valley counts ground in tiles two metres a side, which nobody can
    /// picture: "1,612 km" walked, "17 ha" seen.
    static func count(_ n: Double, key: String, unit: String) -> String {
        guard unit == "tiles" else { return HomeBriefing.grouped(Int(n.rounded())) }
        return key == "explored" ? "\(number(n * 4 / 10_000)) ha" : "\(number(n * 2 / 1_000)) km"
    }

    /// "17:11", from the valley's clock.
    static func clock(_ d: WildmindDigest) -> String? {
        d.valley?.clock.flatMap { WildmindTalkWords.time(of: $0) }.flatMap { $0.contains(":") ? $0 : nil }
    }

    /// "17:11 in autumn, clear, 14\u{00B0}C": what it is like out there. PURE.
    static func air(_ d: WildmindDigest) -> String? {
        guard let now = d.now else { return nil }
        let when = [clock(d), now.season].compactMap { $0 }.joined(separator: " in ")
        let warm = now.temperature.map { "\(Int($0.rounded()))\u{00B0}C" }
        let parts = [when.isEmpty ? nil : when, now.weather, warm].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ").uppercasedFirst
    }

    /// What one of them has of one thing.
    struct Stock: Equatable, Identifiable {
        /// main or companion.
        let id: String
        let name: String
        let figure: String
        let tone: Tone
        /// "55 portions of berries".
        let held: String?
        let trend: LineTrend?

        var spoken: String { [name, figure, held].compactMap { $0 }.joined(separator: ", ") }
    }

    struct Shelf: Equatable, Identifiable {
        /// food, water or fuel.
        let id: String
        let label: String
        /// Where being short of it is not the same as being in want of it.
        let note: String?
        let stocks: [Stock]
    }

    /// What each of them has put by, thing by thing. PURE.
    static func shelves(_ d: WildmindDigest) -> [Shelf] {
        ["food", "water", "fuel"].compactMap { key in
            let mine = d.people.filter(\.alive).compactMap { person in person.store(key).map { (person: person, store: $0) } }
            guard let first = mine.first?.store else { return nil }
            let stocks = mine.map { one -> Stock in
                let left = one.store.left
                let figure = left.map { $0 == 0 ? "None" : amount($0, one.store.unit) } ?? "Not known"
                return Stock(id: one.person.id, name: one.person.name, figure: figure, tone: first.flow || left == nil ? .plain : tone(one.store.band),
                             held: held(one.store), trend: trend(one.store.recent))
            }
            return Shelf(id: key, label: first.label, note: mine.allSatisfy(\.store.flow) ? "There is always more near" : nil, stocks: stocks)
        }
    }

    private static func held(_ store: WildmindDigest.Store) -> String? {
        guard let held = store.held, held > 0, let of = store.of else { return nil }
        return "\(number(held)) \(of)"
    }

    // MARK: - Stats: trends

    enum Span: String, CaseIterable, Hashable {
        case recent, life

        var label: String { self == .recent ? "Last 30 days" : "This whole life" }
    }

    /// The trends, in the order they are read.
    struct TrendGroup: Equatable, Identifiable {
        let id: String
        let label: String
    }

    static let groups = [
        TrendGroup(id: "body", label: "How they have been"), TrendGroup(id: "stores", label: "What they had put by"),
        TrendGroup(id: "time", label: "Where the days went"), TrendGroup(id: "making", label: "What they made"),
    ]

    /// A point on a chart. A stretch with nothing known ends one run and
    /// starts the next, so the line is broken there rather than drawn across.
    struct Dot: Equatable, Identifiable {
        let day: Double
        let value: Double
        let run: Int

        var id: Double { day }
    }

    static func dots(_ trend: WildmindDigest.Trend, _ who: String, _ span: Span, _ trends: WildmindDigest.Trends) -> [Dot] {
        guard let line = trend.line(who) else { return [] }
        let values = span == .life ? line.life : line.recent
        let days = (span == .life ? trends.life : trends.recent).days
        var run = 0, dots: [Dot] = []
        for (day, value) in zip(days, values) {
            if let value { dots.append(Dot(day: day, value: value, run: run)) } else if dots.last?.run == run { run += 1 }
        }
        return dots
    }

    /// The day nearest to where a finger is on the chart. PURE.
    static func nearest(_ day: Double, _ span: Span, _ trends: WildmindDigest.Trends) -> Double? {
        (span == .life ? trends.life : trends.recent).days.min { abs($0 - day) < abs($1 - day) }
    }

    /// What one of them read on one of the chart's days; nil when nobody knows.
    static func value(_ trend: WildmindDigest.Trend, _ who: String, on day: Double, _ span: Span, _ trends: WildmindDigest.Trends) -> Double? {
        dots(trend, who, span, trends).first { $0.day == day }?.value
    }

    /// "Out of 100 on day 4,291", or the stretch the chart covers.
    static func when(_ day: Double?, _ trend: WildmindDigest.Trend, _ span: Span, _ trends: WildmindDigest.Trends) -> String {
        let days = span == .life ? trends.life : trends.recent
        let of = unit(trend).map { $0 + ", " } ?? ""
        if let day { return "\(of)day \(HomeBriefing.grouped(Int(day)))".uppercasedFirst }
        guard let from = days.days.first, let to = days.days.last else { return unit(trend)?.uppercasedFirst ?? "" }
        return "\(of)days \(HomeBriefing.grouped(Int(from))) to \(HomeBriefing.grouped(Int(to)))".uppercasedFirst
    }

    /// The figure beside a trend: the last day known.
    static func latest(_ trend: WildmindDigest.Trend, _ who: String) -> Double? {
        trend.line(who).flatMap { line in line.recent.last { $0 != nil } ?? line.life.last { $0 != nil } } ?? nil
    }

    /// "81", "3.4 days", "8h 30m".
    static func reading(_ value: Double, _ trend: WildmindDigest.Trend) -> String {
        switch trend.unit {
        case "hours a day": return HomeBriefing.hours(value)
        case "days", "nights": return amount(value, trend.unit)
        default: return trend.places > 0 ? number(value) : HomeBriefing.grouped(Int(value.rounded()))
        }
    }

    /// "Out of 100", "Days", "Hours a day": what the chart's figures are.
    static func unit(_ trend: WildmindDigest.Trend) -> String? {
        trend.unit.isEmpty ? nil : trend.unit.uppercasedFirst
    }

    /// The chart's floor and ceiling: a scale of 100 is drawn whole, a count
    /// from nought, with room over the highest. PURE.
    static func scale(_ trend: WildmindDigest.Trend, _ dots: [Dot]) -> ClosedRange<Double> {
        guard trend.unit != "out of 100" else { return 0...100 }
        let high = dots.map(\.value).max() ?? 1, low = dots.map(\.value).min() ?? 0
        // Inventions over the last thirty days: 145 of 145 is a flat line at
        // the top of a chart from nought, and says nothing.
        if trend.unit.isEmpty, low > 20, high - low < low / 2 { return (low - 1)...(high + 1) }
        return 0...max(1, high * 1.1)
    }

    // MARK: - Stats: every life

    /// What ended the lives before this one, as shares of the commonest.
    struct Ending: Equatable, Identifiable {
        /// "The cold".
        let id: String
        let n: Int
        let share: Double
    }

    static func endings(_ d: WildmindDigest) -> [Ending] {
        let most = Double(d.causes.map(\.n).max() ?? 1)
        return d.causes.filter { $0.n > 0 }.map { Ending(id: $0.words.uppercasedFirst, n: $0.n, share: Double($0.n) / max(1, most)) }
    }

    /// "JKai died of hunger", "Wren left the valley", "Still going". PURE.
    static func end(_ life: WildmindDigest.Past) -> String {
        guard !life.current else { return "Still going" }
        guard let name = life.name else { return "It ended" }
        if life.how == "left" { return "\(name) left the valley" }
        return "\(name) died\(life.words.map { " of \($0)" } ?? "")"
    }

    /// "Life 27: 236 days. JKai died of hunger."
    static func told(_ life: WildmindDigest.Past) -> String {
        "Life \(life.n): \(days(life.days))\(life.current ? " so far" : ""). \(end(life))."
    }

    /// Every life, with how this one ended once it has: the valley writes that
    /// into the line when the next one begins, and says it of the person until
    /// then. PURE.
    static func lives(_ d: WildmindDigest) -> [WildmindDigest.Past] {
        guard d.life?.run.ended == true, let dead = d.people.first(where: { !$0.alive }) else { return d.lives }
        return d.lives.map { life in
            guard life.current else { return life }
            return WildmindDigest.Past(n: life.n, days: life.days, who: dead.id, name: dead.name, how: dead.died?.how, words: dead.died?.words)
        }
    }

    /// Stats' sentence: this life against the others, and what ends them. PURE.
    static func summary(_ d: WildmindDigest) -> LineSentence {
        guard let life = d.life else { return LineSentence(runs: [.init("The valley is quiet.")]) }
        var runs: [Run] = []
        if life.run.ended, let this = lives(d).first(where: { $0.n == life.n }) {
            runs = whole(this, d)
        } else {
            runs = [.init("Life \(life.n) "), .init("is \(days(life.days)) old", .strong)]
            if let last = before(d) { return LineSentence(runs: runs + [.init(". ")] + whole(last, d)) }
            switch life.best {
            case let best? where !life.record: runs.append(.init(". The record is \(days(best.days))."))
            case .some: runs += [.init(", "), .init("the longest yet", .strong), .init(".")]
            case nil: runs.append(.init("."))
            }
        }
        let past = d.lives.filter { !$0.current }.count
        if let worst = d.causes.first, past > 1, worst.n > 1 {
            runs += [.init(" "), .init(worst.words.uppercasedFirst, .strong), .init(" ended \(worst.n) of the \(past) before it.")]
        }
        return LineSentence(runs: runs)
    }

    /// "Life 9 lasted 404 days, the longest of them all, until JKai died of
    /// the cold."
    private static func whole(_ life: WildmindDigest.Past, _ d: WildmindDigest) -> [Run] {
        let longest = d.lives.count > 1 && d.lives.allSatisfy { $0.days <= life.days }
        return [.init("Life \(life.n) lasted "), .init(days(life.days), .strong), .init("\(longest ? ", the longest of them all," : "") until "), .init(end(life), .bad), .init(".")]
    }
}

extension String {
    /// "Uneasy" in the middle of a sentence. An acronym, or JKai, keeps its
    /// capitals; and so does a name written as a title, "Reed Fish Trap",
    /// which would otherwise lose only its first.
    var midSentence: String {
        guard let first, !dropFirst().prefix(1).contains(where: \.isUppercase) else { return self }
        let after = split(separator: " ").dropFirst().filter { !["a", "an", "and", "for", "in", "of", "on", "the", "to", "with"].contains($0) }
        if !after.isEmpty, after.allSatisfy({ $0.first?.isUppercase == true }) { return self }
        return first.lowercased() + dropFirst()
    }
}
