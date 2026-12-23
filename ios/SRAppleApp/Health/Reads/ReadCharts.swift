import Foundation

// The pictures on the health pages, worked out before they are drawn: which
// days are on one, where its gridlines and its dates go, and what is written
// when a finger lands on it. `ReadChartViews.swift` only draws them.
//
// PURE, Foundation only (`scripts/home-check.sh`).

/// A scale: what is at the foot and the top, and what is written between.
struct ReadScale: Equatable {
    let floor: Double
    let top: Double
    let ticks: [Double]

    /// Round numbers inside `low...high`, with a little air at both ends. A
    /// total starts at nought; an average never pretends to. `level` is a value
    /// that has to be on it ("your normal").
    init(_ values: [Double], format: ReadFormat, fromZero: Bool = false, level: Double? = nil, count: Int = 3) {
        let all = (values + (level.map { [$0] } ?? [])).filter(\.isFinite)
        var low = all.min() ?? 0, high = all.max() ?? 1
        if fromZero { low = 0 }
        if high - low < 1e-9 {
            // A flat run sits in the middle rather than on the floor.
            let by = max(abs(high) * 0.05, 1)
            high += by
            if !fromZero { low -= by }
        }
        let air = (high - low) * 0.08
        high += air
        if !fromZero { low -= air }
        // A percentage has a floor and a ceiling of its own.
        if format == .percent, low < 0, !all.contains(where: { $0 < 0 }) { low = 0 }
        if format == .percent, high > 100, !all.contains(where: { $0 > 100 }) { high = 100 }
        self.floor = low
        self.top = high
        self.ticks = Self.round(low, high, format: format, count: count)
    }

    /// Round numbers strictly inside: about `count` of them, and never fewer
    /// than two where two will go. PURE.
    static func round(_ low: Double, _ high: Double, format: ReadFormat, count: Int) -> [Double] {
        let wide = high - low
        guard wide > 0, wide.isFinite else { return [] }
        let tries = steps(for: wide, to: max(abs(low), abs(high)), format: format).map { step -> [Double] in
            var at = (low / step).rounded(.up) * step
            var ticks: [Double] = []
            while at <= high, ticks.count < 9 {
                // A line on the very edge is the frame, not a gridline.
                if at > low + wide * 0.04, at < high - wide * 0.06 { ticks.append((at / step).rounded() * step) }
                at += step
            }
            return ticks
        }
        return tries.min { abs($0.count - count) < abs($1.count - count) } ?? []
    }

    /// The round steps worth trying, widest first: quarters of an hour for a
    /// time, five seconds for a pace, ones, twos and fives for anything else.
    /// The finest are for what is all but level: four goes within three seconds.
    private static func steps(for wide: Double, to most: Double, format: ReadFormat) -> [Double] {
        switch format {
        case .hours, .clock: return [12, 6, 3, 2, 1, 0.5, 0.25, 1.0 / 12]
        case .minutes: return [480, 240, 120, 60, 30, 15, 10, 5, 2, 1]
        case .pace, .duration: return [7200, 3600, 1800, 1200, 600, 300, 120, 60, 30, 15, 10, 5, 2, 1]
        default:
            let ten = pow(10, log10(wide).rounded(.down))
            let all = [ten, ten / 10, ten / 100].flatMap { ten in [5, 2.5, 2, 1].map { $0 * ten } }
            // Nobody has half a step, or half a beat; and a line is never on
            // what it cannot be written as (`ReadWords.tick`).
            let whole = most >= 1000 || [.steps, .count, .bpm, .ms, .percent, .metres, .degrees].contains(format)
            let finest = whole ? 1 : 0.1
            return all.filter { step in
                let times = step / finest
                return times > 0.99 && abs(times - times.rounded()) < 1e-6
            }
        }
    }

    /// How far up a value is, 0 to 1.
    func up(_ value: Double) -> Double { top > floor ? min(1, max(0, (value - floor) / (top - floor))) : 0.5 }
}

/// One measure over a stretch of days: its line, the normal it sits in, and
/// what each day read.
struct MeasureChart: Equatable {
    enum Span: String, CaseIterable, Identifiable {
        case fortnight, quarter, year

        var id: String { rawValue }
        var days: Int {
            switch self {
            case .fortnight: return 14
            case .quarter: return 91
            case .year: return 365
            }
        }
        var label: String {
            switch self {
            case .fortnight: return "2 weeks"
            case .quarter: return "3 months"
            case .year: return "A year"
            }
        }
    }

    /// `day` counts from the first day the site sent. `run` is one unbroken
    /// stretch: days nobody measured are a gap and not a slope.
    struct Dot: Equatable, Identifiable {
        let day: Int
        let value: Double
        let run: Int
        var id: Int { day }
    }

    struct Band: Equatable, Identifiable {
        let day: Int
        let low: Double
        let high: Double
        let run: Int
        var id: Int { day }
    }

    struct Label: Equatable, Identifiable {
        let day: Int
        let text: String
        var id: Int { day }
    }

    /// What is written over the chart: the latest, or the day under a finger.
    struct Reading: Equatable {
        let figure: String
        let when: String
        var note: String? = nil

        var spoken: String { ReadWords.spoken(when, figure, note) }
    }

    let span: Span
    let format: ReadFormat
    /// The site's stop that says what the head reads at rest, by its key.
    let stop: String
    /// What the line is: each day's own reading over a fortnight, and over
    /// anything longer the week behind each day, or four for a slow measure.
    let line: [Dot]
    /// The days themselves behind a line of weeks. Not over a year, where they
    /// are a fog.
    let days: [Dot]
    let band: [Band]
    let from: Int
    let to: Int
    let scale: ReadScale
    let dates: [Label]

    private let first: ReadWords.Day?
    private let values: [Double?]
    private let atRest: Reading?
    private let over: Int

    /// The stretches there is enough of to be worth a chart, shortest first.
    static func spans(_ read: MeasureRead) -> [Span] {
        let count = read.days.values.count
        return Span.allCases.filter { span in
            let shown = read.days.values.suffix(span.days).compactMap { $0 }.count
            switch span {
            // Read a few times a month, as VO₂max is, a fortnight is two dots.
            case .fortnight: return shown >= 5
            case .quarter: return count > 21 && shown >= 5
            case .year: return count > 120
            }
        }
    }

    /// What to draw: the stretch somebody chose if there is enough of it, else
    /// the shortest there is.
    static func span(_ chosen: Span?, of read: MeasureRead) -> Span {
        let there = spans(read)
        return chosen.flatMap { there.contains($0) ? $0 : nil } ?? there.first ?? .fortnight
    }

    init(_ read: MeasureRead, span: Span) {
        let all = read.days, count = all.values.count
        let from = max(0, count - span.days), to = max(0, count - 1)
        // Off it: a line of weeks reaches back over a gap, and says so only by
        // running on level. It is broken where three days in a row are missing.
        let weeks = span != .fortnight && all.mean.contains { $0 != nil }
        let line = Self.dots(weeks ? all.mean : all.values, from: from, bridging: weeks ? 0 : 1)
        let days = weeks && span == .quarter ? Self.dots(all.values, from: from, bridging: 0) : []
        var band: [Band] = [], run = 0
        for day in from..<max(from, count) {
            guard let low = all.low[day], let high = all.high[day] else { run += 1; continue }
            band.append(Band(day: day, low: low, high: high, run: run))
        }
        self.span = span
        self.format = read.format
        self.over = all.over
        self.stop = !weeks ? "latest" : all.over > 7 ? "month" : "week"
        self.from = from
        self.to = to
        self.line = line
        self.days = days
        self.band = band
        self.scale = ReadScale(line.map(\.value) + days.map(\.value) + band.flatMap { [$0.low, $0.high] }, format: read.format,
                               fromZero: read.fromZero)
        let first = ReadWords.Day(all.from)
        self.first = first
        self.values = all.values
        self.dates = first.map { Self.dates(from: from, to: to, first: $0, span: span) } ?? []
        // The latest is the site's to name: "This morning", "Yesterday". Where
        // it has not named it, it is read as any other day is.
        let key = stop, named = read.lately.first { $0.key == key }
        self.atRest = named.flatMap { stop in
            line.last.map { Reading(figure: ReadWords.figure($0.value, read.format), when: stop.title, note: stop.detail) }
        }
    }

    /// `bridging` days nobody measured do not break the line.
    private static func dots(_ values: [Double?], from: Int, bridging: Int) -> [Dot] {
        var dots: [Dot] = [], run = 0, missed = 0
        for day in from..<max(from, values.count) {
            guard let value = values[day] else { missed += 1; continue }
            if missed > bridging, !dots.isEmpty { run += 1 }
            missed = 0
            dots.append(Dot(day: day, value: value, run: run))
        }
        return dots
    }

    /// A handful of dates along the foot. None in the last eighth of the
    /// chart: the page's line comes down through there.
    private static func dates(from: Int, to: Int, first: ReadWords.Day, span: Span) -> [Label] {
        guard to > from else { return [] }
        let last = from + Int(Double(to - from) * 0.86)
        var labels: [Label] = []
        for day in from...to where day <= last {
            let date = ReadWords.Day(number: first.number + day)
            switch span {
            case .fortnight:
                if (day - from) % 4 == 0 { labels.append(Label(day: day, text: ReadWords.dayMonth(date))) }
            case .quarter:
                if date.day == 1 { labels.append(Label(day: day, text: String(ReadWords.months[date.month - 1].prefix(3)))) }
            case .year:
                if date.day == 1, date.month % 3 == 1 { labels.append(Label(day: day, text: String(ReadWords.months[date.month - 1].prefix(3)))) }
            }
        }
        return labels
    }

    // MARK: - Reading it

    var last: Dot? { line.last }

    /// The day on the line nearest where a finger is.
    func nearest(_ at: Double) -> Dot? {
        line.min { abs(Double($0.day) - at) < abs(Double($1.day) - at) }
    }

    /// What to write: at rest the latest, else that day.
    func reading(_ dot: Dot?) -> Reading? {
        guard let dot = dot ?? (atRest == nil ? last : nil), let first else { return atRest }
        let when = ReadWords.short(ReadWords.Day(number: first.number + dot.day))
        let normal = band.first { $0.day == dot.day }.map {
            "Normal then was \(ReadWords.figure($0.low, format)) to \(ReadWords.figure($0.high, format))"
        }
        guard stop != "latest" else { return Reading(figure: ReadWords.figure(dot.value, format), when: when, note: normal) }
        // The line is an average there: say of what, and what the day itself was.
        let own = values.indices.contains(dot.day) ? values[dot.day] : nil
        return Reading(figure: ReadWords.figure(dot.value, format), when: "The \(over > 7 ? "four weeks" : "week") to \(when)",
                       note: own.map { "\(ReadWords.figure($0, format)) on the day itself" } ?? normal)
    }

    /// The reading before or after one, over any days nobody measured. PURE.
    func step(_ by: Int, from dot: Dot?) -> Dot? {
        guard let dot = dot ?? last, let at = line.firstIndex(of: dot) else { return nil }
        return line[min(line.count - 1, max(0, at + by))]
    }

    /// How far across a day is, 0 to 1.
    func across(_ day: Int) -> Double { to > from ? Double(day - from) / Double(to - from) : 1 }
}

/// Where a measure is heading: the last weeks as they were, then the way on.
struct AheadChart: Equatable {
    struct Dot: Equatable, Identifiable {
        /// Days from now; behind it is negative.
        let day: Int
        let value: Double
        var id: Int { day }
    }

    struct Reach: Equatable, Identifiable {
        let day: Int
        let low: Double
        let high: Double
        var id: Int { day }
    }

    let behind: [Dot]
    let ahead: [Dot]
    let reach: [Reach]
    let scale: ReadScale
    let format: ReadFormat

    /// `weeks` is how much of what was is drawn before what may be.
    init?(_ ahead: ReadAhead, mean: [Double?], format: ReadFormat, fromZero: Bool, weeks: Int = 8) {
        guard let now = ahead.points.first, ahead.points.count > 1 else { return nil }
        let start = ReadWords.Day(now.date)?.number ?? 0
        let points = ahead.points.enumerated().map { index, point in
            (day: (ReadWords.Day(point.date)?.number).map { $0 - start } ?? index * 7, point: point)
        }
        let back = Array(mean.suffix(weeks * 7 + 1))
        behind = back.enumerated().compactMap { index, value in value.map { Dot(day: index - (back.count - 1), value: $0) } }
        self.ahead = points.map { Dot(day: $0.day, value: $0.point.value) }
        reach = points.map { Reach(day: $0.day, low: min($0.point.low, $0.point.high), high: max($0.point.low, $0.point.high)) }
        self.format = format
        scale = ReadScale(behind.map(\.value) + reach.flatMap { [$0.low, $0.high] }, format: format, fromZero: fromZero)
    }

    var from: Int { behind.first?.day ?? 0 }
    var to: Int { ahead.last?.day ?? 0 }
}

/// Columns along the line: a value a month, a day of the week, a year.
struct ReadColumns: Equatable {
    struct Column: Equatable, Identifiable {
        let id: String
        /// Under it: "D", "Mon", "2024".
        let label: String
        /// Read out: "December 2026".
        let name: String
        let value: Double?
        var lit = false
        /// What the value is written as, where its height is not the value: a
        /// pace is drawn quicker upwards.
        var said: String? = nil
        /// And over the column, where that is too long for it.
        var short: String? = nil
    }

    let columns: [Column]
    let format: ReadFormat
    /// Bars from nought for a total; dots for an average, which has no nought.
    let fromZero: Bool
    let scale: ReadScale
    /// The columns the words over the picture are about, where that is not all
    /// of them. Nil for all of them.
    let told: Set<String>?
    /// Too many of them for a number over a low one: it would be written across
    /// the taller ones beside it.
    let narrow: Bool

    init(_ columns: [Column], format: ReadFormat, fromZero: Bool, told: Set<String>? = nil, narrow: Bool = false) {
        self.columns = columns
        self.format = format
        self.fromZero = fromZero
        self.told = told
        self.narrow = narrow
        scale = ReadScale(columns.compactMap(\.value), format: format, fromZero: fromZero)
    }

    var drawable: Bool { columns.filter { $0.value != nil }.count > 1 }

    /// The highest and the lowest, which are the ones worth a number.
    var ends: Set<String> {
        let known = columns.filter { $0.value != nil && told?.contains($0.id) != false }
        guard let high = known.max(by: { $0.value! < $1.value! }), let low = known.min(by: { $0.value! < $1.value! }),
              high.value != low.value else { return [] }
        return narrow ? [high.id] : [high.id, low.id]
    }

    /// Under each where its label has no room, at the largest type: the letter
    /// a day of the week starts with. Nil for anything else, which a letter
    /// would not say.
    var letters: [String]? {
        let days: Set<String> = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return columns.allSatisfy { days.contains($0.label) } ? columns.map { String($0.label.prefix(1)) } : nil
    }

    func spoken(_ column: Column) -> String {
        "\(column.name), \(column.said ?? column.value.map { ReadWords.figure($0, format) } ?? "nothing measured")"
    }

    /// Everything said in one breath, for a picture that is only looked at.
    var spoken: String { columns.filter { $0.value != nil }.map(spoken).joined(separator: ". ") }

    /// A value a month, the newest lit. `few` is the readings under which a
    /// month is left as a gap: three days are not a month's average. A total's
    /// is a total however few days went into it. `told` is which of them the
    /// words over the picture are about.
    static func months(_ months: [ReadMonth], format: ReadFormat, fromZero: Bool, few: Int = 5, told: Set<String>? = nil) -> ReadColumns {
        // Two years of letters run together: every third month by its name, and
        // January by its year, which is where one year stops and the next
        // starts. Nothing under the first or last: there is no room at an edge.
        let sparse = months.count > 14
        return ReadColumns(months.enumerated().map { index, month in
            let name = ReadWords.monthShort(month.month), number = Int(month.month.suffix(2)) ?? 0
            let inside = index > 0 && index < months.count - 1
            let label = !sparse ? String(name.prefix(1)) : !inside || number % 3 != 1 ? "" : number == 1 ? String(month.month.prefix(4)) : name
            return Column(id: month.month, label: label, name: ReadWords.month(month.month), value: month.days >= few ? month.value : nil,
                          lit: index == months.count - 1, said: month.days > 0 && month.days < few ? "too few days to say" : nil)
        }, format: format, fromZero: fromZero, told: told, narrow: sparse && fromZero)
    }

    /// The months the site's own "highest and lowest" looks at: the last twelve
    /// with `least` readings in them, or for a total the twelve before this
    /// one, which is not over (SR-Health, `reads/trends.ts`, `reads/training.ts`).
    static func judged(_ months: [ReadMonth], least: Int = 15) -> Set<String> {
        Set(months.suffix(12).filter { $0.days >= least }.map(\.month))
    }

    static func judgedWhole(_ months: [ReadMonth]) -> Set<String> { Set(months.dropLast().suffix(12).map(\.month)) }

    static func weekdays(_ days: [MeasureRead.Weekday], format: ReadFormat, fromZero: Bool) -> ReadColumns {
        ReadColumns(days.map { Column(id: $0.day, label: String($0.day.prefix(3)), name: "\($0.day)s", value: $0.value) },
                    format: format, fromZero: fromZero)
    }
}

/// One thing along another: the height of a route, the heart rate through an
/// outing.
struct ReadTrace: Equatable {
    struct Dot: Equatable, Identifiable {
        let id: Int
        let x: Double
        let y: Double
    }

    let dots: [Dot]
    let x: ReadScale
    let y: ReadScale
    let along: ReadFormat
    let up: ReadFormat

    /// `least` is the narrowest its scale goes, so a flat walk is not drawn as
    /// a mountain range.
    init(_ points: [(x: Double, y: Double)], along: ReadFormat, up: ReadFormat, least: Double = 0, level: Double? = nil, most: Int = 260) {
        let known = points.filter { $0.x.isFinite && $0.y.isFinite }, step = max(1, known.count / most)
        dots = known.enumerated().filter { $0.offset % step == 0 || $0.offset == known.count - 1 }
            .map { Dot(id: $0.offset, x: $0.element.x, y: $0.element.y) }
        var heights = dots.map(\.y)
        if let low = heights.min(), let high = heights.max(), high - low < least { heights.append(low + least) }
        self.along = along
        self.up = up
        x = ReadScale(dots.map(\.x), format: along, fromZero: true, count: 4)
        y = ReadScale(heights, format: up, level: level)
    }

    var drawable: Bool { dots.count > 1 }

    func nearest(_ at: Double) -> Dot? { dots.min { abs($0.x - at) < abs($1.x - at) } }

    /// "148 bpm at 12:30"
    func spoken(_ dot: Dot) -> String { "\(ReadWords.figure(dot.y, up)) at \(ReadWords.figure(dot.x, along))" }
}

/// Every go at a segment, by the day, quicker upwards; and the best there had
/// been by then, which is the line.
struct EffortsPicture: Equatable {
    struct Go: Equatable, Identifiable {
        let id: Int
        /// Days since 1 January 1970.
        let day: Int
        /// Where it is drawn: on its day, and beside one that is there already.
        let at: Double
        let seconds: Double
        /// The best there had been, this one counted.
        let best: Double
        var record: Bool { seconds <= best }
        /// How far up it is drawn: a quicker one is higher.
        var up: Double { -seconds }
    }

    let goes: [Go]
    /// Seconds, upside down.
    let scale: ReadScale
    /// Off the picture for being so slow: stood about at the lights.
    let outside: Int
    let from: Int
    let to: Double
    let years: [MeasureChart.Label]
    /// How many these are the last of; nil when they are all there have been.
    let cut: Int?

    /// By the day, and on one day in the order they come: oldest first.
    init(_ efforts: [(id: Int, day: ReadWords.Day, seconds: Double)], cut: Int? = nil) {
        var best = Double.infinity, before = -Double.infinity
        let known = efforts.enumerated().filter { $0.element.seconds > 0 }
            .sorted { ($0.element.day.number, $0.offset) < ($1.element.day.number, $1.offset) }.map(\.element)
        let all = known.map { effort -> Go in
            best = min(best, effort.seconds)
            before = max(Double(effort.day.number), before + 0.2)
            return Go(id: effort.id, day: effort.day.number, at: before, seconds: effort.seconds, best: best)
        }
        self.cut = cut
        // A quick one is always shown; a very slow one squashes the rest.
        let sorted = all.map(\.seconds).sorted()
        let middle = sorted.isEmpty ? 0 : sorted[sorted.count / 2], quickest = sorted.first ?? 0
        let slowest = max(middle + (middle - quickest) * 2.5, middle * 1.25)
        goes = all.filter { $0.seconds <= slowest }
        outside = all.count - goes.count
        scale = ReadScale(goes.map(\.up), format: .duration)
        let first = goes.first?.day ?? 0, last = max(goes.last?.day ?? 0, first + 1)
        from = first
        to = max(Double(last), goes.last?.at ?? 0)
        let start = ReadWords.Day(number: first), end = ReadWords.Day(number: last)
        // The new years in it; or, for a segment new this year, its months.
        var marks: [MeasureChart.Label] = []
        if last - first > 540 {
            let every = max(1, (end.year - start.year) / 5 + 1)
            for year in stride(from: start.year + 1, through: end.year, by: every) {
                marks.append(.init(day: ReadWords.Day(year: year, month: 1, day: 1).number, text: String(year)))
            }
        } else {
            let every = max(1, (last - first) / 30 / 4)
            var month = start.year * 12 + start.month
            while month <= end.year * 12 + end.month - 1 {
                marks.append(.init(day: ReadWords.Day(year: month / 12, month: month % 12 + 1, day: 1).number, text: String(ReadWords.months[month % 12].prefix(3))))
                month += every
            }
        }
        // The page's line comes down off the last of them.
        years = marks.filter { Double($0.day - first) / Double(last - first) < 0.86 && $0.day >= first }
    }

    var drawable: Bool { goes.count > 1 }
    var last: Go? { goes.last }

    func across(_ day: Int) -> Double { Double(day - from) / max(1, to - Double(from)) }

    func nearest(_ at: Double) -> Go? { goes.min { abs($0.at - at) < abs($1.at - at) } }

    /// "3:42 on 14 August 2025, your best then"
    func reading(_ go: Go) -> MeasureChart.Reading {
        let day = ReadWords.Day(number: go.day), of = cut.map { " of the last \($0)" } ?? ""
        return .init(figure: ReadWords.duration(go.seconds), when: "\(ReadWords.dayMonth(day)) \(day.year)",
                     note: go.record ? (cut == nil ? "The best there had been" : "The best\(of) by then")
                         : "The best\(of) by then was \(ReadWords.duration(go.best))")
    }

    /// "4 slower ones fall outside the picture."
    var note: String? {
        outside == 0 ? nil : "\(outside) slower one\(outside == 1 ? " falls" : "s fall") outside the picture."
    }
}

/// Two measures, a dot a day.
struct ReadScatter: Equatable {
    struct Dot: Equatable, Identifiable {
        let id: Int
        let x: Double
        let y: Double
    }

    struct Step: Equatable, Identifiable {
        let id: Int
        /// Across the third it is the average of.
        let from: Double
        let to: Double
        let value: Double
        var middle: Double { (from + to) / 2 }
    }

    let dots: [Dot]
    let steps: [Step]
    let x: ReadScale
    let y: ReadScale
    /// Too far out to be drawn without squashing the rest.
    let outside: Int
    /// What a dot is: "days", "walks".
    let each: String

    init(_ link: ReadLink) {
        each = link.each
        let points = link.points.filter { $0.count == 2 && $0[0].isFinite && $0[1].isFinite }
        // One strange day should not squash three hundred others.
        let across = Self.kept(points.map { $0[0] }), up = Self.kept(points.map { $0[1] })
        let inside = points.filter { across.contains($0[0]) && up.contains($0[1]) }
        outside = points.count - inside.count
        dots = inside.enumerated().map { Dot(id: $0.offset, x: $0.element[0], y: $0.element[1]) }
        x = ReadScale(dots.map(\.x), format: link.x.format, count: 4)
        y = ReadScale(dots.map(\.y) + link.thirds.map(\.value), format: link.y.format, level: 0, count: 4)
        // The thirds are by number of days, so their edges are where the
        // sorted days are cut and not thirds of the way across.
        let sorted = points.map { $0[0] }.sorted(), drawn = dots.map(\.x).sorted()
        steps = link.thirds.count == 3 && sorted.count >= 3 ? (0..<3).map { index in
            let a = index * sorted.count / 3, b = min(sorted.count - 1, (index + 1) * sorted.count / 3)
            return Step(id: index, from: max(sorted[a], drawn.first ?? 0), to: min(sorted[b], drawn.last ?? 1), value: link.thirds[index].value)
        } : []
    }

    /// All of them, unless one end is out on its own: then the middle
    /// ninety-eight in a hundred, and half as far again.
    static func kept(_ values: [Double]) -> ClosedRange<Double> {
        let sorted = values.sorted()
        guard let low = sorted.first, let high = sorted.last else { return 0...1 }
        guard sorted.count >= 50 else { return low...high }
        let a = sorted[sorted.count / 100], b = sorted[sorted.count - 1 - sorted.count / 100]
        let room = (b - a) * 0.5
        return max(low, a - room)...min(high, b + room)
    }

    /// "4 days fall outside the picture." Nil when none do.
    var note: String? {
        outside == 0 ? nil : outside == 1 ? "One of the \(each) falls outside the picture." : "\(outside) \(each) fall outside the picture."
    }
}

/// A year's distance climbing, against the year before it.
struct YearChart: Equatable {
    struct Dot: Equatable, Identifiable {
        /// 0 on 1 January.
        let day: Int
        let value: Double
        var id: Int { day }
    }

    let now: [Dot]
    let last: [Dot]
    let ahead: TrainingRead.Ahead?
    /// Days in this year.
    let length: Int
    let scale: ReadScale
    let letters: [MeasureChart.Label]

    init(_ year: TrainingRead.Year) {
        now = Self.thinned(year.days)
        last = Self.thinned(year.last)
        ahead = year.ahead
        let number = Int(year.label) ?? 2025
        let leap = (number % 4 == 0 && number % 100 != 0) || number % 400 == 0
        length = leap ? 366 : 365
        scale = ReadScale(now.map(\.value) + last.map(\.value) + (ahead.map { [$0.high] } ?? []), format: .km, fromZero: true)
        let today = Double(max(0, year.days.count - 1)), wide = Double(length - 1)
        var start = 0
        letters = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31].enumerated().compactMap { index, days in
            let middle = start + days / 2
            start += days
            // The page's line comes down through today.
            guard abs(Double(middle) - today) / wide > 0.045 else { return nil }
            return MeasureChart.Label(day: middle, text: String(ReadWords.months[index].prefix(1)))
        }
    }

    /// One in three days is as fine as a phone can draw a year; the last is
    /// always kept.
    private static func thinned(_ values: [Double]) -> [Dot] {
        values.enumerated().compactMap { $0.offset % 3 == 0 || $0.offset == values.count - 1 ? Dot(day: $0.offset, value: $0.element) : nil }
    }

    var today: Dot? { now.last }

    /// Where last year has its name on it: on the side this year is not, or is
    /// not heading. Under the line it runs on to the right, and there it is
    /// kept clear of where the page's own line comes down through today.
    var named: (dot: Dot, under: Bool)? {
        guard let first = spot(0.4) else { return nil }
        if first.under, let today, (0..<45).contains(today.day - first.dot.day) { return spot(0.65) ?? first }
        return first
    }

    private func spot(_ share: Double) -> (dot: Dot, under: Bool)? {
        guard let dot = last.first(where: { Double($0.day) >= Double(length) * share }) else { return nil }
        return (dot, (reached(by: dot.day) ?? 0) > dot.value)
    }

    /// This year by a day of it: as it was, or as it is heading.
    private func reached(by day: Int) -> Double? {
        if let dot = now.first(where: { $0.day >= day }) { return dot.value }
        guard let today, let ahead else { return nil }
        let share = Double(day - today.day) / Double(max(1, length - 1 - today.day))
        return today.value + (ahead.value - today.value) * share
    }

    /// How far through the year today is, 0 to 1.
    var across: Double { min(1, Double(today?.day ?? 0) / Double(max(1, length - 1))) }

    /// At rest: where the year has got to, and where the last one had by now.
    func atRest(_ year: TrainingRead.Year) -> MeasureChart.Reading {
        .init(figure: year.figure, when: "\(year.label) so far", note: today.flatMap { reading(Double($0.day), year)?.note })
    }

    /// "14 March, 402 km. 388 km the year before", for a finger.
    func reading(_ at: Double, _ year: TrainingRead.Year) -> MeasureChart.Reading? {
        let day = min(length - 1, max(0, Int(at.rounded())))
        guard let first = ReadWords.Day(year.label + "-01-01") else { return nil }
        let when = ReadWords.dayMonth(ReadWords.Day(number: first.number + day))
        let then = year.last.isEmpty ? nil : year.last[min(day, year.last.count - 1)]
        let before = then.map { "\(ReadWords.figure($0, .km)) by then in \(year.lastLabel)" }
        guard year.days.indices.contains(day) else {
            return then.map { .init(figure: ReadWords.figure($0, .km), when: "\(when) \(year.lastLabel)") }
        }
        return .init(figure: ReadWords.figure(year.days[day], .km), when: when, note: before)
    }
}

/// The web of what goes with what: a place round a circle for each thing, and
/// a line for each link.
enum WebLayout {
    struct Spot: Equatable {
        let at: CGPoint
        /// The middle of where its name goes, clear of the circle.
        let name: CGPoint
        /// Which way its words run from the mark: -1 ends at it, 1 begins at
        /// it, 0 is over it.
        let side: Int
    }

    /// Between a mark and its name.
    static let gap: CGFloat = 5

    /// Round from the foot, clockwise, each with its name out to its own side
    /// in a box of `name`. The first is always at the foot, for the page's line
    /// to leave from, so its name stands clear to the right of that. PURE.
    static func spots(_ count: Int, in size: CGSize, radius: CGFloat, mark: CGFloat, name: CGSize) -> [Spot] {
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        return (0..<count).map { index in
            let angle = CGFloat.pi / 2 + 2 * CGFloat.pi * CGFloat(index) / CGFloat(max(1, count))
            let dx = cos(angle), dy = sin(angle)
            let at = CGPoint(x: centre.x + dx * radius, y: centre.y + dy * radius)
            if index == 0 {
                return Spot(at: at, name: CGPoint(x: at.x + gap * 2 + name.width / 2, y: at.y + mark / 2 + gap + name.height / 2), side: 1)
            }
            // Straight over the top is the only one with no side to go to.
            guard abs(dx) > 0.01 else { return Spot(at: at, name: CGPoint(x: at.x, y: at.y - mark / 2 - gap - name.height / 2), side: 0) }
            let side: CGFloat = dx > 0 ? 1 : -1
            return Spot(at: at, name: CGPoint(x: at.x + side * (mark / 2 + gap + name.width / 2), y: at.y), side: Int(side))
        }
    }

    /// The marks and the names' boxes, none of them over another. PURE.
    static func clear(_ spots: [Spot], mark: CGFloat, name: CGSize) -> Bool {
        let names = spots.map { CGRect(x: $0.name.x - name.width / 2, y: $0.name.y - name.height / 2, width: name.width, height: name.height) }
        let all = names + spots.map { CGRect(x: $0.at.x - mark / 2, y: $0.at.y - mark / 2, width: mark, height: mark) }
        return !names.indices.contains { index in
            all.indices.contains { $0 != index && names[index].insetBy(dx: 1, dy: 1).intersects(all[$0]) }
        }
    }

    /// How big a mark is, and the room its name has: two lines of it where they
    /// all clear each other, else one, else a smaller mark as well. PURE.
    static func fit(_ count: Int, in width: CGFloat) -> (mark: CGFloat, name: CGSize) {
        let sizes: [(mark: CGFloat, name: CGSize)] = [(34, CGSize(width: 62, height: 31)), (34, CGSize(width: 62, height: 16)), (26, CGSize(width: 62, height: 16))]
        return sizes.first { mark, name in
            let radius = Self.radius(in: width, mark: mark, name: name), size = CGSize(width: width, height: tall(radius, mark: mark, name: name))
            return clear(Self.spots(count, in: size, radius: radius, mark: mark, name: name), mark: mark, name: name)
        } ?? sizes[2]
    }

    /// How big the whole of it is, across a page this wide. PURE.
    static func size(_ count: Int, in width: CGFloat) -> CGSize {
        let (mark, name) = fit(count, in: width)
        return CGSize(width: width, height: tall(radius(in: width, mark: mark, name: name), mark: mark, name: name))
    }

    /// How far out they can stand and leave the widest name room at the edge. PURE.
    static func radius(in width: CGFloat, mark: CGFloat, name: CGSize) -> CGFloat {
        min(120, max(60, width / 2 - mark / 2 - gap - name.width - 8))
    }

    /// How tall it is: over the top one's name and under the foot's. PURE.
    static func tall(_ radius: CGFloat, mark: CGFloat, name: CGSize) -> CGFloat { 2 * (radius + mark / 2 + gap + name.height) }

    /// The bend of a line between two of them: in towards the middle, so
    /// neighbours do not lie along the rim. PURE.
    static func bend(_ a: CGPoint, _ b: CGPoint, centre: CGPoint, pull: CGFloat = 0.55) -> CGPoint {
        let middle = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        return CGPoint(x: middle.x + (centre.x - middle.x) * pull, y: middle.y + (centre.y - middle.y) * pull)
    }
}

/// The shape of a route, small enough to be a picture of it: north up, true to
/// its own proportions, in a square of one. PURE.
enum RouteShape {
    static func points(_ track: [(lat: Double, lon: Double)], most: Int = 140) -> [CGPoint] {
        guard track.count > 1 else { return [] }
        let step = max(1, track.count / most)
        var kept = track.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        if let last = track.last { kept.append(last) }
        let lats = kept.map(\.lat), lons = kept.map(\.lon)
        guard let south = lats.min(), let north = lats.max(), let west = lons.min(), let east = lons.max() else { return [] }
        // A degree of longitude is shorter the further from the equator.
        let squash = cos((south + north) / 2 * .pi / 180)
        let wide = (east - west) * squash, tall = north - south
        let side = max(wide, tall)
        // Round and round one spot is not a shape.
        guard side > 0.0002 else { return [] }
        return kept.map { point in
            CGPoint(x: 0.5 + ((point.lon - (west + east) / 2) * squash) / side, y: 0.5 - (point.lat - (south + north) / 2) / side)
        }
    }
}
