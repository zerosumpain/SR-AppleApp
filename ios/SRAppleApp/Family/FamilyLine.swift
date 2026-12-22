import Foundation

// The Family tab as one line (John, 2026-12-22, of Home: "i want the same
// design system approach to flow through").
//
// The sentence is the answer the tab is opened for: who is out and where, and
// who is home. Under it a stop is a place, with whoever is there: people in
// one place are one group, their faces overlapping, as John asked of the cards
// this replaced (2026-10-02). Then what happens next, the diary and
// everybody's usual moves together in time order.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`). `FamilyLineViews.swift` turns the household
// the site sends into these.
enum FamilyLine {
    struct Person: Equatable {
        let subject: String
        let name: String
        var me = false
        /// "walking", "travelling", "on the move"; nil is standing still.
        var moving: String? = nil
        /// "seen 3m ago".
        var seen: String? = nil
        var battery: Int? = nil
        /// Not heard from for two hours, when the Orbit greys them: this is
        /// where they were.
        var lost = false

        var called: String { me ? "You" : name }
    }

    struct Place: Equatable, Identifiable {
        enum Kind: Equatable {
            case home, at, near
            /// Out, and nobody can say where.
            case out
            /// Where the site last heard from them.
            case last
            /// Not sharing, or never seen: nowhere.
            case absent
        }

        let name: String
        let kind: Kind
        let people: [Person]

        var id: String { kind == .absent ? "absent" : name.lowercased() }
        /// Everybody in it on the move: a journey, not a place.
        var moving: Bool { !people.isEmpty && people.allSatisfy { $0.moving != nil } }

        /// "at School", "near Station Road" or, where the site has no place of
        /// its own to name, how far off they are: "2.5 km from home".
        var whereabouts: String {
            name.hasSuffix(" from home") ? name : "\(kind == .near ? "near" : "at") \(name)"
        }

        /// Whoever is here now, and whoever was when they were last heard from.
        var here: Place { Place(name: name, kind: kind, people: people.filter { !$0.lost }) }
        var gone: Place { Place(name: kind == .home ? "home" : name, kind: .last, people: people.filter(\.lost)) }
    }

    // MARK: - The sentence

    /// "Sam is at School and Robin is travelling. You’re home." PURE.
    ///
    /// Where somebody was last is not where they are: they are named only when
    /// nobody else is out, and otherwise left to their stop. That goes for
    /// home too: "Everyone is home" is never nine hours old.
    static func sentence(_ places: [Place]) -> LineSentence {
        let placed = places.filter { $0.kind != .absent && !$0.people.isEmpty }
        let here = placed.filter { $0.kind != .last }.map(\.here).filter { !$0.people.isEmpty }
        let lost = placed.map { $0.kind == .last ? $0 : $0.gone }.filter { !$0.people.isEmpty }
        let home = here.first { $0.kind == .home }?.people ?? []
        let away = here.filter { $0.kind != .home }
        let named = away.isEmpty ? lost : away
        // Nobody speaks for these: not sharing, or lost and not named.
        let unknown = places.filter { $0.kind == .absent }.reduce(0) { $0 + $1.people.count }
            + (away.isEmpty ? 0 : lost.reduce(0) { $0 + $1.people.count })
        guard !placed.isEmpty else { return LineSentence(runs: [.init("Nobody is sharing a place yet.")]) }
        guard !named.isEmpty else {
            guard home.count > 1 else { return LineSentence(runs: [.init("\(being(home)) home", .strong), .init(".")]) }
            return LineSentence(runs: [.init(unknown == 0 ? "Everyone is home" : "Everyone sharing is home", .strong), .init(".")])
        }
        return LineSentence(runs: out(named, everyone: home.isEmpty && unknown == 0) + [.init(".")] + indoors(home, unknown: unknown))
    }

    private static func out(_ away: [Place], everyone: Bool) -> [LineSentence.Run] {
        let people = away.flatMap(\.people), lost = away[0].kind == .last
        if away.count == 1, everyone, people.count > 1, !away[0].moving, away[0].kind != .out {
            return [.init("Everyone \(lost ? "was last" : "is") \(away[0].whereabouts)", .strong)]
        }
        if away.count <= 2 {
            return [.init(phrase(away[0]), .strong)] + (away.count == 2 ? [.init(" and "), .init(phrase(away[1]), .strong)] : [])
        }
        // Three places are a list nobody reads: the line under it has them.
        let who = people.count <= 3 ? listed(people.map(\.called)) : "\(people.count) people"
        return [.init(lost ? "\(who) have been quiet for a while" : "\(who) are out", .strong)]
    }

    private static func indoors(_ home: [Person], unknown: Int) -> [LineSentence.Run] {
        switch home.count {
        case 0: return []
        case 1: return [.init(" \(being(home)) home.")]
        default:
            // "Everyone else" would be a claim about somebody unknown.
            if unknown == 0 { return [.init(" Everyone else is home.")] }
            return [.init(home.count <= 3 ? " \(listed(home.map(\.called))) are home." : " \(home.count) are home.")]
        }
    }

    /// "Sam is at School", "You’re at Work", "Robin and Jo are travelling".
    private static func phrase(_ place: Place) -> String {
        if place.moving {
            let ways = Set(place.people.compactMap(\.moving))
            return "\(being(place.people)) \(ways.count == 1 ? ways.first ?? "on the move" : "on the move")"
        }
        switch place.kind {
        case .out, .absent: return "\(being(place.people)) out"
        case .last:
            let you = place.people.count > 1 || place.people.first?.me == true
            return "\(listed(place.people.map(\.called))) \(you ? "were" : "was") last \(place.whereabouts)"
        case .home, .at, .near: return "\(being(place.people)) \(place.whereabouts)"
        }
    }

    /// "Sam is", "You’re", "You and Jo are".
    private static func being(_ people: [Person]) -> String {
        guard people.count == 1, let one = people.first else { return "\(listed(people.map(\.called))) are" }
        return one.me ? "You’re" : "\(one.name) is"
    }

    /// "You, Jo and Casey".
    static func listed(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    // MARK: - A place

    /// "seen 12m ago", from the site's "Location 12m ago". PURE.
    static func seen(_ said: String?) -> String? {
        guard let said, let first = said.first else { return nil }
        let text = first.lowercased() + said.dropFirst()
        return text.hasPrefix("location ") ? "seen " + text.dropFirst("location ".count) : text
    }

    /// Under a place's name: who, and for one person how they are. A battery
    /// is only worth the room when it is about to matter. PURE.
    static func detail(_ place: Place) -> String {
        guard place.people.count == 1, let one = place.people.first else { return listed(place.people.map(\.called)) }
        let battery = one.battery.flatMap { $0 <= 20 ? "\($0)% battery" : nil }
        return [one.called, one.moving, one.seen, battery].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: - What happens next

    /// Somebody's next likely move, with its times already said as clocks.
    struct Move: Equatable {
        let name: String
        var me = false
        let to: String
        /// On the way there now.
        var arriving = false
        let leave: String
        let from: String
        let until: String
        /// Their usual time to leave has gone by.
        var due = false
        /// "11 of 18 weekdays", "4 similar trips": what the guess stands on.
        let stands: String
    }

    struct Words: Equatable {
        let title: String
        let detail: String
        let figure: String
        var tone: HomeInsight.Tone = .plain
    }

    /// In the words Home uses for the same move. PURE.
    static func words(_ m: Move) -> Words {
        let home = m.to.lowercased() == "home"
        let basis = m.stands.hasSuffix("trips") ? "from \(m.stands)" : "as on \(m.stands)"
        let who = m.me ? "You" : m.name
        if m.arriving {
            let gets = m.me ? "get" : "gets"
            return Words(title: home ? "\(who) \(gets) home" : "\(who) \(gets) to \(m.to)",
                         detail: "On the way. There by \(m.until), \(basis)", figure: m.from)
        }
        let title = home ? "\(who) \(m.me ? "head" : "heads") home" : "\(who) \(m.me ? "leave" : "leaves") for \(m.to)"
        if m.due { return Words(title: title, detail: "Usually \(m.leave), \(basis)", figure: "Due", tone: .warn) }
        return Words(title: title, detail: "\(home ? "Back" : "There") \(m.from) to \(m.until), \(basis)", figure: m.leave)
    }

    /// "Robin at Leisure Centre, starts 16:45". PURE.
    static func diary(who: [String], place: String, starts: String) -> String {
        let somewhere = place.isEmpty ? nil : place
        let whose = who.isEmpty ? nil : listed(who)
        let lead = [whose, somewhere].compactMap { $0 }.joined(separator: " at ")
        return lead.isEmpty ? "Starts \(starts)" : "\(lead), starts \(starts)"
    }
}
