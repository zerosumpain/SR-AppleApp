import Foundation

// What the pages about routes say: the ones saved, one being planned, and what
// any of them would be for you. That last is worked out here, from the outings
// this phone has been sent: how long it would take at your own pace, how far
// and how steep it is beside what you do, what it would make of the week, and
// the last one like it. Each says what it was worked out from, and is left out
// where that is too little. PURE, Foundation only.
enum RouteLine {
    /// A route, as far as its words need it. `sport` is `Sport.key`.
    struct Route: Equatable {
        var sport = "walk"
        var metres: Double
        var climb: Double? = nil
        /// What the site allows for it.
        var seconds: Double? = nil
    }

    /// An outing that has been done.
    struct Past: Equatable {
        let id: String
        var sport = "walk"
        let day: ReadWords.Day
        let metres: Double
        let seconds: Double
        var climb: Double? = nil
    }

    /// The outings there are to put a route beside.
    struct Log: Equatable {
        /// Newest first.
        var outings: [Past]
        /// All there have ever been, rather than the newest few hundred.
        var whole = false
        /// They came. Without them there is no saying there are too few.
        var known = true
        let today: ReadWords.Day

        /// Those of one sport that went far enough to have a pace.
        func of(_ sport: String) -> [Past] {
            outings.filter { $0.sport == sport && $0.metres >= 400 && $0.seconds > 0 }
        }

        func ago(_ past: Past) -> Int { today.number - past.day.number }

        /// Nothing is missing from the last so many days.
        func covers(_ days: Int) -> Bool { whole || (outings.map { ago($0) }.max() ?? 0) >= days }
    }

    /// How many days "lately" is.
    static let lately = 90
    /// Fewer outings than this say nothing about another.
    static let few = 4
    /// How far either side of a distance is still about that far.
    static let about = 0.2

    // MARK: - How long

    struct Pace: Equatable {
        /// Seconds to the kilometre: all of their time over all of their
        /// distance, so a long one counts for more than a short one.
        let perKm: Double
        let outings: Int
        /// What the middle half of them went at, where there are enough.
        var half: ClosedRange<Double>? = nil

        func seconds(over metres: Double) -> Double { perKm * metres / 1000 }
    }

    /// The pace of one sport between two times ago, in days.
    static func pace(_ sport: String, _ log: Log, from: Int = 0, to: Int = lately) -> Pace? {
        let own = log.of(sport).filter { (from..<to).contains(log.ago($0)) }
        guard own.count >= few else { return nil }
        let seconds = own.reduce(0) { $0 + $1.seconds }, metres = own.reduce(0) { $0 + $1.metres }
        let perKm = seconds / metres * 1000
        let each = own.map { $0.seconds / $0.metres * 1000 }.sorted()
        let half = part(each, 0.25)...part(each, 0.75)
        return Pace(perKm: perKm, outings: own.count, half: own.count >= 8 && half.contains(perKm) ? half : nil)
    }

    /// How long a route would take: at your own pace where there is one, or
    /// what the site allows.
    static func takes(_ route: Route, _ log: Log) -> (seconds: Double, own: Bool)? {
        if let pace = pace(route.sport, log) { return (pace.seconds(over: route.metres), true) }
        guard let seconds = route.seconds, seconds > 0 else { return nil }
        return (seconds, false)
    }

    /// "1h 34m": to the minute, which is closer than anybody walks to.
    static func hours(_ seconds: Double) -> String { ReadWords.figure(seconds / 3600, .hours) }

    static func time(_ route: Route, _ log: Log) -> ReadStop? {
        let some = plural(route.sport), all = log.covers(lately)
        guard let pace = pace(route.sport, log) else {
            guard let seconds = route.seconds, seconds > 0 else { return nil }
            let short = ". There are too few \(some) \(all ? "in the last three months" : among(log)) to go by your own \(going(route.sport))"
            return ReadStop(key: "time", title: "How long", detail: "What the site allows for it" + (log.known ? short : ""), figure: hours(seconds))
        }
        let own = hours(pace.seconds(over: route.metres))
        let which = all ? "\(pace.outings) \(some) in the last three months" : "your last \(pace.outings) \(some)"
        var detail = "At \(rate(pace.perKm, route.sport)), your \(going(route.sport)) over \(which)"
        if let half = pace.half {
            let low = hours(half.lowerBound * route.metres / 1000), high = hours(half.upperBound * route.metres / 1000)
            if low != high { detail += ". Half of them would put it between \(low) and \(high)" }
        }
        if let seconds = route.seconds, seconds > 0, hours(seconds) != own { detail += ". The site allows \(hours(seconds))" }
        return ReadStop(key: "time", title: "How long for you", detail: detail, figure: own)
    }

    /// How that pace has been going: the last few of them, and the three months
    /// before for as long as there is a log of them.
    static func lately(_ sport: String, _ log: Log) -> ReadStop? {
        guard let now = pace(sport, log), log.covers(lately * 2), let before = pace(sport, log, from: lately, to: lately * 2) else { return nil }
        let change = now.perKm / before.perKm - 1
        let detail: String
        if abs(change) < 0.015 {
            detail = "Level with the three months before"
        } else {
            detail = "\(change < 0 ? "Quicker" : "Slower") than the three months before, at \(rate(before.perKm, sport))"
        }
        // Quicker upwards, oldest first.
        let speeds = log.of(sport).filter { (0..<lately).contains(log.ago($0)) }.sorted { log.ago($0) < log.ago($1) }
            .prefix(12).map { $0.metres / $0.seconds }
        return ReadStop(key: "pace", title: "Your \(going(sport)) lately", detail: detail, figure: rate(now.perKm, sport),
                        trend: .init(kind: "days", values: Array(speeds.reversed())))
    }

    // MARK: - How far

    /// Where it comes among the outings of its sport, by how far they went.
    static func place(_ route: Route, _ log: Log) -> OutingRead.Place? {
        let own = log.of(route.sport).map(\.metres).sorted(), some = plural(route.sport)
        guard own.count >= few, let least = own.first, let most = own.last else { return nil }
        let under = own.filter { $0 < route.metres }.count, over = own.filter { $0 > route.metres }.count
        let at = (Double(under) + Double(own.count - under - over) / 2) / Double(own.count)
        let all = "your \(log.whole ? "" : "last ")\(HomeBriefing.grouped(own.count)) \(some)"
        let detail: String
        if under == own.count {
            detail = "Further than any of \(all)"
        } else if over == own.count {
            detail = "Shorter than any of \(all)"
        } else {
            detail = at >= 0.5 ? "Further than \(under) of \(all)" : "Shorter than \(over) of \(all)"
        }
        return OutingRead.Place(key: "distance", title: "Beside your \(some)", figure: far(route.metres), detail: detail, tone: .plain, place: at,
                                low: total(least), high: total(most), middle: total(part(own, 0.5)))
    }

    struct Like: Equatable {
        /// "The last about this far"
        let heading: String
        let outing: Past
        let words: String
    }

    /// The last of them about this far; or, where none has been, the nearest.
    static func like(_ route: Route, _ log: Log) -> Like? {
        let own = log.of(route.sport), all = "your \(log.whole ? "" : "last ")\(HomeBriefing.grouped(own.count)) \(plural(route.sport))"
        func out(_ past: Past) -> Double { abs(past.metres - route.metres) }
        let alike = own.filter { out($0) <= route.metres * about }.sorted { log.ago($0) < log.ago($1) }
        if let last = alike.first {
            let when = ago(log.ago(last))
            var words = "That was \(when)."
            if own.count >= few {
                words = alike.count == 1 ? "One of \(all) was about this far, \(when)."
                    : "\(number(alike.count)) of \(all) were about this far, the last of them \(when)."
                if alike.count >= few { words += " They usually took \(hours(part(alike.map(\.seconds).sorted(), 0.5)))." }
            }
            return Like(heading: "The last about this far", outing: last, words: words)
        }
        guard own.count >= few, let nearest = own.min(by: { out($0) == out($1) ? log.ago($0) < log.ago($1) : out($0) < out($1) }) else { return nil }
        return Like(heading: "The nearest to it", outing: nearest, words: "None of \(all) was about this far.")
    }

    /// "12 days ago"
    static func ago(_ days: Int) -> String {
        switch days {
        case ..<1: return "today"
        case 1: return "yesterday"
        case ..<14: return "\(days) days ago"
        case ..<60: return "\(days / 7) weeks ago"
        case ..<730: return "\(days / 30) months ago"
        default: return "\(days / 365) years ago"
        }
    }

    // MARK: - How steep

    /// The planner's own words for climb to the kilometre
    /// (`RoutePlanner.Climb.nearest`).
    enum Ground: String { case flat, rolling, hilly }

    static func perKm(_ route: Route) -> Double? {
        guard let climb = route.climb, route.metres > 0 else { return nil }
        return climb / route.metres * 1000
    }

    static func ground(_ route: Route) -> Ground? {
        perKm(route).map { $0 < 10 ? .flat : $0 < 22 ? .rolling : .hilly }
    }

    /// Metres of climb to the kilometre in one sport lately, from the outings
    /// that had their heights measured.
    static func usualClimb(_ sport: String, _ log: Log) -> Double? {
        let own = log.of(sport).filter { $0.climb != nil && (0..<lately).contains(log.ago($0)) }
        guard own.count >= few else { return nil }
        return own.reduce(0) { $0 + ($1.climb ?? 0) } / own.reduce(0) { $0 + $1.metres } * 1000
    }

    /// How much climb there is, and how that is beside what you have had.
    /// `headed`: the page has opened on the first of those, and only the second
    /// is left to say.
    static func climb(_ route: Route, _ log: Log, headed: Bool = false) -> ReadStop? {
        guard let up = route.climb, let per = perKm(route), let ground = ground(route) else { return nil }
        let usual = usualClimb(route.sport, log), lately = "your \(plural(route.sport)) lately have had"
        // Beside the usual: nought is about as much, and more is hillier.
        let beside = usual.map { usual in abs(per - usual) < max(3, usual * 0.2) ? 0 : per - usual }
        if headed {
            guard let usual, let beside else { return nil }
            return ReadStop(key: "climb", title: beside == 0 ? "As much climb as usual" : beside > 0 ? "Hillier than usual" : "Flatter than usual",
                            detail: "\(whole(per)) m of climb to the kilometre, and \(lately) \(whole(usual))")
        }
        var detail = "\(ground.rawValue.uppercasedFirst) ground, \(whole(per)) m to the kilometre"
        if let usual, let beside {
            detail += ". \(lately.uppercasedFirst) \(whole(usual)), so this is \(beside == 0 ? "much as" : beside > 0 ? "hillier than" : "flatter than") usual"
        }
        return ReadStop(key: "climb", title: "How much climb", detail: detail, figure: ReadWords.figure(up, .metres))
    }

    // MARK: - The week it would make

    /// What it would bring the last seven days to, beside what the sport has
    /// averaged and the last week that came to as much.
    static func week(_ route: Route, _ log: Log) -> ReadStop? {
        let own = log.of(route.sport), some = plural(route.sport), weeks = 8, span = 7 * (weeks + 1)
        func metres(_ days: Range<Int>) -> Double { own.filter { days.contains(log.ago($0)) }.reduce(0) { $0 + $1.metres } }
        guard log.covers(span), own.filter({ (7..<span).contains(log.ago($0)) }).count >= few else { return nil }
        let now = metres(0..<7), each = metres(7..<span) / Double(weeks), with = now + route.metres
        var detail = now > 0 ? "On top of \(total(now)) of \(some) in the last seven days" : "With no \(some) in the last seven days"
        detail += ". Your \(some) have averaged \(total(each)) a week lately"
        let oldest = own.map { log.ago($0) }.max() ?? 0
        if let end = (7...max(7, oldest)).first(where: { metres($0..<($0 + 7)) >= with }) {
            let last = ReadWords.Day(number: log.today.number - end)
            detail += ", and you last did as much in the week to \(ReadWords.dayMonth(last))\(last.year == log.today.year ? "" : " \(last.year)")"
        } else if log.whole {
            detail += ", so this would be your biggest yet"
        } else {
            let first = ReadWords.Day(number: log.today.number - (log.outings.map { log.ago($0) }.max() ?? oldest))
            detail += ", and nothing since \(ReadWords.months[first.month - 1])\(first.year == log.today.year ? "" : " \(first.year)") has come to as much"
        }
        return ReadStop(key: "week", title: "Your week with it", detail: detail, figure: total(with))
    }

    // MARK: - The light

    /// When to be off by to be back in the light. `sunset` is by the clock and
    /// `hours` is how long the sun is up, both in hours.
    static func light(sunset: Double, hours light: Double, takes seconds: Double, loop: Bool, tomorrow: Bool = false) -> ReadStop? {
        let long = seconds / 3600, title = "Before dark" + (tomorrow ? " tomorrow" : "")
        guard long < light else {
            return ReadStop(key: "light", title: title, detail: "There is \(ReadWords.figure(light, .hours)) of daylight\(tomorrow ? "" : " today"), and this would take longer")
        }
        // Earlier rather than later: a pace is not a promise.
        let off = ((sunset - long) * 12).rounded(.down) / 12
        return ReadStop(key: "light", title: title, detail: "The latest to set off and be \(loop ? "back" : "there") by sunset, which is \(ReadWords.clock(sunset))",
                        figure: ReadWords.clock(off))
    }

    // MARK: - One of them

    /// "A rolling 8.04 km walk, about 1h 34m at your pace. Further than you
    /// usually go."
    static func one(_ route: Route, _ log: Log) -> LineSentence {
        let what = named(far(route.metres), ground(route), route.sport)
        var runs: [LineSentence.Run] = [.init(article(what) + " "), .init(what, .strong)]
        if let takes = takes(route, log) {
            runs.append(.init(", about "))
            runs.append(.init(hours(takes.seconds), .strong))
            if takes.own { runs.append(.init(" at your \(going(route.sport))")) }
        }
        runs.append(.init("."))
        // How many of them it is further than is further down (`place`).
        switch place(route, log)?.place {
        case nil: break
        case 1? where log.whole: runs.append(.init(" It would be your furthest \(OutingLine.noun(route.sport)) yet."))
        case let at? where at >= 0.75: runs.append(.init(" Further than you usually go."))
        case let at? where at <= 0.25: runs.append(.init(" Shorter than you usually go."))
        default: runs.append(.init(" About as far as you usually go."))
        }
        return LineSentence(runs: runs)
    }

    /// "An" before a number that starts with the sound of one: 8, 11, 18, 80.
    static func article(_ words: String) -> String {
        if words.hasPrefix("8") { return "An" }
        let number = words.prefix { $0.isNumber }
        if number == "11" || number == "18" { return "An" }
        return "aeiou".contains(words.prefix(1).lowercased()) && !words.isEmpty ? "An" : "A"
    }

    // MARK: - The saved ones

    static func saved(_ routes: [Route], offline: Int) -> LineSentence {
        guard let longest = routes.max(by: { $0.metres < $1.metres }) else {
            return LineSentence(runs: [.init("No routes saved yet.", .strong), .init(" Plan one, or keep one that is already waymarked near you.")])
        }
        var runs: [LineSentence.Run] = [.init("\(OutingLine.count(routes.count, "route")) saved", .strong)]
        if routes.count == 1 {
            let what = named(far(longest.metres), nil, longest.sport)
            runs.append(.init(", \(article(what).lowercased()) \(what)."))
        } else {
            runs.append(.init(", the longest "))
            runs.append(.init(far(longest.metres), .strong))
            runs.append(.init("."))
        }
        if offline > 0 {
            let who = routes.count == 1 ? "It works" : offline >= routes.count ? "They all work" : "\(number(offline)) of them \(offline == 1 ? "works" : "work")"
            runs.append(.init(" \(who) with no signal."))
        }
        return LineSentence(runs: runs)
    }

    /// Under its name in the list: "Walk, 96 m up, about 1h 34m at your pace.
    /// Works with no signal".
    static func row(_ route: Route, _ log: Log, published: Bool, offline: Bool) -> String {
        let what = [OutingLine.noun(route.sport).uppercasedFirst] + figures(route, log)
        return [what.joined(separator: ", "), published ? "Published route" : "", offline ? "Works with no signal" : ""]
            .filter { !$0.isEmpty }.joined(separator: ". ")
    }

    /// The list did not come. A route with its map on the phone needs nothing
    /// from the site.
    static func unanswered(offline: Int) -> LineSentence {
        let rest = offline == 0 ? "Nothing is lost. Try again in a moment."
            : offline == 1 ? "The one with its map on this iPhone still opens."
            : "The \(number(offline).lowercased()) with maps on this iPhone still open."
        return LineSentence(runs: [.init("Your routes didn\u{2019}t come.", .bad), .init(" \(rest)")])
    }

    /// The picture of how far each of them is, read out.
    static func aloud(_ routes: [(name: String, metres: Double?)]) -> String {
        let known = routes.compactMap { route in route.metres.map { "\(route.name), \(far($0))" } }, most = 8
        return known.prefix(most).joined(separator: ". ") + (known.count > most ? ". And \(known.count - most) more" : "")
    }

    // MARK: - Planning one

    /// The form, as far as its sentence needs it.
    struct Ask: Equatable {
        var sport = "walk"
        /// Round and back, rather than from one place to another.
        var loop = true
        var km = 5.0
        var ground: Ground? = nil
        /// "Your location", "the pin", or a place by its name.
        var from: String? = nil
        var to: String? = nil
        /// The phone is being asked where it is.
        var finding = false
    }

    static func asking(_ ask: Ask, _ log: Log) -> LineSentence {
        guard ask.from != nil || !ask.finding else { return LineSentence(runs: [.init("Finding where you are.")]) }
        let what = named(ask.loop ? short(ask.km) : nil, ask.ground, ask.sport), tap = "wherever you tap on the map"
        let from = ask.from.map { $0 == "Your location" ? "your location" : $0 }
        var runs: [LineSentence.Run] = [.init(article(what) + " "), .init(what, .strong)]
        if ask.loop {
            runs.append(.init(from.map { ", out from \($0) and round again." } ?? ", from \(tap)."))
            if let pace = pace(ask.sport, log), from != nil {
                runs.append(.init(" About "))
                runs.append(.init(hours(pace.seconds(over: ask.km * 1000)), .strong))
                runs.append(.init(" at your \(going(ask.sport))."))
            }
        } else {
            runs.append(.init(", from \(from ?? tap) to \(ask.to ?? (from == nil ? "somewhere else on it" : tap))."))
        }
        return LineSentence(runs: runs)
    }

    /// Under how far: what the site thought of asking for, and why. `words`
    /// are the site's, and are about its own distance and no other.
    static func suggested(_ words: String?, km: Double?, asked: Double) -> String? {
        guard let words = words.map(bare), !words.isEmpty, let km else { return nil }
        return abs(km - asked) < 0.05 ? words : "\(short(km)) was suggested. \(words)"
    }

    /// The same, and where the distance asked for sits among what you do.
    static func asked(_ ask: Ask, _ log: Log, words: String?, suggested km: Double?) -> String? {
        let all = [suggested(words, km: km, asked: ask.km), place(.init(sport: ask.sport, metres: ask.km * 1000), log)?.detail].compactMap { $0 }
        return all.isEmpty ? nil : all.joined(separator: ". ")
    }

    /// Over the button that plans it.
    static func ready(_ ask: Ask, planning: Bool) -> (title: String, detail: String) {
        if planning { return ("Planning it", "This can take up to a minute") }
        if ask.from == nil, ask.finding { return ("Not ready yet", "It is still finding where you are") }
        if let needs = needs(ask) { return ("Not ready yet", needs) }
        return ("Ready to plan", "Up to three to pick from, in up to a minute. Nothing is saved until you keep one")
    }

    /// What Plan is waiting for; nil once it can be pressed.
    static func needs(_ ask: Ask) -> String? {
        guard ask.from != nil else { return "It needs somewhere to start. Tap the map to place it" }
        return ask.loop || ask.to != nil ? nil : "It needs somewhere to finish. Tap the map to place it"
    }

    /// Where it goes from and to, and which of them a tap on the map moves.
    static func pins(_ ask: Ask, finish: Bool) -> String {
        guard ask.from != nil || !ask.finding else { return "Finding where you are" }
        let from = ask.from.map { $0 == "Your location" ? "your location" : $0 }
        guard !ask.loop else {
            return from.map { "From \($0). Tap the map to start somewhere else" } ?? "Nowhere yet. Tap the map to place it"
        }
        let tap = finish ? "Tap the map to \(ask.to == nil ? "place" : "move") the finish" : "Tap the map to \(from == nil ? "place" : "move") the start"
        let ends = [from.map { "from \($0)" }, ask.to.map { "to \($0)" }].compactMap { $0 }
        return ends.isEmpty ? tap : "\(ends.joined(separator: " ").uppercasedFirst). \(tap)"
    }

    /// Under how hilly: what is asked for, beside what you have had.
    static func hills(_ perKm: Double?, _ sport: String, _ log: Log) -> String {
        let asked = perKm.map { "About \(whole($0)) m of climb to the kilometre" } ?? "Whatever the ground gives"
        guard let usual = usualClimb(sport, log) else { return asked }
        return "\(asked). Your \(plural(sport)) lately have had \(whole(usual))" + (perKm == nil ? " m to the kilometre" : "")
    }

    /// What came back, by how far each is.
    static func planned(_ metres: [Double], loop: Bool) -> LineSentence {
        let round = loop ? "round" : "there"
        guard let least = metres.min(), let most = metres.max() else {
            return LineSentence(runs: [.init("No way \(round) came back.", .strong), .init(" Change what you asked for and try again.")])
        }
        var runs: [LineSentence.Run] = [.init("\(OutingLine.count(metres.count, "way")) \(round)", .strong)]
        if metres.count == 1 {
            runs.append(.init(", \(far(least))."))
        } else {
            runs.append(.init(far(least) == far(most) ? ", each about \(far(least))." : ", between \(far(least)) and \(far(most))."))
            runs.append(.init(" Pick the one you like."))
        }
        return LineSentence(runs: runs)
    }

    /// Under one of them: "96 m up, about 1h 34m at your pace. Scores 84 out of
    /// 100. Little doubling back".
    static func option(_ route: Route, _ log: Log, score: Double, notes: [String]) -> String {
        // Its climb to the kilometre is under the picture of it.
        let said = notes.map(bare).filter { !$0.isEmpty && !$0.hasSuffix("m climb per km") }
        let all = [figures(route, log).joined(separator: ", ").uppercasedFirst, score > 0 ? "Scores \(whole(score * 100)) out of 100" : ""] + said.map(\.uppercasedFirst)
        let words = all.filter { !$0.isEmpty }.joined(separator: ". ")
        return words.isEmpty ? far(route.metres) : words
    }

    // MARK: - Published nearby

    /// As many as the site gives at once (`searchSharedRoutes`): there may be
    /// more.
    static let mostNearby = 30

    /// `kms` is how far each of them is, where the map says.
    static func near(_ kms: [Double?], sport: String) -> LineSentence {
        let noun = OutingLine.noun(sport), what = "for \(article(noun).lowercased()) \(noun) within 15 km"
        guard !kms.isEmpty else {
            return LineSentence(runs: [.init("No waymarked routes", .strong), .init(" \(what). They come from OpenStreetMap, and there are none on it here.")])
        }
        let many = kms.count >= mostNearby, known = kms.compactMap { $0 }
        var runs: [LineSentence.Run] = [.init(many ? "\(kms.count) or more waymarked routes" : OutingLine.count(kms.count, "waymarked route"), .strong),
                                        .init(" \(what)")]
        // One that is not here, or does not say how far it is, could be longer.
        if !many, known.count > 1, known.count == kms.count, let longest = known.max() {
            runs.append(.init(", the longest "))
            runs.append(.init(ReadWords.figure(longest, .km), .strong))
        }
        return LineSentence(runs: runs + [.init(".")])
    }

    static func looking(_ sport: String) -> LineSentence {
        let noun = OutingLine.noun(sport)
        return LineSentence(runs: [.init("Looking for "), .init("waymarked routes", .strong), .init(" for \(article(noun).lowercased()) \(noun) within 15 km.")])
    }

    /// Why they did not come, in the site's words: Overpass is what
    /// OpenStreetMap is searched with, and nobody's name for it.
    static func refused(_ why: String) -> String { theirs(why).replacingOccurrences(of: "Overpass", with: "OpenStreetMap") }

    static let lost = LineSentence(runs: [.init("This iPhone could not say where it is.", .strong),
                                          .init(" Try again with a clear view of the sky, or look at Location in Settings.")])

    /// Under one of them: "About 1h 58m at your pace. Waymarked RT, looked
    /// after by Parks".
    static func published(km: Double?, sport: String, ref: String?, by: String?, _ log: Log) -> String {
        let time = km.flatMap { km in pace(sport, log).map { "About \(hours($0.seconds(over: km * 1000))) at your \(going(sport))" } }
        let who = [ref.map { "waymarked \($0)" }, by.map { "looked after by \($0)" }].compactMap { $0 }.joined(separator: ", ").uppercasedFirst
        let words = [time, who.isEmpty ? nil : who].compactMap { $0 }.joined(separator: ". ")
        return words.isEmpty ? "Waymarked route" : words
    }

    // MARK: - Maps kept on the phone

    /// `coming`: still on their way. `unfinished`: started, and not all here.
    static func offline(_ maps: Int, coming: Int = 0, unfinished: Int = 0, size: String) -> LineSentence {
        var rest = ""
        if coming > 0 { rest += " \(number(coming))\(maps > 0 ? " more" : "") \(coming == 1 ? "is on its way" : "are on their way")." }
        if unfinished > 0 { rest += " \(number(unfinished))\(maps + coming > 0 ? " more" : "") did not finish." }
        guard maps > 0 else {
            guard rest.isEmpty else { return LineSentence(runs: [.init("No whole maps on this iPhone\(coming > 0 ? " yet" : "").", .strong), .init(rest)]) }
            return LineSentence(runs: [.init("No maps on this iPhone yet.", .strong),
                                       .init(" Open a saved route and download its map, and it can be followed with no signal.")])
        }
        return LineSentence(runs: [.init("\(OutingLine.count(maps, "map")) on this iPhone", .strong),
                                   .init(", taking \(size). \(maps == 1 ? "It works" : "They work") with no signal.\(rest)")])
    }

    /// Where one route's map has got to.
    enum Map: Equatable {
        case none
        case coming(Double)
        case here(size: String)
        case stopped(String)
    }

    static func map(_ map: Map) -> (title: String, detail: String) {
        switch map {
        case .none: return ("Offline map", "The map along this route, to follow it with no signal. It takes a few megabytes")
        case .coming(let share): return ("Downloading its map", "\(whole(share * 100))% of the map along this route")
        case .here(let size): return ("Works with no signal", "Its map takes \(size) on this iPhone, and the route itself is kept too")
        case .stopped(let why): return ("The map did not finish", bare(why))
        }
    }

    /// Under one in the list of them: "4.2 MB. Not all of it came". `coming` is
    /// how much is here of one still on its way.
    static func kept(size: String, complete: Bool, coming: Double? = nil, trip: Bool) -> String {
        let part = complete ? "" : coming.map { "\(whole($0 * 100))% of it so far" } ?? "Not all of it came"
        return [size, trip ? "A day of a trip" : "", part].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    /// Outings recorded along a route that the site has not had yet, or would
    /// not take.
    static func waiting(_ count: Int, why: String?) -> (title: String, detail: String)? {
        guard count > 0 else { return why.map { ("An outing was not taken", bare($0)) } }
        return ("\(OutingLine.count(count, "outing")) waiting to upload", why.map(bare) ?? "Sent when there is signal")
    }

    /// A day of a trip keeps its map the same way, and is not a route
    /// (`TripDayGeometry.packId`).
    static func isTripDay(_ id: String) -> Bool { id.hasPrefix("trip:") }

    // MARK: - About one

    /// Why the page is this iPhone's own copy of a route and not the site's.
    enum Copy { case silent, gone }

    /// "Ridge and reservoir loop": all of its name, which the bar may have cut;
    /// and "A route you planned, for about 8 km. Saved on 28 September 2026".
    /// `planned` is that distance in metres. It is not said to have been asked
    /// for: the site fills in a usual one where nobody has.
    static func source(_ source: String, name: String, saved: String?, planned: Double?, copy: Copy? = nil) -> ReadStop {
        var what = source == "imported" ? "A published route" : source == "planned" ? "A route you planned" : "A saved route"
        if source == "planned", let planned, planned > 0 { what += ", for about \(short(planned / 1000))" }
        let ours: String? = copy.map { copy in
            copy == .gone ? "It is no longer on the website, and this is the copy kept on this iPhone"
                : "This is the copy kept on this iPhone, because the site is not answering"
        }
        let all = [what, saved.flatMap { OutingLine.day($0) }.map { "Saved on \($0)" }, ours].compactMap { $0 }
        return ReadStop(key: "source", title: name, detail: all.joined(separator: ". "))
    }

    /// What the planner made of it. Nought is one it never scored.
    static func score(_ score: Double?, loops: Bool) -> ReadStop? {
        guard let score, score > 0 else { return nil }
        return ReadStop(key: "score", title: "How good a way \(loops ? "round" : "there")",
                        detail: "Out of 100 from the planner, which goes by how much it doubles back, how long it is, the ground and the climb",
                        figure: whole(score * 100))
    }

    /// Under a place on the way: "1.2 km in. Works all year".
    static func point(at km: Double?, note: String?) -> String? {
        let all = [km.map { $0 < 0.05 ? "At the start" : "\(ReadWords.figure($0, .km)) in" }, note.flatMap { $0.isEmpty ? nil : $0 }].compactMap { $0 }
        return all.isEmpty ? nil : all.joined(separator: ". ")
    }

    static func tooFew(_ sport: String, _ log: Log) -> String { "There are too few \(plural(sport)) \(among(log)) to say how this would go for you." }

    /// Where there are too few: in all of the log, or as much of it as is here.
    private static func among(_ log: Log) -> String {
        log.whole || log.outings.count < 2 ? "in your log yet" : "in your last \(HomeBriefing.grouped(log.outings.count)) outings"
    }

    // MARK: - Small words

    /// "8.04 km"
    static func far(_ metres: Double) -> String { OutingLine.distance(.init(metres: metres)) ?? "0 km" }

    /// "20.3 km", for a sum or an end of a scale.
    private static func total(_ metres: Double) -> String { ReadWords.figure(metres / 1000, .km) }

    /// "8 km", "8.5 km": as it was asked for.
    static func short(_ km: Double) -> String { km == km.rounded() ? "\(Int(km)) km" : String(format: "%.1f km", km) }

    private static func named(_ far: String?, _ ground: Ground?, _ sport: String) -> String {
        [ground?.rawValue, far, OutingLine.noun(sport)].compactMap { $0 }.joined(separator: " ")
    }

    /// "96 m up", "about 1h 34m at your pace"
    private static func figures(_ route: Route, _ log: Log) -> [String] {
        let up = route.climb.flatMap { $0 >= 1 ? "\(ReadWords.figure($0, .metres)) up" : nil }
        let time = takes(route, log).map { "about \(hours($0.seconds))" + ($0.own ? " at your \(going(route.sport))" : "") }
        return [up, time].compactMap { $0 }
    }

    private static func plural(_ sport: String) -> String { OutingLine.noun(sport) + "s" }

    /// "Nine", "12"
    private static func number(_ n: Int) -> String { String(OutingLine.count(n, "way").prefix { $0 != " " }) }

    /// A ride is read by its speed, and everything else by its pace.
    private static func rides(_ sport: String) -> Bool { sport == "ride" || sport == "mtb" }
    private static func going(_ sport: String) -> String { rides(sport) ? "speed" : "pace" }
    private static func rate(_ perKm: Double, _ sport: String) -> String {
        rides(sport) ? ReadWords.figure(3600 / perKm, .speed) : ReadWords.figure(perKm, .pace)
    }

    private static func whole(_ value: Double) -> String { "\(Int(value.rounded()))" }

    /// Somebody else's words, with a comma where they had a dash.
    static func theirs(_ words: String) -> String { words.replacingOccurrences(of: " \u{2014} ", with: ", ") }

    /// The same, to go beside ours: no full stop of their own.
    private static func bare(_ words: String) -> String { theirs(words).trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }

    /// So far through a list already in order: a half is its middle.
    private static func part(_ sorted: [Double], _ share: Double) -> Double {
        guard let first = sorted.first else { return 0 }
        let at = share * Double(sorted.count - 1), low = Int(at)
        guard low + 1 < sorted.count else { return sorted.last ?? first }
        return sorted[low] + (sorted[low + 1] - sorted[low]) * (at - Double(low))
    }
}

// MARK: - A list of them

/// How far each route in a list is: a mark for each along one line from
/// nought, stood on another where there is no room beside it.
struct RouteSpread: Equatable {
    struct Mark: Equatable, Identifiable {
        /// Its place in the list, from one.
        let id: Int
        /// 0 to 1 along the line.
        let across: Double
        /// Nought is on the line.
        let level: Int
    }

    /// In the list's order.
    let marks: [Mark]
    let scale: ReadScale
    /// Few enough for each to have its number on it.
    let numbered: Bool
    /// So far beyond the rest that they would all be squeezed into a corner.
    let beyond: Int

    init(_ metres: [Double?]) {
        let known = metres.enumerated().compactMap { index, metres in metres.map { (id: index + 1, km: $0 / 1000) } }.sorted { $0.km < $1.km }
        let middle = known.isEmpty ? 0 : known[known.count / 2].km, most = max(20, middle * 4)
        let shown = known.filter { $0.km <= most }
        let scale = ReadScale(shown.map(\.km), format: .km, fromZero: true, count: 4)
        // How much of the line one takes up, with its number and without.
        let large = Self.stood(shown, on: scale, room: 0.1)
        numbered = (large.map(\.level).max() ?? 0) < 4
        marks = (numbered ? large : Self.stood(shown, on: scale, room: 0.05)).sorted { $0.id < $1.id }
        self.scale = scale
        beyond = known.count - shown.count
    }

    private static func stood(_ routes: [(id: Int, km: Double)], on scale: ReadScale, room: Double) -> [Mark] {
        // The last one on each level so far, nearest first.
        var ends = [Double]()
        return routes.map { route in
            let across = scale.up(route.km), level = ends.firstIndex { across - $0 >= room } ?? ends.count
            if level == ends.count { ends.append(across) } else { ends[level] = across }
            return Mark(id: route.id, across: across, level: level)
        }
    }

    var drawable: Bool { marks.count > 1 }
    var levels: Int { (marks.map(\.level).max() ?? 0) + 1 }
    var note: String? { beyond == 0 ? nil : "\(beyond) more \(beyond == 1 ? "is" : "are") further than this goes" }
}

// MARK: - Along it

/// The line a route takes, measured from where it starts: how high it is, how
/// much of the climb is done by each place on it, and how far along a place is.
struct RouteWay: Equatable {
    struct Point: Equatable {
        let lat: Double
        let lng: Double
        /// Kilometres from the start.
        let km: Double
        let height: Double?
        /// Metres climbed by here.
        let up: Double
    }

    let points: [Point]

    /// `metres` is how far the route is said to be. Its points cut its corners,
    /// so they come to a little less, and are stretched to it.
    init(_ track: [(lat: Double, lng: Double, ele: Double?)], metres: Double = 0) {
        var along = [Double](), far = 0.0
        for (index, point) in track.enumerated() {
            if index > 0 { far += Self.apart(track[index - 1].lat, track[index - 1].lng, point.lat, point.lng) }
            along.append(far)
        }
        let out = far > 0 ? metres / far : 0, stretch = (0.8...1.25).contains(out) ? out : 1
        var level: Double?, up = 0.0, all = [Point]()
        for (index, point) in track.enumerated() {
            let height = point.ele.flatMap { $0.isFinite ? $0 : nil }
            if let height {
                // A metre or two is the map's guess and not a climb.
                if let from = level, height > from + 2 {
                    up += height - from
                    level = height
                } else if height < level ?? .infinity {
                    level = height
                }
            }
            all.append(Point(lat: point.lat, lng: point.lng, km: along[index] * stretch / 1000, height: height, up: up))
        }
        points = all
    }

    /// Kilometres along, and metres high, where that is known.
    var heights: [(x: Double, y: Double)] {
        points.compactMap { point in point.height.map { (x: point.km, y: $0) } }
    }

    /// Its climb as a picture. Two heights are not a profile, and a flat walk
    /// is not drawn as a mountain range.
    var trace: ReadTrace {
        let heights = self.heights
        return ReadTrace(heights.count > 2 ? heights : [], along: .km, up: .metres, least: 40, most: 160)
    }

    private var far: Double { points.last?.km ?? 0 }
    var climb: Double { points.last?.up ?? 0 }

    /// Too little climb to say where it is.
    private var level: Bool { climb < 15 }

    /// Metres climbed by so many kilometres in.
    private func up(by km: Double) -> Double { points.last { $0.km <= km }?.up ?? 0 }

    /// How much of the climb is done by here, 0 to 1.
    func done(at km: Double) -> Double? {
        guard !level, let here = points.min(by: { abs($0.km - km) < abs($1.km - km) }) else { return nil }
        return here.up / climb
    }

    /// Which half of the way has most of the climb.
    var half: String? {
        guard !level else { return nil }
        let first = up(by: far / 2) / climb
        return first >= 0.6 ? "Most of it in the first half" : first <= 0.4 ? "Most of it in the second half" : "Spread through the whole of it"
    }

    /// The whole kilometre with the most climb in it, counted from one.
    var steepest: (number: Int, up: Double)? {
        guard !level, far >= 2 else { return nil }
        let each: [(number: Int, up: Double)] = (1...Int(far)).map { km in
            let top = Double(km)
            return (km, up(by: top) - up(by: top - 1))
        }
        // The end of it is not a whole one, and may be steeper than any.
        let left = climb - up(by: Double(each.count))
        return each.max { $0.up < $1.up }.flatMap { $0.up >= max(10, left) ? $0 : nil }
    }

    var hardest: ReadStop? {
        steepest.map { steepest in
            let from = steepest.number == 1 ? "from the start" : "from \(steepest.number - 1) km in"
            return ReadStop(key: "steepest", title: "The steepest kilometre", detail: "The \(OutingSplits.ordinal(steepest.number)), \(from)",
                            figure: "\(ReadWords.figure(steepest.up, .metres)) up")
        }
    }

    /// What the picture of its climb reads: the whole of it at rest, and the
    /// ground there under a finger. `down` is worth saying only of one that
    /// does not come back to where it started.
    func reading(_ dot: ReadTrace.Dot?, _ route: RouteLine.Route, down: Double? = nil) -> MeasureChart.Reading {
        if let dot {
            return .init(figure: ReadWords.figure(dot.y, .metres), when: "above the sea, \(ReadWords.figure(dot.x, .km)) in",
                         note: done(at: dot.x).map { "\(Int(($0 * 100).rounded()))% of the climb done" })
        }
        let up = route.climb ?? climb, far = route.metres > 0 ? route.metres / 1000 : self.far
        var when = "of climb"
        if let down, !loops {
            when += ", and \(ReadWords.figure(down, .metres)) down"
        } else if far > 0 {
            when += ", \(Int((up / far).rounded())) m to the kilometre"
        }
        return .init(figure: ReadWords.figure(up, .metres), when: when, note: half)
    }

    /// The first of those as it is said aloud, for a picture whose own words are
    /// only how low and how high the ground is.
    func aloud(_ route: RouteLine.Route, down: Double? = nil) -> String {
        let rest = reading(nil, route, down: down)
        return "\(rest.figure) \(rest.when)" + (rest.note.map { ". \($0)" } ?? "")
    }

    /// Whether it finishes where it started, near enough to be a loop.
    var loops: Bool {
        guard points.count > 1, let first = points.first, let last = points.last else { return false }
        return Self.apart(first.lat, first.lng, last.lat, last.lng) <= 150
    }

    var shape: String? {
        guard points.count > 1, let first = points.first, let last = points.last else { return nil }
        if loops { return "Round and back to where it starts" }
        return "One way, finishing \(ReadWords.figure(Self.apart(first.lat, first.lng, last.lat, last.lng) / 1000, .km)) from where it starts"
    }

    /// How far along a place is, in kilometres; nil for one that is not on it.
    func along(lat: Double, lng: Double) -> Double? {
        let near = points.map { (km: $0.km, off: Self.apart($0.lat, $0.lng, lat, lng)) }.min { $0.off < $1.off }
        return near.flatMap { $0.off <= 250 ? $0.km : nil }
    }

    /// Metres between two places, over the ground.
    private static func apart(_ latA: Double, _ lngA: Double, _ latB: Double, _ lngB: Double) -> Double {
        let rad = Double.pi / 180, north = (latB - latA) * rad, east = (lngB - lngA) * rad
        let a = sin(north / 2) * sin(north / 2) + cos(latA * rad) * cos(latB * rad) * sin(east / 2) * sin(east / 2)
        return 2 * 6_371_000 * asin(min(1, sqrt(a)))
    }
}
