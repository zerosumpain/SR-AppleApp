import Charts
import SwiftUI

// How the two of them have been, day by day.
//
// A row says where each stands now, with the last month of both as one small
// drawing; opened, it is a chart that can be read a day at a time. There is one
// scale to a chart, and JKai's line is the heavier and ends in a filled dot
// where Wren's ends in an open one, so they are told apart without their
// colours. A stretch nobody measured is a gap in the line.

/// A trend, closed: what it is, the last month, and where each of them is.
struct WildmindTrendRow: View {
    let trend: WildmindDigest.Trend
    let trends: WildmindDigest.Trends
    let span: WildmindLine.Span
    let names: (main: String, companion: String)
    let hue: SR.Hue
    let isOpen: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let people = [WildmindWho.main, WildmindWho.companion]

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let colour = WildmindTone.drawn(hue)
        SRLineRow(mark: isOpen ? .dot(colour) : .ring(colour)) {
            let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 13))
            layout {
                SRStopWords(title: trend.label, detail: WildmindLine.unit(trend), titleLines: 2)
                if !large { Spacer(minLength: 0) }
                HStack(spacing: 13) {
                    if !isOpen {
                        WildmindTwin(trend: trend, trends: trends, span: span)
                    }
                    VStack(alignment: large ? .leading : .trailing, spacing: 1) {
                        ForEach(Self.people, id: \.self) { who in
                            if let value = WildmindLine.latest(trend, who) {
                                HStack(spacing: 6) {
                                    WildmindDot(who: who, size: 8)
                                    Text(WildmindLine.reading(value, trend))
                                        .font(SRType.rounded(15, .heavy, .subheadline).monospacedDigit())
                                        .foregroundStyle(SR.ink)
                                }
                            }
                        }
                    }
                    .fixedSize()
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(isOpen ? "Closes the chart" : "Opens the chart")
    }

    private var spoken: String {
        let each = [(WildmindWho.main, names.main), (WildmindWho.companion, names.companion)].compactMap { who, name in
            WildmindLine.latest(trend, who).map { "\(name) \(WildmindLine.reading($0, trend))" }
        }
        return ([trend.label] + each).joined(separator: ", ")
    }
}

/// Both of them over the same days, small, on one scale.
private struct WildmindTwin: View {
    let trend: WildmindDigest.Trend
    let trends: WildmindDigest.Trends
    let span: WildmindLine.Span

    var body: some View {
        Canvas { context, size in
            let both = [WildmindWho.companion, WildmindWho.main].map { (who: $0, dots: WildmindLine.dots(trend, $0, span, trends)) }
            let all = both.flatMap { $0.dots }
            guard let from = all.map(\.day).min(), let to = all.map(\.day).max(), to > from,
                  let low = all.map(\.value).min(), let high = all.map(\.value).max() else { return }
            let inset: CGFloat = 3.5
            let wide = size.width - inset * 2, tall = size.height - inset * 2
            func point(_ dot: WildmindLine.Dot) -> CGPoint {
                let up = high > low ? CGFloat((dot.value - low) / (high - low)) : 0.5
                return CGPoint(x: inset + wide * CGFloat((dot.day - from) / (to - from)), y: inset + tall * (1 - up))
            }
            for one in both {
                let main = one.who == WildmindWho.main
                let colour = WildmindTone.of(who: one.who)
                var path = Path()
                var run: Int?
                for dot in one.dots {
                    if dot.run == run { path.addLine(to: point(dot)) } else { path.move(to: point(dot)) }
                    run = dot.run
                }
                context.stroke(path, with: .color(colour.opacity(main ? 0.8 : 0.65)), style: StrokeStyle(lineWidth: main ? 1.8 : 1.3, lineCap: .round, lineJoin: .round))
                guard let last = one.dots.last.map(point) else { continue }
                let end = Path(ellipseIn: CGRect(x: last.x - 2.75, y: last.y - 2.75, width: 5.5, height: 5.5))
                context.fill(end, with: .color(main ? colour : SR.paper))
                if !main { context.stroke(end, with: .color(colour), lineWidth: 1.5) }
            }
        }
        .frame(width: 60, height: 28)
        .accessibilityHidden(true)
    }
}

/// A trend, open: both lines over the days, and what each read on the day under
/// a finger.
struct WildmindTrendChart: View {
    let trend: WildmindDigest.Trend
    let trends: WildmindDigest.Trends
    let span: WildmindLine.Span
    let names: (main: String, companion: String)
    @State private var touched: Double?

    /// One unbroken stretch of one person's line.
    private struct Stretch: Identifiable {
        let who: String
        let run: Int
        let dots: [WildmindLine.Dot]
        var id: String { "\(who)-\(run)" }
    }

    private struct End: Identifiable {
        let who: String
        let dot: WildmindLine.Dot
        var id: String { who }
    }

    private static let people = [WildmindWho.companion, WildmindWho.main]

    private var stretches: [Stretch] {
        Self.people.flatMap { who in
            Dictionary(grouping: WildmindLine.dots(trend, who, span, trends), by: \.run)
                .sorted { $0.key < $1.key }
                .map { Stretch(who: who, run: $0.key, dots: $0.value) }
        }
    }

    private var days: [Double] { (span == .life ? trends.life : trends.recent).days }
    /// The day being read, snapped to one there is a figure for.
    private var day: Double? { touched.flatMap { WildmindLine.nearest($0, span, trends) } }

    var body: some View {
        let stretches = self.stretches
        VStack(alignment: .leading, spacing: 10) {
            reading
            if stretches.contains(where: { !$0.dots.isEmpty }), let from = days.first, let to = days.last, to > from {
                chart(stretches, from: from, to: to)
            } else {
                WildmindSays("Nothing is known about these days yet.", quiet: true)
            }
        }
        .padding(.bottom, 10)
        .animation(nil, value: touched)
    }

    /// Which day, and each of them on it: the key to the lines as well.
    private var reading: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(WildmindLine.when(day, trend, span, trends))
                .font(SR.Text.mono())
                .foregroundStyle(SR.inkMuted)
            HStack(spacing: 18) {
                person(WildmindWho.main, names.main)
                person(WildmindWho.companion, names.companion)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func person(_ who: String, _ name: String) -> some View {
        let value = day.map { WildmindLine.value(trend, who, on: $0, span, trends) } ?? WildmindLine.latest(trend, who)
        return HStack(spacing: 6) {
            WildmindDot(who: who)
            Text(name)
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkSecondary)
            Text(value.map { WildmindLine.reading($0, trend) } ?? "Not known")
                .font(SRType.rounded(15, .heavy, .subheadline).monospacedDigit())
                .foregroundStyle(value == nil ? SR.inkMuted : SR.ink)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func chart(_ stretches: [Stretch], from: Double, to: Double) -> some View {
        let scale = WildmindLine.scale(trend, stretches.flatMap(\.dots))
        return Chart {
            if let day {
                RuleMark(x: .value("Day", day))
                    .foregroundStyle(SR.inkGhost)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(stretches) { line($0) }
            ForEach(ends(stretches)) { end in
                PointMark(x: .value("Day", end.dot.day), y: .value(trend.label, end.dot.value))
                    .symbol { WildmindEnd(who: end.who) }
            }
        }
        .chartXScale(domain: from...to)
        .chartYScale(domain: scale)
        .chartXSelection(value: $touched)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(SR.line)
                AxisValueLabel {
                    if let day = value.as(Double.self) {
                        Text(HomeBriefing.grouped(Int(day)))
                            .font(SR.mono(11))
                            .foregroundStyle(SR.inkMuted)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(SR.line)
                AxisValueLabel {
                    if let tick = value.as(Double.self) {
                        Text(WildmindLine.number(tick))
                            .font(SR.mono(11))
                            .foregroundStyle(SR.inkMuted)
                    }
                }
            }
        }
        .frame(height: 168)
        .accessibilityLabel("\(trend.label), day by day")
    }

    @ChartContentBuilder
    private func line(_ stretch: Stretch) -> some ChartContent {
        let main = stretch.who == WildmindWho.main
        ForEach(stretch.dots) { dot in
            LineMark(x: .value("Day", dot.day), y: .value(trend.label, dot.value), series: .value("Whose", stretch.id))
                .foregroundStyle(WildmindTone.of(who: stretch.who))
                .lineStyle(StrokeStyle(lineWidth: main ? 2.6 : 1.7, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
        }
        // One day on its own, with gaps either side, has no line to be on.
        if stretch.dots.count == 1, let only = stretch.dots.first {
            PointMark(x: .value("Day", only.day), y: .value(trend.label, only.value))
                .symbolSize(14)
                .foregroundStyle(WildmindTone.of(who: stretch.who))
        }
    }

    /// Where each line ends, or where each is on the day being read.
    private func ends(_ stretches: [Stretch]) -> [End] {
        Self.people.compactMap { who in
            let dots = stretches.filter { $0.who == who }.flatMap(\.dots)
            let dot = day.map { day in dots.first { $0.day == day } } ?? dots.last
            return dot.map { End(who: who, dot: $0) }
        }
    }
}

/// The end of a line, with the page showing round it where it crosses another.
private struct WildmindEnd: View {
    let who: String

    var body: some View {
        WildmindDot(who: who, size: 9)
            .background { Circle().fill(SR.paper).padding(-2) }
    }
}

// MARK: - Every life

/// Every life there has been, a bar each, this one lit. A tap tells how one
/// ended.
struct WildmindLives: View {
    let lives: [WildmindDigest.Past]
    @State private var touched: String?

    /// The bars run the width of the page inside its margins.
    static let margin: CGFloat = SRLine.trailing

    var body: some View {
        let lit = told
        VStack(alignment: .leading, spacing: 10) {
            // Room for two lines, so the bars stay put as they are read.
            ZStack(alignment: .topLeading) {
                Text("\n").hidden()
                Text(lit.map { WildmindLine.told($0) } ?? "")
            }
            .font(SR.Text.secondary(15))
            .foregroundStyle(SR.inkSecondary)
            .accessibilityHidden(true)
            Chart(lives) { life in
                BarMark(x: .value("Life", String(life.n)), y: .value("Days", life.days), width: .fixed(width))
                    .cornerRadius(min(4, width / 3))
                    .foregroundStyle(colour(life, lit: lit))
            }
            .chartXScale(domain: lives.map { String($0.n) })
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartXSelection(value: $touched)
            .frame(height: 128)
        }
        .padding(.horizontal, Self.margin)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("How long each of \(lives.count) lives lasted")
        .accessibilityValue(lit.map { WildmindLine.told($0) } ?? "")
        .accessibilityIdentifier("wildmind-lives")
    }

    /// The one being read, or this one.
    private var told: WildmindDigest.Past? {
        lives.first { String($0.n) == touched } ?? lives.last
    }

    private var width: CGFloat { max(3, min(24, 250 / CGFloat(max(1, lives.count)))) }

    private func colour(_ life: WildmindDigest.Past, lit: WildmindDigest.Past?) -> Color {
        if life.n == lives.last?.n { return WildmindTone.drawn(.wildmind) }
        return life.n == lit?.n ? SR.inkSecondary : SR.inkGhost
    }
}
