import Charts
import SwiftUI

// The pictures on the health pages behind the front one. What is on each is
// worked out in `ReadCharts.swift`; these only draw it.
//
// One idea runs through them: THE PICTURE'S OWN LINE BECOMES THE PAGE'S. The
// front page's line leaves its rings; a page about one measure draws that
// measure in the line's colour, comes down off today, and runs on through the
// stops. So a chart at the head of a page keeps its right-hand end clear, and
// writes its values in a gutter of its own on the left.
//
// One scale to a chart. One hue to a series. Words are ink, never the series'
// colour. Every one of them can be read with a finger, and says the same to
// VoiceOver, which steps along it.

enum ReadDraw {
    /// Between the last day and the right-hand edge.
    static let end: CGFloat = 8
    static let tall: CGFloat = 176
    /// The clear space under a head's chart that the line crosses the page in.
    static let sweep: CGFloat = 44
    /// How much of its colour a shaded stretch keeps.
    static func shade(_ poster: SRPosterInk?) -> Double { poster == nil ? 0.14 : 0.24 }
}

extension SRThread {
    /// The colour the page's line starts in, for a picture that draws the
    /// first of it.
    static func first(_ ramp: [Color], on poster: SRPosterInk?) -> Color {
        poster?.line ?? (SRPaint.current.thread ?? ramp).first ?? SR.accent
    }
}

/// Where a line has got to, with the page showing round it.
struct ReadEnd: View {
    let colour: Color
    /// The page, or the poster, behind it.
    let behind: Color
    var size: CGFloat = 11
    var open = false

    var body: some View {
        Circle()
            .fill(open ? behind : colour)
            .overlay { if open { Circle().strokeBorder(colour, lineWidth: 2.5) } }
            .frame(width: size, height: size)
            .background { Circle().fill(behind).padding(-2.5) }
    }
}

/// The plain setting of every chart here: its two scales, no axes but its own.
struct ReadPlot: ViewModifier {
    let x: ClosedRange<Double>
    let scale: ReadScale
    let lead: CGFloat
    let end: CGFloat
    let tall: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption) private var line: CGFloat = 15

    func body(content: Content) -> some View {
        // The top gridline's value stands on it, over the plot. At the largest
        // sizes that is in among the words above, so it is given its own room.
        let over = typeSize.isAccessibilitySize ? line : 0
        content
            .chartXScale(domain: x, range: .plotDimension(startPadding: lead, endPadding: end))
            .chartYScale(domain: scale.floor...scale.top, range: .plotDimension(startPadding: 0, endPadding: over))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .frame(height: tall + over)
    }
}

/// The hairlines across a chart, each with its value at the left.
struct ReadGrid: ChartContent {
    let scale: ReadScale
    let format: ReadFormat
    /// One of them that means something: "your normal".
    var level: (value: Double, name: String)? = nil

    var body: some ChartContent {
        // None so near the level that one's words would be over the other's.
        ForEach(scale.ticks.filter { tick in level.map { abs($0.value - tick) > (scale.top - scale.floor) * 0.12 } ?? true }, id: \.self) { tick in
            RuleMark(y: .value("Value", tick))
                .foregroundStyle(SR.line)
                .lineStyle(StrokeStyle(lineWidth: 1))
                .annotation(position: .top, alignment: .leading, spacing: 1) {
                    Text(ReadWords.tick(tick, format))
                        .font(SR.mono(11))
                        .foregroundStyle(SR.inkMuted)
                }
        }
        if let level {
            RuleMark(y: .value("Value", level.value))
                .foregroundStyle(SR.inkSecondary)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                .annotation(position: .top, alignment: .leading, spacing: 1) {
                    Text(level.name)
                        .font(SR.mono(11))
                        .foregroundStyle(SR.inkSecondary)
                }
        }
    }
}

extension ReadScale {
    /// How wide the values beside its gridlines are, so a line can start clear
    /// of them: "7h 30m" is twice "7h".
    func gutter(_ format: ReadFormat, least: CGFloat) -> CGFloat {
        max(least, (ticks.map { ReadFoot.wide(ReadWords.tick($0, format)) }.max() ?? 0) + 6)
    }
}

/// The words along the foot of a chart, each at its place across it.
struct ReadFoot: View {
    struct Word: Identifiable {
        let id: Int
        let text: String
        /// 0 to 1 across the days.
        let across: Double
        /// A finger is on it.
        var lit = false
        /// What says the same in less room.
        var letter: String? = nil
    }

    let words: [Word]
    var lead: CGFloat = 0
    var end: CGFloat = ReadDraw.end
    @ScaledMetric(relativeTo: .caption) private var tall: CGFloat = 16

    /// How wide a word is in the type it is written in here.
    static func wide(_ text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: SRType.roundedUI(SR.labelFloor, .medium, .caption1)]).width.rounded(.up)
    }

    var body: some View {
        GeometryReader { geo in
            ForEach(laid(geo.size.width), id: \.word.id) { place in
                Text(place.word.text)
                    .font(SR.mono(11))
                    .foregroundStyle(place.word.lit ? SR.ink : SR.inkMuted)
                    .fixedSize()
                    .position(x: place.x, y: geo.size.height / 2)
            }
        }
        .frame(height: tall)
        .accessibilityHidden(true)
    }

    /// All of them by their letters, where they have one and do not all fit.
    private func laid(_ width: CGFloat) -> [(word: Word, x: CGFloat)] {
        let whole = placed(words, width)
        let letters = words.compactMap { word in word.letter.map { Word(id: word.id, text: $0, across: word.across, lit: word.lit) } }
        return whole.count == words.count || letters.count < words.count ? whole : placed(letters, width)
    }

    /// Each under its place, unless that would run it off the end; and not at
    /// all where it would run into the one before, as at the largest type.
    private func placed(_ words: [Word], _ width: CGFloat) -> [(word: Word, x: CGFloat)] {
        var edge = -CGFloat.infinity
        var out: [(word: Word, x: CGFloat)] = []
        // From the left, whichever was thought of first.
        for word in words.sorted(by: { $0.across < $1.across }) {
            let at = lead + CGFloat(word.across) * max(0, width - lead - end), half = Self.wide(word.text) / 2
            let x = min(max(at, half), max(half, width - half))
            guard x - half >= edge else { continue }
            edge = x + half + 3
            out.append((word, x))
        }
        return out
    }
}

/// What a chart reads at rest, or under a finger: the figure large, and what it
/// is beside it.
struct ReadReading: View {
    let reading: MeasureChart.Reading?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            Text(reading?.figure ?? "—")
                .font(SR.Text.figure(38))
                .foregroundStyle(SR.ink)
                .lineLimit(1)
                .fixedSize()
            VStack(alignment: .leading, spacing: 0) {
                Text(reading?.when ?? " ")
                    .foregroundStyle(SR.inkSecondary)
                // Its line is kept, so nothing moves as a finger does.
                Text(reading?.note ?? " ")
                    .foregroundStyle(SR.inkMuted)
            }
            .font(SR.Text.secondary(14))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}

extension View {
    /// A picture as one thing to VoiceOver: what it is, what it says, and a
    /// swipe up or down to step along it.
    func readAloud(_ label: String, _ value: String, identifier: String, step: ((Int) -> Void)? = nil) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityIdentifier(identifier)
            .modifier(ReadStepped(step: step))
    }
}

private struct ReadStepped: ViewModifier {
    let step: ((Int) -> Void)?

    func body(content: Content) -> some View {
        if let step {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}

// MARK: - A measure over its days

/// One measure over a fortnight, a season or a year, in the normal it sits in.
/// `leaves`: this is the head of a page, and the page's line comes down off
/// today.
struct MeasureChartView: View {
    let chart: MeasureChart
    let name: String
    let colour: Color
    var ramp: [Color] = []
    var leaves = false
    @Binding var touched: Double?
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 38

    private var gutter: CGFloat { chart.scale.gutter(chart.format, least: least) }

    var body: some View {
        let ink = leaves ? SRThread.first(ramp, on: poster) : poster?.mark ?? colour
        let behind = poster?.ground ?? SR.paper
        let dot = touched.flatMap { chart.nearest($0) }
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ReadGrid(scale: chart.scale, format: chart.format)
                normal(ink)
                each(ink)
                line(ink)
                if leaves, let last = chart.last {
                    RuleMark(x: .value("Day", Double(chart.to)), yStart: .value("Foot", chart.scale.floor), yEnd: .value("Now", last.value))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width))
                }
                ends(dot, ink: ink, behind: behind)
            }
            .modifier(ReadPlot(x: Double(chart.from)...Double(max(chart.to, chart.from + 1)), scale: chart.scale,
                               lead: gutter, end: ReadDraw.end, tall: ReadDraw.tall))
            .srChartTouch($touched)
            .overlay(alignment: .bottomTrailing) {
                if leaves { ReadLeave().padding(.trailing, ReadDraw.end - 0.5) }
            }
            ReadFoot(words: chart.dates.map { .init(id: $0.day, text: $0.text, across: chart.across($0.day)) }, lead: gutter)
        }
        .animation(nil, value: touched)
        .readAloud("\(name), \(chart.span.label.lowercased())", chart.reading(dot)?.spoken ?? "", identifier: "health-chart") { step in
            touched = chart.step(step, from: dot).map { Double($0.day) }
        }
    }

    @ChartContentBuilder
    private func normal(_ ink: Color) -> some ChartContent {
        ForEach(chart.band) { band in
            AreaMark(x: .value("Day", Double(band.day)), yStart: .value("Low", band.low), yEnd: .value("High", band.high),
                     series: .value("Stretch", "normal \(band.run)"))
                .foregroundStyle(ink.opacity(ReadDraw.shade(poster)))
                .interpolationMethod(.monotone)
        }
    }

    /// Every day's own reading, behind a line of weeks.
    @ChartContentBuilder
    private func each(_ ink: Color) -> some ChartContent {
        ForEach(chart.days) { day in
            PointMark(x: .value("Day", Double(day.day)), y: .value(name, day.value))
                .symbolSize(9)
                .foregroundStyle(ink.opacity(0.42))
        }
    }

    @ChartContentBuilder
    private func line(_ ink: Color) -> some ChartContent {
        ForEach(chart.line) { dot in
            LineMark(x: .value("Day", Double(dot.day)), y: .value(name, dot.value), series: .value("Stretch", "line \(dot.run)"))
                .foregroundStyle(ink)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
        }
        // Few enough to be told apart; and a day on its own has no line.
        if chart.line.count <= 31 {
            ForEach(chart.line) { dot in
                PointMark(x: .value("Day", Double(dot.day)), y: .value(name, dot.value))
                    .symbolSize(22)
                    .foregroundStyle(ink)
            }
        }
    }

    @ChartContentBuilder
    private func ends(_ dot: MeasureChart.Dot?, ink: Color, behind: Color) -> some ChartContent {
        if let last = chart.last {
            PointMark(x: .value("Day", Double(last.day)), y: .value(name, last.value))
                .symbol { ReadEnd(colour: ink, behind: behind) }
        }
        if let dot {
            RuleMark(x: .value("Day", Double(dot.day)))
                .foregroundStyle(SR.inkGhost)
                .lineStyle(StrokeStyle(lineWidth: 1))
            PointMark(x: .value("Day", Double(dot.day)), y: .value(name, dot.value))
                .symbol { ReadEnd(colour: ink, behind: behind, size: 12, open: true) }
        }
    }
}

/// The point a page's line leaves its picture from.
struct ReadLeave: View {
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .srLineStart()
            .accessibilityHidden(true)
    }
}

// MARK: - Ahead

/// The last two months as they were, and the month to come: dotted, as the line
/// is to anything that has not happened, in the stretch it has usually landed.
struct AheadChartView: View {
    let chart: AheadChart
    let name: String
    let colour: Color
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 38

    private var gutter: CGFloat { chart.scale.gutter(chart.format, least: least) }

    var body: some View {
        let ink = poster?.mark ?? colour, later = poster?.line ?? SR.Hue.trips.onPage, behind = poster?.ground ?? SR.paper
        let from = Double(chart.from), to = Double(max(chart.to, chart.from + 1))
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ReadGrid(scale: chart.scale, format: chart.format)
                ForEach(chart.reach) { reach in
                    AreaMark(x: .value("Day", Double(reach.day)), yStart: .value("Low", reach.low), yEnd: .value("High", reach.high),
                             series: .value("Stretch", "reach"))
                        .foregroundStyle(later.opacity(ReadDraw.shade(poster)))
                        .interpolationMethod(.monotone)
                }
                ForEach(chart.behind) { dot in
                    LineMark(x: .value("Day", Double(dot.day)), y: .value(name, dot.value), series: .value("Stretch", "behind"))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                ForEach(chart.ahead) { dot in
                    LineMark(x: .value("Day", Double(dot.day)), y: .value(name, dot.value), series: .value("Stretch", "ahead"))
                        .foregroundStyle(later)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width, lineCap: .round, dash: [0.1, 7]))
                        .interpolationMethod(.monotone)
                }
                if let now = chart.ahead.first {
                    PointMark(x: .value("Day", Double(now.day)), y: .value(name, now.value))
                        .symbol { ReadEnd(colour: ink, behind: behind) }
                }
            }
            .modifier(ReadPlot(x: from...to, scale: chart.scale, lead: gutter, end: ReadDraw.end, tall: 140))
            ReadFoot(words: foot(from, to), lead: gutter)
        }
        .accessibilityHidden(true)
    }

    private func foot(_ from: Double, _ to: Double) -> [ReadFoot.Word] {
        var words = [ReadFoot.Word(id: 0, text: "Now", across: (0 - from) / (to - from))]
        if chart.from <= -42 { words.append(.init(id: -42, text: "6 weeks ago", across: (-42 - from) / (to - from))) }
        if chart.to >= 28 { words.append(.init(id: 24, text: "4 weeks on", across: (23 - from) / (to - from))) }
        return words
    }
}

// MARK: - Columns

/// A value a month, a day of the week, a year: bars from nought for a total,
/// dots for an average. The highest and lowest have their numbers; a finger
/// reads the rest.
struct ReadColumnsView: View {
    let columns: ReadColumns
    let colour: Color
    @Binding var touched: String?
    var tall: CGFloat = 74
    @Environment(\.srPoster) private var poster
    /// The air a number needs over the highest, and under the lowest.
    @ScaledMetric(relativeTo: .caption) private var over: CGFloat = 16
    @ScaledMetric(relativeTo: .caption) private var under: CGFloat = 14

    var body: some View {
        let ink = poster?.mark ?? colour, behind = poster?.ground ?? SR.paper, ends = columns.ends
        VStack(spacing: 2) {
            chart(ink: ink, behind: behind, ends: ends)
            // By hand: a chart cuts the words at its ends to "6…".
            ReadFoot(words: foot, end: 0)
        }
        .animation(nil, value: touched)
        .accessibilityHidden(true)
    }

    private var foot: [ReadFoot.Word] {
        let all = columns.columns, letters = columns.letters
        return all.indices.filter { !all[$0].label.isEmpty }.map { index in
            ReadFoot.Word(id: index, text: all[index].label, across: (Double(index) + 0.5) / Double(all.count), lit: all[index].id == touched,
                          letter: letters?[index])
        }
    }

    private func chart(ink: Color, behind: Color, ends: Set<String>) -> some View {
        Chart {
            if !columns.fromZero {
                ForEach(columns.columns.filter { $0.value != nil }) { column in
                    LineMark(x: .value("When", column.id), y: .value("Value", column.value ?? 0))
                        .foregroundStyle(ink.opacity(0.42))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
            ForEach(columns.columns.filter { $0.value != nil }) { column in
                mark(column, ink: ink, behind: behind, named: ends.contains(column.id) || column.id == touched)
            }
        }
        .chartXScale(domain: columns.columns.map(\.id))
        // Air over the top for the number on the highest, and under the foot
        // for the one on the lowest dot.
        .chartYScale(domain: columns.scale.floor...columns.scale.top,
                     range: .plotDimension(startPadding: columns.fromZero ? 0 : under, endPadding: over))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        // The plot keeps its own height, whatever its numbers need.
        .frame(height: tall + (columns.fromZero ? 0 : under - 14) + over - 16)
        .srChartTouch($touched)
    }

    @ChartContentBuilder
    private func mark(_ column: ReadColumns.Column, ink: Color, behind: Color, named: Bool) -> some ChartContent {
        let value = column.value ?? 0, loud = column.lit || column.id == touched
        if columns.fromZero {
            BarMark(x: .value("When", column.id), y: .value("Value", value), width: .ratio(0.72))
                .cornerRadius(4)
                .foregroundStyle(loud ? ink : ink.opacity(0.42))
                .annotation(position: .top, spacing: 2) { if named { number(column) } }
        } else {
            PointMark(x: .value("When", column.id), y: .value("Value", value))
                .symbol { ReadEnd(colour: ink, behind: behind, size: loud ? 11 : 8, open: !loud && !named) }
                .annotation(position: isLow(column) ? .bottom : .top, spacing: 2) { if named { number(column) } }
        }
    }

    private func isLow(_ column: ReadColumns.Column) -> Bool {
        column.value == columns.columns.compactMap(\.value).min()
    }

    /// Over a column, where the page has said what it is: no unit.
    private func number(_ column: ReadColumns.Column) -> some View {
        let units = columns.format == .pace || columns.format == .speed
        let said = column.said.map { said in units ? String(said.prefix { $0 != " " }) : said }
        return Text(column.short ?? said ?? ReadWords.tick((column.value ?? 0).rounded(to: columns.format), columns.format))
            .font(SR.mono(11))
            .foregroundStyle(SR.inkSecondary)
            .fixedSize()
    }
}

private extension Double {
    /// As much of it as fits over a column.
    func rounded(to format: ReadFormat) -> Double {
        switch format {
        case .hours, .minutes, .clock, .duration, .pace: return self
        case .strain, .breaths, .vo2, .speed, .number: return (self * 10).rounded() / 10
        // "8.4k": there is no room over a column for all of it.
        case .steps, .count, .km, .metres: return abs(self) >= 1000 ? (self / 100).rounded() * 100 : rounded()
        default: return rounded()
        }
    }
}

// MARK: - Along the way

/// One thing along another: the height of the ground, or the heart rate
/// through an outing. A finger reads it anywhere; the page writes what it says.
/// `leaves`: this is the head of a page, and the page's line comes down off the
/// end of it.
struct ReadTraceView: View {
    let chart: ReadTrace
    let name: String
    let colour: Color
    /// "Average"
    var level: (value: Double, name: String)? = nil
    /// Down to the foot, as ground is.
    var filled = false
    var ramp: [Color] = []
    var leaves = false
    /// What a page says over it (`ReadReading`, which VoiceOver is not told of).
    var said: String? = nil
    let identifier: String
    @Binding var touched: Double?
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 38

    private var gutter: CGFloat { chart.y.gutter(chart.up, least: least) }

    var body: some View {
        let ink = leaves ? SRThread.first(ramp, on: poster) : poster?.mark ?? colour
        let behind = poster?.ground ?? SR.paper, end = max(chart.dots.last?.x ?? 1, 0.001)
        let dot = touched.flatMap { chart.nearest($0) }
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ReadGrid(scale: chart.y, format: chart.up, level: level)
                if filled {
                    ForEach(chart.dots) { dot in
                        AreaMark(x: .value("Along", dot.x), yStart: .value("Foot", chart.y.floor), yEnd: .value(name, dot.y))
                            .foregroundStyle(ink.opacity(ReadDraw.shade(poster)))
                            .interpolationMethod(.monotone)
                    }
                }
                ForEach(chart.dots) { dot in
                    LineMark(x: .value("Along", dot.x), y: .value(name, dot.y))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: leaves ? 2.5 : 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
                away(ink, behind: behind)
                if let dot {
                    RuleMark(x: .value("Along", dot.x))
                        .foregroundStyle(SR.inkGhost)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                    PointMark(x: .value("Along", dot.x), y: .value(name, dot.y))
                        .symbol { ReadEnd(colour: ink, behind: behind, size: 12, open: true) }
                }
            }
            .modifier(ReadPlot(x: 0...end, scale: chart.y, lead: gutter, end: ReadDraw.end, tall: leaves ? ReadDraw.tall : 132))
            .srChartTouch($touched)
            .overlay(alignment: .bottomTrailing) {
                if leaves { ReadLeave().padding(.trailing, ReadDraw.end - 0.5) }
            }
            ReadFoot(words: chart.x.ticks.filter { $0 / end < (leaves ? 0.88 : 0.96) }.enumerated().map { index, tick in
                .init(id: index, text: ReadWords.tick(tick, chart.along) + (chart.along == .km ? " km" : ""), across: tick / end)
            }, lead: gutter)
        }
        .animation(nil, value: touched)
        .readAloud(name, dot.map { chart.spoken($0) } ?? [said, range].compactMap { $0 }.joined(separator: ". "), identifier: identifier) { step in
            touched = min(end, max(0, (touched ?? 0) + Double(step) * end / 20))
        }
    }

    /// The end of it, and the first of the page's line coming down from there.
    @ChartContentBuilder
    private func away(_ ink: Color, behind: Color) -> some ChartContent {
        if leaves, let last = chart.dots.last {
            RuleMark(x: .value("Along", last.x), yStart: .value("Foot", chart.y.floor), yEnd: .value(name, last.y))
                .foregroundStyle(ink)
                .lineStyle(StrokeStyle(lineWidth: SRThread.width))
            PointMark(x: .value("Along", last.x), y: .value(name, last.y))
                .symbol { ReadEnd(colour: ink, behind: behind) }
        }
    }

    private var range: String {
        guard let low = chart.dots.min(by: { $0.y < $1.y }), let high = chart.dots.max(by: { $0.y < $1.y }) else { return "" }
        return "From \(ReadWords.figure(low.y, chart.up)) to \(ReadWords.figure(high.y, chart.up))"
    }
}

// MARK: - Every go at a segment

/// Each go as a dot, quicker upwards, and the best there had been by then as
/// the line: it only ever climbs, and comes down off the last of them as the
/// page's.
struct EffortsPictureView: View {
    let picture: EffortsPicture
    let colour: Color
    var ramp: [Color] = []
    @Binding var touched: Double?
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 38

    /// Its scale is upside down, and its times are written the right way up.
    private var gutter: CGFloat {
        max(least, (picture.scale.ticks.map { ReadFoot.wide(ReadWords.duration(-$0)) }.max() ?? 0) + 6)
    }

    var body: some View {
        let ink = SRThread.first(ramp, on: poster), behind = poster?.ground ?? SR.paper, dots = poster?.mark ?? colour
        let on = touched.flatMap { picture.nearest($0) }
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                grid
                ForEach(picture.goes) { go in
                    PointMark(x: .value("Day", go.at), y: .value("Time", go.up))
                        .symbolSize(go.record ? 40 : 18)
                        .foregroundStyle(dots.opacity(go.record ? 1 : 0.42))
                }
                ForEach(picture.goes) { go in
                    LineMark(x: .value("Day", go.at), y: .value("Best by then", -go.best))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.stepEnd)
                }
                if let last = picture.last {
                    RuleMark(x: .value("Day", picture.to), yStart: .value("Foot", picture.scale.floor), yEnd: .value("Best", -last.best))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width))
                    PointMark(x: .value("Day", last.at), y: .value("Time", last.up))
                        .symbol { ReadEnd(colour: ink, behind: behind) }
                }
                if let on {
                    RuleMark(x: .value("Day", on.at))
                        .foregroundStyle(SR.inkGhost)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                    PointMark(x: .value("Day", on.at), y: .value("Time", on.up))
                        .symbol { ReadEnd(colour: ink, behind: behind, size: 12, open: true) }
                }
            }
            .modifier(ReadPlot(x: Double(picture.from)...picture.to, scale: picture.scale, lead: gutter, end: ReadDraw.end, tall: ReadDraw.tall))
            .srChartTouch($touched)
            .overlay(alignment: .bottomTrailing) { ReadLeave().padding(.trailing, ReadDraw.end - 0.5) }
            ReadFoot(words: picture.years.map { .init(id: $0.day, text: $0.text, across: picture.across($0.day)) }, lead: gutter)
            if let note = picture.note {
                Text(note).font(SR.mono(11)).foregroundStyle(SR.inkMuted).padding(.leading, gutter)
            }
        }
        .animation(nil, value: touched)
        .readAloud("Every go, quicker is higher", (on ?? picture.last).map { picture.reading($0).spoken } ?? "", identifier: "segment-goes") { step in
            guard let now = on ?? picture.last, let at = picture.goes.firstIndex(of: now) else { return }
            touched = picture.goes[min(picture.goes.count - 1, max(0, at + step))].at
        }
    }

    /// Times, written the right way up on a scale that is not.
    private var grid: some ChartContent {
        ForEach(picture.scale.ticks, id: \.self) { tick in
            RuleMark(y: .value("Time", tick))
                .foregroundStyle(SR.line)
                .lineStyle(StrokeStyle(lineWidth: 1))
                .annotation(position: .top, alignment: .leading, spacing: 1) {
                    Text(ReadWords.duration(-tick))
                        .font(SR.mono(11))
                        .foregroundStyle(SR.inkMuted)
                }
        }
    }
}

// MARK: - Two measures

/// A dot a day for two measures: one across, and up how far the other was from
/// normal. The averages of the thirds are the line through them, and at the head
/// of its page that line goes on to be the page's.
struct ReadScatterView: View {
    let chart: ReadScatter
    let link: ReadLink
    let colour: Color
    var ramp: [Color] = []
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 38

    private var gutter: CGFloat { chart.y.gutter(link.y.format, least: least) }

    var body: some View {
        let ink = SRThread.first(ramp, on: poster), behind = poster?.ground ?? SR.paper
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ReadGrid(scale: chart.y, format: link.y.format, level: (0, "Your normal"))
                ForEach(chart.dots) { dot in
                    PointMark(x: .value(link.x.label, dot.x), y: .value(link.y.label, dot.y))
                        .symbolSize(16)
                        .foregroundStyle((poster?.mark ?? colour).opacity(0.34))
                }
                ForEach(chart.steps) { step in
                    RuleMark(xStart: .value("From", step.from), xEnd: .value("To", step.to), y: .value("Average", step.value))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width, lineCap: .round))
                }
                if let last = chart.steps.last {
                    RuleMark(x: .value("End", chart.x.top), yStart: .value("Foot", chart.y.floor), yEnd: .value("Average", last.value))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width))
                    RuleMark(xStart: .value("From", last.to), xEnd: .value("To", chart.x.top), y: .value("Average", last.value))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width))
                    PointMark(x: .value("Middle", last.middle), y: .value("Average", last.value))
                        .symbol { ReadEnd(colour: ink, behind: behind) }
                }
            }
            .modifier(ReadPlot(x: chart.x.floor...chart.x.top, scale: chart.y, lead: gutter, end: ReadDraw.end, tall: 220))
            .overlay(alignment: .bottomTrailing) { ReadLeave().padding(.trailing, ReadDraw.end - 0.5) }
            ReadFoot(words: chart.x.ticks.filter { chart.x.up($0) < 0.88 }.enumerated().map { index, tick in
                .init(id: index, text: ReadWords.tick(tick, link.x.format), across: chart.x.up(tick))
            }, lead: gutter)
        }
        .readAloud("\(link.title), a dot a day", link.detail, identifier: "health-link-chart")
    }
}

// MARK: - A year against the last

/// This year's distance climbing to today, last year's behind it, and the way to
/// 31 December dotted.
struct YearChartView: View {
    let chart: YearChart
    let year: TrainingRead.Year
    let colour: Color
    var ramp: [Color] = []
    @Binding var touched: Double?
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 38

    private var gutter: CGFloat { chart.scale.gutter(.km, least: least) }

    var body: some View {
        let ink = SRThread.first(ramp, on: poster), behind = poster?.ground ?? SR.paper, later = poster?.line ?? SR.Hue.trips.onPage
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ReadGrid(scale: chart.scale, format: .km)
                before
                ahead(later)
                now(ink)
                if let today = chart.today {
                    RuleMark(x: .value("Day", Double(today.day)), yStart: .value("Foot", chart.scale.floor), yEnd: .value("Now", today.value))
                        .foregroundStyle(ink)
                        .lineStyle(StrokeStyle(lineWidth: SRThread.width))
                    PointMark(x: .value("Day", Double(today.day)), y: .value("Kilometres", today.value))
                        .symbol { ReadEnd(colour: ink, behind: behind) }
                }
                if let touched {
                    RuleMark(x: .value("Day", min(Double(chart.length - 1), max(0, touched))))
                        .foregroundStyle(SR.inkGhost)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
            }
            .modifier(ReadPlot(x: 0...Double(chart.length - 1), scale: chart.scale, lead: gutter, end: ReadDraw.end, tall: ReadDraw.tall))
            .srChartTouch($touched)
            .overlay {
                // Today is wherever in the year it is.
                GeometryReader { geo in
                    ReadLeave()
                        .position(x: gutter + CGFloat(chart.across) * max(0, geo.size.width - gutter - ReadDraw.end), y: geo.size.height)
                }
                .allowsHitTesting(false)
            }
            ReadFoot(words: chart.letters.map { .init(id: $0.day, text: $0.text, across: Double($0.day) / Double(chart.length - 1)) }, lead: gutter)
        }
        .animation(nil, value: touched)
        .readAloud("Distance this year", (chart.reading(touched ?? Double(chart.today?.day ?? 0), year)?.spoken) ?? year.figure,
                   identifier: "health-year-chart") { step in
            touched = min(Double(chart.length - 1), max(0, (touched ?? Double(chart.today?.day ?? 0)) + Double(step * 7)))
        }
    }

    /// Last year, quiet, with its name on it.
    @ChartContentBuilder
    private var before: some ChartContent {
        ForEach(chart.last) { dot in
            LineMark(x: .value("Day", Double(dot.day)), y: .value("Kilometres", dot.value), series: .value("Year", year.lastLabel))
                .foregroundStyle(SR.inkMuted)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        if let named = chart.named {
            PointMark(x: .value("Day", Double(named.dot.day)), y: .value("Kilometres", named.dot.value))
                .symbolSize(0)
                .annotation(position: named.under ? .bottomTrailing : .topLeading, spacing: 2) {
                    Text(year.lastLabel)
                        .font(SR.mono(11))
                        .foregroundStyle(SR.inkMuted)
                }
        }
    }

    @ChartContentBuilder
    private func ahead(_ later: Color) -> some ChartContent {
        if let ahead = chart.ahead, let today = chart.today, today.day < chart.length - 2 {
            let end = Double(chart.length - 1)
            AreaMark(x: .value("Day", Double(today.day)), yStart: .value("Low", today.value), yEnd: .value("High", today.value), series: .value("Year", "reach"))
                .foregroundStyle(later.opacity(ReadDraw.shade(poster)))
            AreaMark(x: .value("Day", end), yStart: .value("Low", ahead.low), yEnd: .value("High", ahead.high), series: .value("Year", "reach"))
                .foregroundStyle(later.opacity(ReadDraw.shade(poster)))
            LineMark(x: .value("Day", Double(today.day)), y: .value("Kilometres", today.value), series: .value("Year", "ahead"))
                .foregroundStyle(later)
                .lineStyle(StrokeStyle(lineWidth: SRThread.width, lineCap: .round, dash: [0.1, 7]))
            LineMark(x: .value("Day", end), y: .value("Kilometres", ahead.value), series: .value("Year", "ahead"))
                .foregroundStyle(later)
                .lineStyle(StrokeStyle(lineWidth: SRThread.width, lineCap: .round, dash: [0.1, 7]))
        }
    }

    @ChartContentBuilder
    private func now(_ ink: Color) -> some ChartContent {
        ForEach(chart.now) { dot in
            LineMark(x: .value("Day", Double(dot.day)), y: .value("Kilometres", dot.value), series: .value("Year", year.label))
                .foregroundStyle(ink)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}
