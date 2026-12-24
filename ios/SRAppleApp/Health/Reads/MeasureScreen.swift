import SwiftUI

/// One measure, all the way through: recovery, HRV, resting heart rate, strain,
/// steps, breathing rate or VO₂max. (Sleep is the same page with last night in
/// it: `SleepAnalyticsScreen`.)
///
/// The sentence says how the week has been and against what. Under it is the
/// measure itself, in the normal it sits in, and that chart's own line comes
/// down off today and runs on through how lately has gone, how the year has,
/// what goes with it, and where it is heading.
///
/// `GET api/native/health/measures/<key>`. The words are the site's.
struct MeasureScreen: View {
    let key: String
    @StateObject private var store: ReadStore<MeasureRead>

    init(key: String) {
        self.key = key
        _store = StateObject(wrappedValue: ReadStore(ReadPath.measure(key)))
    }

    var body: some View {
        ReadPage(title: ReadMark.title(key), ramp: [ReadMark.hue(key).onPage], identifier: "health-measure-\(key)", asOf: store.asOf,
                 refresh: { await store.load(fresh: true) }) {
            if let read = store.value {
                MeasureLine(read: read)
            } else {
                ReadWaiting(state: store.state, what: ReadMark.title(key), retry: again)
            }
        }
        .task { await store.load() }
    }

    /// See `HealthScreen.reload`: an action that is only a `Task` is named.
    private func again() {
        Task { await store.load() }
    }
}

/// The page, for a measure on its own. `inside` is what a page has of its own
/// to say after lately, and `further` after what goes with it (on Sleep, last
/// night's stages, and what else was read overnight).
struct MeasureLine<Inside: View, Further: View>: View {
    let read: MeasureRead
    @ViewBuilder let inside: Inside
    @ViewBuilder let further: Further
    /// How far back the head looks, once somebody has chosen.
    @State private var chosen: MeasureChart.Span?
    @EnvironmentObject private var router: Router

    init(read: MeasureRead, @ViewBuilder inside: () -> Inside, @ViewBuilder further: () -> Further) {
        self.read = read
        self.inside = inside()
        self.further = further()
    }

    private var hue: SR.Hue { ReadMark.hue(read.key) }
    private var symbol: String { ReadMark.symbol(read.key) }

    var body: some View {
        let head = MeasureChart(read, span: MeasureChart.span(chosen, of: read))
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: LineSentence(read.lead), identifier: "health-measure-sentence")
            MeasureHead(read: read, chart: head, hue: hue, chosen: $chosen)
        }
        .srPoster(0)
        VStack(alignment: .leading, spacing: 0) {
            // Not the one the head is reading, which would be there twice.
            ForEach(read.lately.filter { head.last == nil || $0.key != head.stop }) { ReadStopRow(stop: $0, hue: hue, symbol: symbol) }
            if let normal = read.normal { ReadSays(text: "The shading is your normal. \(normal)", identifier: "read-normal") }
            inside
            long
        }
        .srPoster(1, room: 10, foot: 8)
        VStack(alignment: .leading, spacing: 0) {
            ReadLinks(links: read.links, unlinked: read.unlinked, subject: read.label)
            further
        }
        .srPoster(2, foot: read.links.isEmpty && read.unlinked == nil && Further.self == EmptyView.self ? 0 : 8)
        VStack(alignment: .leading, spacing: 0) {
            ahead
            about
        }
        .srPoster(3, foot: 8)
    }

    // MARK: The long view

    @ViewBuilder
    private var long: some View {
        let months = ReadColumns.months(read.months, format: read.format, fromZero: read.fromZero, told: ReadColumns.judged(read.months))
        let days = ReadColumns.weekdays(read.weekdays, format: read.format, fromZero: read.fromZero)
        if !read.long.isEmpty || months.drawable {
            SRLineHeading(text: "The long view")
            ForEach(read.long.filter { $0.key != "months" && $0.key != "weekdays" }) { ReadStopRow(stop: $0, hue: hue, symbol: symbol) }
            if months.drawable {
                ReadColumnsStop(stop: read.long.first { $0.key == "months" } ?? ReadStop(key: "months", title: "Month by month"), columns: months, hue: hue)
            }
            if days.drawable {
                ReadColumnsStop(stop: read.long.first { $0.key == "weekdays" } ?? ReadStop(key: "weekdays", title: "Days of the week"), columns: days, hue: hue)
            }
        }
    }

    // MARK: Ahead

    @ViewBuilder
    private var ahead: some View {
        if let ahead = read.ahead, let chart = AheadChart(ahead, mean: read.days.mean, format: read.format, fromZero: read.fromZero) {
            SRLineHeading(text: "What\u{2019}s ahead")
            ReadPicture(symbol: symbol, hue: hue, title: "The next four weeks", detail: "If they go as the last few have", later: true) {
                AheadChartView(chart: chart, name: read.label, colour: hue.onPage)
            }
            .accessibilityElement(children: .combine)
            ForEach(ahead.stops) { ReadStopRow(stop: $0, hue: hue, symbol: symbol, later: true) }
            ReadSays(text: "\(ahead.record) \(ahead.method)", identifier: "read-record")
        } else if let short = read.aheadShort {
            SRLineHeading(text: "What\u{2019}s ahead")
            ReadSays(text: short, identifier: "read-ahead-short")
        }
    }

    // MARK: About it

    @ViewBuilder
    private var about: some View {
        if let about = read.about {
            SRLineHeading(text: "About \(read.label == "HRV" || read.key == "vo2max" ? read.label : read.label.lowercased())")
            ReadSays(text: [about.what, about.moves, about.source].filter { !$0.isEmpty }.joined(separator: " "), identifier: "read-about")
        }
        if AccessStore.shared.allows(.chat) {
            SRLineRow(mark: nil) {
                Button {
                    router.ask("About my \(read.label == "HRV" || read.key == "vo2max" ? read.label : read.label.lowercased()): ",
                               refs: [.healthDay(TurnRef.localDay())])
                } label: {
                    SRAnswer(title: "Ask jkai about it", icon: "sparkle")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("read-ask")
                Spacer(minLength: 0)
            }
        }
    }
}

extension MeasureLine where Inside == EmptyView, Further == EmptyView {
    init(read: MeasureRead) { self.init(read: read) { EmptyView() } further: { EmptyView() } }
}

/// The head of a measure's page: how far back to look, what it reads, and the
/// measure itself, whose line goes on to be the page's.
struct MeasureHead: View {
    let read: MeasureRead
    let chart: MeasureChart
    let hue: SR.Hue
    @Binding var chosen: MeasureChart.Span?
    @State private var touched: Double?

    var body: some View {
        let spans = MeasureChart.spans(read), span = chart.span
        VStack(alignment: .leading, spacing: 0) {
            if spans.count > 1 {
                Picker("How far back", selection: Binding(get: { span }, set: { chosen = $0; touched = nil })) {
                    ForEach(spans) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("health-measure-span")
                .padding(.bottom, 12)
            }
            if chart.last != nil {
                ReadReading(reading: chart.reading(touched.flatMap { chart.nearest($0) }))
                    .padding(.bottom, 6)
                MeasureChartView(chart: chart, name: read.label, colour: hue.onPage, ramp: [hue.onPage], leaves: true, touched: $touched)
                    .id(span)
                    .srLampHere()
                Color.clear.frame(height: ReadDraw.sweep)
            }
        }
        .padding(.horizontal, SRLine.trailing)
    }
}
