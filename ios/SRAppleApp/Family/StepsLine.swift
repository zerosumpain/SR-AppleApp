import Foundation

// The Steps page in words, and the sums behind its picture. PURE, Foundation
// only: `FamilyStepsScreen` draws what these decide.
//
// Two sources, and which one a thing came from is never blurred. The race is
// the site's board. The day climbing hour by hour, and how lately has gone, are
// this iPhone's own Apple Health, which nobody else on the board sent: so they
// are only ever about whoever is holding it.
//
// The rules are the health pages' own (SR-Health `reads/trends.ts`), so a week
// that is level there is level here.

enum StepsLine {
    // MARK: - The sentence

    /// Where you stand, in a line: "You're 2nd of 5 with 9,120 steps, 2,084
    /// behind Sam."
    static func sentence(_ board: FamilyStepsBoard?) -> LineSentence {
        guard let board, let leader = board.people.max(by: { $0.steps < $1.steps }) else {
            return LineSentence(runs: [.init("No steps", .strong), .init(" on the board yet today. It fills in from each phone\u{2019}s Apple Health.")])
        }
        guard leader.steps > 0 else {
            return LineSentence(runs: [.init("Nobody", .strong), .init(" has any steps on the board yet today.")])
        }
        guard let mine = board.mine else {
            return LineSentence(runs: [.init(leader.name, .strong), .init(" is in front with "), .init("\(steps(leader.steps)).", .strong),
                                       .init(" You\u{2019}re not on the board yet.")])
        }
        let others = board.people.filter { !$0.me }
        guard let best = others.max(by: { $0.steps < $1.steps }) else {
            return LineSentence(runs: [.init("You\u{2019}ve walked "), .init(steps(mine.steps), .strong),
                                       .init(" so far today. Nobody else is on the board yet.")])
        }
        guard mine.steps > 0 else {
            return LineSentence(runs: [.init("No steps yet", .strong), .init(" today. \(best.name) is in front with "), .init("\(FamilySteps.figure(best.steps)).", .strong)])
        }
        let level = others.filter { $0.steps == mine.steps }.map(\.name)
        if !level.isEmpty {
            let place = mine.rank == 1 ? "in front" : "in \(FamilySteps.ordinal(mine.rank))"
            let whom = level.count > 2 ? "\(level.count) others" : level.joined(separator: " and ")
            return LineSentence(runs: [.init("You\u{2019}re "), .init("level with \(whom)", mine.rank == 1 ? .good : .strong), .init(" \(place), on "),
                                       .init("\(steps(mine.steps)).", .strong)])
        }
        if mine.rank == 1 {
            return LineSentence(runs: [.init("You\u{2019}re "), .init("in front", .good), .init(" with "), .init(steps(mine.steps), .strong),
                                       .init(", \(FamilySteps.figure(mine.steps - best.steps)) ahead of \(best.name).")])
        }
        return LineSentence(runs: [.init("You\u{2019}re "), .init("\(FamilySteps.ordinal(mine.rank)) of \(board.people.count)", .strong), .init(" with "),
                                   .init(steps(mine.steps), .strong), .init(", \(FamilySteps.figure(best.steps - mine.steps)) behind \(best.name).")])
    }

    static func steps(_ n: Int) -> String { n == 1 ? "1 step" : "\(FamilySteps.figure(n)) steps" }

    // MARK: - The race

    /// One person on the board, as a stop.
    struct Racer: Equatable, Identifiable {
        let id: String
        let name: String
        let title: String
        let detail: String
        let figure: String
        /// Of the leader's, 0 to 1.
        let share: Double
        let me: Bool
        let live: Bool

        /// "Sam, 1st, 11,204 steps. As of 09:12"
        var spoken: String { "\(title), \(figure) steps. \(detail)" }
    }

    /// A count this old may be missing a walk, so the row says when it is from.
    static let stale: TimeInterval = 90 * 60

    static func race(_ board: FamilyStepsBoard, now: Date, zone: TimeZone = .current) -> [Racer] {
        let leader = max(1, board.people.map(\.steps).max() ?? 1)
        return board.people.map { person in
            let shared = board.people.filter { $0.rank == person.rank }.count > 1
            var said = person.steps == 0 ? ["Nothing yet"] : ["\(shared ? "Joint " : "")\(FamilySteps.ordinal(person.rank))"]
            if person.live {
                said.append("live from this iPhone")
            } else if let at = person.updatedAt.flatMap(date), now.timeIntervalSince(at) > stale, now > at {
                said.append("as of \(HomeBriefing.clock(at, zone))")
            }
            return Racer(id: person.id, name: person.name, title: person.me ? "You" : person.name, detail: said.joined(separator: ", "),
                         figure: FamilySteps.figure(person.steps), share: Double(person.steps) / Double(leader), me: person.me, live: person.live)
        }
    }

    /// Who won yesterday, as a stop.
    struct Winner: Equatable {
        let title: String
        let detail: String?
        let figure: String

        var spoken: String { ReadWords.spoken(title, "\(figure) steps", detail) }
    }

    /// `mine`: what this iPhone counted yesterday, where it did.
    static func yesterday(_ board: FamilyStepsBoard, mine: Double?) -> Winner? {
        guard let won = board.yesterday, !won.leaderName.isEmpty else { return nil }
        let me = won.leaderName == board.mine?.name, by = Double(won.steps) - (mine ?? .infinity)
        return Winner(title: "\(me ? "You" : won.leaderName) won yesterday", detail: !me && by > 0 ? beside(by, "you") : nil, figure: FamilySteps.figure(won.steps))
    }

    /// "Updated 14:05", from when the site last refreshed the board.
    static func updated(_ board: FamilyStepsBoard, zone: TimeZone = .current) -> String? {
        board.updatedAt.flatMap(date).map { "Updated \(HomeBriefing.clock($0, zone))" }
    }

    /// The site's times, with or without their thousandths.
    static func date(_ iso: String) -> Date? {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = format.date(from: iso) { return date }
        format.formatOptions = [.withInternetDateTime]
        return format.date(from: iso)
    }

    // MARK: - Lately

    /// The day it is where the phone is.
    static func day(_ date: Date, _ calendar: Calendar = .current) -> ReadWords.Day {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return .init(year: parts.year ?? 2026, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Days of this iPhone's own, oldest first and ending yesterday; nil where
    /// it had none, which is a phone left at home and not a day without a step.
    static func days(_ counted: [Double]) -> [Double?] { counted.map { $0 > 0 ? $0 : nil } }

    /// Yesterday, the last seven days and the fortnight's two ends, as the
    /// site words them on its own page about steps.
    static func lately(_ days: [Double?], today: ReadWords.Day) -> [ReadStop] {
        var stops: [ReadStop] = []
        let last = days.count - 1
        guard last >= 0 else { return [] }
        if let latest = days[last] {
            let normal = mean(days, to: last - 1, over: 28, least: 10), usual = spread(days, to: last)
            let by = normal.map { latest - $0 }
            let tone: ReadTone = by.map { abs($0) < (usual ?? .infinity) ? .plain : $0 > 0 ? .good : .watch } ?? .plain
            stops.append(ReadStop(key: "latest", title: "Yesterday", detail: by.map { beside($0, "your normal") }, figure: figure(latest), tone: tone))
        }
        if let week = mean(days, to: last, over: 7, least: 4), let before = mean(days, to: last - 7, over: 28, least: 14),
           let usual = spread(days, to: last), usual > 0 {
            let size = (week - before) / usual, level = (1.0 / 7 + 1.0 / 28).squareRoot()
            stops.append(ReadStop(key: "week", title: "The last seven days",
                                  detail: abs(size) < level ? "Level with the four weeks before, \(figure(before))" : beside(week - before, "the four weeks before"),
                                  figure: figure(week), tone: abs(size) < 2 * level ? .plain : size > 0 ? .good : .watch,
                                  trend: .init(kind: "bars", values: days.suffix(7).compactMap { $0 })))
        }
        let fortnight = days.indices.suffix(14).compactMap { index in days[index].map { (index, $0) } }
        if fortnight.count >= 7, let high = fortnight.max(by: { $0.1 < $1.1 }), let low = fortnight.min(by: { $0.1 < $1.1 }), high.0 != low.0 {
            func said(_ day: (Int, Double)) -> String { "\(figure(day.1)) \(when(days.count - day.0, today))" }
            stops.append(ReadStop(key: "ends", title: "Highest and lowest this fortnight", detail: "\(said(high)), \(said(low))"))
        }
        return stops
    }

    /// The last thirteen calendar months, each the average of its days.
    static func months(_ days: [Double?], today: ReadWords.Day) -> [ReadMonth] {
        var order: [String] = [], by: [String: [Double]] = [:]
        for index in days.indices {
            let day = ReadWords.Day(number: today.number - (days.count - index)), key = String(format: "%04d-%02d", day.year, day.month)
            if by[key] == nil { order.append(key); by[key] = [] }
            if let value = days[index] { by[key]?.append(value) }
        }
        // From the first month with anything in it: before that is not a gap.
        return Array(order.drop { by[$0]?.isEmpty ?? true }.suffix(13)).map { key in
            let values = by[key] ?? []
            return ReadMonth(month: key, value: values.isEmpty ? nil : values.reduce(0, +) / Double(values.count), days: values.count)
        }
    }

    /// Monday to Sunday, once there are twelve of each.
    static func weekdays(_ days: [Double?], today: ReadWords.Day) -> [MeasureRead.Weekday] {
        var by = [[Double]](repeating: [], count: 7)
        for index in days.indices {
            if let value = days[index] { by[ReadWords.Day(number: today.number - (days.count - index)).weekday].append(value) }
        }
        guard by.allSatisfy({ $0.count >= 12 }) else { return [] }
        return by.enumerated().map { MeasureRead.Weekday(day: ReadWords.weekdays[$0.offset], value: $0.element.reduce(0, +) / Double($0.element.count)) }
    }

    /// "Highest in June at 11,204, lowest in February at 7,310."
    static func ends(_ months: [ReadMonth]) -> String? {
        let known = months.filter { $0.value != nil && $0.days >= 15 }
        guard known.count > 2, let high = known.max(by: { $0.value! < $1.value! }), let low = known.min(by: { $0.value! < $1.value! }), high != low else { return nil }
        func name(_ month: ReadMonth) -> String { ReadWords.Day(month.month + "-01").map { ReadWords.months[$0.month - 1] } ?? month.month }
        return "Highest in \(name(high)) at \(figure(high.value!)), lowest in \(name(low)) at \(figure(low.value!))"
    }

    static func ends(_ days: [MeasureRead.Weekday]) -> String? {
        guard let high = days.max(by: { $0.value < $1.value }), let low = days.min(by: { $0.value < $1.value }), high.day != low.day else { return nil }
        return "Most on \(high.day)s at \(figure(high.value)), fewest on \(low.day)s at \(figure(low.value))"
    }

    // MARK: - Sums and words

    private static func figure(_ value: Double) -> String { ReadWords.figure(value, .steps) }

    /// "740 fewer than your normal".
    static func beside(_ by: Double, _ what: String) -> String {
        let size = Int(abs(by).rounded())
        return size == 0 ? "Level with \(what)" : "\(FamilySteps.figure(size)) \(by > 0 ? "more" : "fewer") than \(what)"
    }

    /// "yesterday", "on Sunday", "on 4 October".
    static func when(_ ago: Int, _ today: ReadWords.Day) -> String {
        if ago == 1 { return "yesterday" }
        let day = ReadWords.Day(number: today.number - ago)
        return ago < 7 ? "on \(ReadWords.weekdays[day.weekday])" : "on \(day.day) \(ReadWords.months[day.month - 1])"
    }

    /// The days there were, of the `over` ending on `to`.
    private static func within(_ days: [Double?], to end: Int, over: Int) -> [Double] {
        guard end >= 0, end < days.count else { return [] }
        return days[max(0, end - over + 1)...end].compactMap { $0 }
    }

    private static func mean(_ days: [Double?], to end: Int, over: Int, least: Int) -> Double? {
        let known = within(days, to: end, over: over)
        return known.count >= least ? known.reduce(0, +) / Double(known.count) : nil
    }

    /// A day's usual spread: the standard deviation of the last ninety.
    private static func spread(_ days: [Double?], to end: Int) -> Double? {
        let known = within(days, to: end, over: 90)
        guard known.count > 2 else { return nil }
        let middle = known.reduce(0, +) / Double(known.count)
        return (known.reduce(0) { $0 + ($1 - middle) * ($1 - middle) } / Double(known.count - 1)).squareRoot()
    }
}

/// Today climbing, hour by hour, against the days behind it, and on to where it
/// is likely to be by midnight.
///
/// The guess is what is on the clock now and what was usually still to come at
/// this hour. Tried on most of a year of real days it did as well as anything
/// cleverer (the same kind of day, or the days most like this one so far). Its
/// range is the middle eight in ten of the same days, and eight weeks of them is
/// what makes that true: it held the real total 78 times in a hundred, where
/// four weeks held 74.
struct StepsClimb: Equatable {
    struct Dot: Equatable, Identifiable {
        /// Hours since midnight.
        let hour: Double
        let value: Double
        var id: Double { hour }
    }

    /// Where the middle half of your days had got to by an hour.
    struct Rung: Equatable, Identifiable {
        let hour: Int
        let low: Double
        let middle: Double
        let high: Double
        var id: Int { hour }
    }

    struct Ahead: Equatable {
        let value: Double
        let low: Double
        let high: Double
    }

    /// Midnight to now; the last is now.
    let now: [Dot]
    /// 0 to 24, or none until there are enough days.
    let usual: [Rung]
    let ahead: Ahead?
    /// How many days `usual` and `ahead` are made of.
    let days: Int
    let scale: ReadScale
    /// Nothing said about now before this many days, or within the hour of
    /// midnight, when there is nothing left to guess.
    static let few = 14
    static let window = 56

    /// - today: the steps in each hour since midnight, the one running last.
    /// - at: how far through the day it is, 14.4 at 14:24.
    /// - count: what the page says today comes to, which may be ahead of the
    ///   hours: a Watch that has not caught up, or the board's.
    /// - past: 24 hours each, oldest first. A day with nothing on it is a phone
    ///   nobody carried, and is left out.
    init(today: [Double], at: Double, count: Int, past: [[Double]]) {
        let at = min(24, max(0, at)), whole = min(23, Int(at))
        var sum = 0.0, dots = [Dot(hour: 0, value: 0)]
        for hour in 0..<whole {
            sum += today.indices.contains(hour) ? max(0, today[hour]) : 0
            dots.append(Dot(hour: Double(hour + 1), value: sum))
        }
        sum += today.indices.contains(whole) ? max(0, today[whole]) : 0
        let reached = max(sum, Double(count))
        if at > Double(whole) { dots.append(Dot(hour: at, value: reached)) } else { dots[dots.count - 1] = Dot(hour: at, value: reached) }
        now = dots

        let known = past.suffix(Self.window).filter { $0.count == 24 && $0.reduce(0, +) > 0 }
        days = known.count
        if known.count >= Self.few {
            usual = (0...24).map { hour in
                let there = known.map { Self.by(Double(hour), $0) }
                return Rung(hour: hour, low: Self.quantile(there, 0.25), middle: Self.quantile(there, 0.5), high: Self.quantile(there, 0.75))
            }
            let left = known.map { $0.reduce(0, +) - Self.by(at, $0) }
            ahead = at < 23 ? Ahead(value: reached + Self.quantile(left, 0.5), low: reached + Self.quantile(left, 0.1), high: reached + Self.quantile(left, 0.9)) : nil
        } else {
            usual = []
            ahead = nil
        }
        scale = ReadScale(dots.map(\.value) + usual.map(\.high) + (ahead.map { [$0.high] } ?? []), format: .steps, fromZero: true)
    }

    var at: Double { now.last?.hour ?? 0 }
    var reached: Double { now.last?.value ?? 0 }
    /// How far across the picture now is, 0 to 1.
    var across: Double { at / 24 }
    /// Worth drawing: something to climb, or something to climb against.
    var drawable: Bool { reached > 0 || !usual.isEmpty }

    /// What a day had got to by an hour, a fair share of the one running.
    static func by(_ hour: Double, _ day: [Double]) -> Double {
        let whole = min(24, max(0, Int(hour)))
        let done = day.prefix(whole).reduce(0, +)
        return whole < day.count ? done + day[whole] * (hour - Double(whole)) : done
    }

    static func quantile(_ values: [Double], _ q: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted(), at = Double(sorted.count - 1) * min(1, max(0, q)), low = Int(at), high = min(low + 1, sorted.count - 1)
        return sorted[low] + (sorted[high] - sorted[low]) * (at - Double(low))
    }

    /// Along the foot, but for one the page's line comes down through.
    var letters: [MeasureChart.Label] {
        [6, 12, 18].filter { abs(Double($0) - at) > 1.6 }.map { MeasureChart.Label(day: $0, text: ReadWords.clock(Double($0))) }
    }

    /// Where the usual day has its name on it: on the side today is not.
    var named: (rung: Rung, under: Bool)? {
        usual.first { $0.hour == 10 }.map { ($0, (reached(by: 10) ?? reached) > $0.middle) }
    }

    // MARK: - Words

    /// Now against your usual now, on the pages' own rule: level inside 0.42 of
    /// the spread there usually is by this hour.
    var against: String? {
        guard let rung = usual(at: at) else { return nil }
        let by = reached - rung.middle, spread = (rung.high - rung.low) / 1.35, level = (1.0 / 7 + 1.0 / 28).squareRoot()
        if abs(by) < max(1, spread * level) { return "About your usual by this time" }
        return "\(FamilySteps.figure(Int(abs(by).rounded()))) \(by > 0 ? "more" : "fewer") than usual by this time"
    }

    /// Between two rungs, their fair share.
    func usual(at hour: Double) -> (low: Double, middle: Double, high: Double)? {
        guard usual.count == 25 else { return nil }
        let under = min(23, max(0, Int(hour))), share = min(1, max(0, hour - Double(under))), a = usual[under], b = usual[under + 1]
        return (a.low + (b.low - a.low) * share, a.middle + (b.middle - a.middle) * share, a.high + (b.high - a.high) * share)
    }

    /// Today's own count by an hour, between the dots.
    func reached(by hour: Double) -> Double? {
        guard hour <= at, let after = now.firstIndex(where: { $0.hour >= hour }) else { return nil }
        guard after > 0 else { return now[after].value }
        let a = now[after - 1], b = now[after]
        return b.hour > a.hour ? a.value + (b.value - a.value) * (hour - a.hour) / (b.hour - a.hour) : b.value
    }

    /// What it reads at rest, and under a finger.
    func reading(_ touched: Double?) -> MeasureChart.Reading {
        guard let touched else { return .init(figure: ReadWords.figure(reached, .steps), when: "so far today", note: against) }
        // To the quarter hour: a finger is no finer.
        let hour = min(24, max(0, (touched * 4).rounded() / 4)), clock = hour == 24 ? "midnight" : ReadWords.clock(hour)
        let then = usual(at: hour).map { "Usually \(ReadWords.figure($0.middle, .steps)) by then" }
        if let value = reached(by: hour) { return .init(figure: ReadWords.figure(value, .steps), when: "by \(clock)", note: then) }
        if let middle = usual(at: hour)?.middle { return .init(figure: ReadWords.figure(middle, .steps), when: "by \(clock), usually") }
        return reading(nil)
    }

    /// "The last eight weeks", or as many days as there are.
    private var window: String { days >= 50 ? "your last eight weeks have" : "your last \(days) days have" }

    /// Where the day is likely to end, as a stop reached dotted.
    var stop: ReadStop? {
        guard let ahead else { return nil }
        // To the hundred, and never to fewer than there are already.
        func round(_ value: Double) -> String { ReadWords.figure(max(reached, (value / 100).rounded() * 100), .steps) }
        let low = round(ahead.low), high = round(ahead.high), rest = "if the rest of today goes as \(window)"
        // Late in the evening there is seldom much left to add.
        let words = low != high ? "Between \(low) and \(high), \(rest)" : ahead.high - reached < 100 ? "About what you have now, \(rest)" : rest.uppercasedFirst
        return ReadStop(key: "midnight", title: "By midnight", detail: words, figure: round(ahead.value))
    }

    /// "Climbing to 9,120 by 14:24. 1,300 more than usual by this time"
    var spoken: String {
        [ReadWords.figure(reached, .steps) + " steps by \(ReadWords.clock(at))", against, stop?.spoken].compactMap { $0 }.joined(separator: ". ")
    }
}
