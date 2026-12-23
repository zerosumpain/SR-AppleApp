import SwiftUI

// Activities, on the line: the year as one climb, how lately has gone, how the
// long run has, what a quick one goes with, and where the year is heading.
// Every outing there has ever been is a page of its own (`OutingLogScreen`).

extension Sport {
    /// Colour is whose it is: a walk is the green that steps are everywhere.
    static func hue(_ type: String) -> SR.Hue {
        switch key(type) {
        case "run", "trail_run": return .health
        case "walk": return .steps
        case "ride", "mtb", "emtb": return .trips
        case "hike": return .wildmind
        case "swim": return .messages
        default: return .daydream
        }
    }
}

extension ActivityRow {
    /// What the pure words need of it (`OutingLine`).
    func outing(day: String) -> OutingLine.Outing {
        .init(sport: Sport.key(activityType), metres: distanceM, seconds: timeS, pace: paceSPerKm, paced: Sport.isPace(activityType),
              climb: elevationGainM, bpm: avgHeartrate, day: day, note: highlight.map { "\($0.label), \($0.detail)" })
    }

    /// "Tue 22 Dec", as it was lived.
    var shortDay: String {
        ActivityDay.key(self).flatMap { ReadWords.Day($0) }.map { ReadWords.short($0) } ?? TrailFormat.day(startDate)
    }

    var stop: SRStop {
        let hue = Sport.hue(activityType), outing = self.outing(day: shortDay)
        return SRStop(mark: .symbol(Sport.icon(activityType), hue), title: name, detail: OutingLine.detail(outing), figure: OutingLine.figure(outing),
                      titleLines: 2, detailLines: 3, tint: hue.onPage)
    }

    /// "Morning park loop, 7.42 km. Tue 22 Dec. 41:10 at 5:33 /km. From Apple Health"
    var spoken: String {
        let outing = self.outing(day: shortDay)
        return [ReadWords.spoken(name, OutingLine.figure(outing), OutingLine.detail(outing)), originLine.isEmpty ? nil : "From \(originLine)"]
            .compactMap { $0 }.joined(separator: ". ")
    }
}

/// One outing as a stop, opening its own page.
struct OutingStop: View {
    let row: ActivityRow
    var span: LineSpan? = nil
    var ramp: [Color] = []
    @EnvironmentObject private var router: Router

    var body: some View {
        Button {
            SRHaptic.tap()
            router.push(ActivityRef(id: row.id, name: row.name), on: .health)
        } label: {
            SRStopRow(stop: row.stop, span: span, ramp: ramp)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("outing-\(row.id)")
    }
}

// MARK: - Activities

/// `GET api/native/health/training`, and the newest few rows of the log. The
/// year may fail on its own: what is left is the week, the last few, and the
/// way on to the rest.
struct ActivitiesScreen: View {
    /// The front page's week and bests, handed down.
    var week: HealthWeek? = nil
    var records: [HealthRecordHighlight] = []
    @StateObject private var training = ReadStore<TrainingRead>(ReadPath.training)
    @ObservedObject private var recent = ActivitiesStore.shared
    @EnvironmentObject private var router: Router
    @State private var touched: Double?

    private static let few = 5
    private let hue = SR.Hue.health

    var body: some View {
        ReadPage(title: "Activities", ramp: [hue.onPage], identifier: "activities", asOf: training.asOf,
                 refresh: {
                     async let year: Void = training.load(fresh: true)
                     async let rows: Void = recent.load()
                     _ = await (year, rows)
                 }) {
            if let read = training.value {
                year(read)
                lately(read.lately).srPoster(1, room: 10, foot: 8)
                long(read).srPoster(2, foot: 8)
                ahead(read).srPoster(3, foot: 8)
            } else if !training.settled || (recent.rows.isEmpty && recent.state != .loaded) {
                ReadWaiting(state: training.settled ? recent.state : .loading, what: "Your training", retry: again)
            } else {
                // The year did not come. The outings did.
                ReadTop(sentence: week.map { OutingLine.week(outings: $0.activities, km: $0.distanceKm, minutes: $0.durationMinutes) } ?? OutingLine.noYear,
                        identifier: "activities-sentence")
                    .srPoster(0)
                lately([]).srPoster(1, room: 10, foot: 8)
                bests.srPoster(2, foot: records.isEmpty ? 0 : 8)
                ways.srPoster(3, foot: 8)
            }
        }
        .task {
            async let year: Void = training.load()
            async let rows: Void = recent.load()
            _ = await (year, rows)
        }
    }

    private func again() {
        Task {
            await training.load()
            await recent.load()
        }
    }

    // MARK: The year

    private func year(_ read: TrainingRead) -> some View {
        let chart = YearChart(read.year)
        return VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: LineSentence(read.lead), identifier: "activities-sentence")
            if chart.now.count > 1 {
                VStack(alignment: .leading, spacing: 0) {
                    ReadReading(reading: touched.flatMap { chart.reading($0, read.year) } ?? chart.atRest(read.year))
                        .padding(.bottom, 6)
                    YearChartView(chart: chart, year: read.year, colour: hue.onPage, ramp: [hue.onPage], touched: $touched)
                        .srLampHere()
                    Color.clear.frame(height: ReadDraw.sweep)
                }
                .padding(.horizontal, SRLine.trailing)
            }
        }
        .srPoster(0)
    }

    // MARK: Lately

    private func lately(_ stops: [ReadStop]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The last one is the first of the few below.
            ForEach(stops.filter { $0.key != "last" || recent.rows.isEmpty }) { ReadStopRow(stop: $0, hue: hue, symbol: "figure.run") }
            if !recent.rows.isEmpty {
                SRLineHeading(text: "The last few")
                ForEach(recent.rows.prefix(Self.few)) { OutingStop(row: $0) }
            }
            ReadDoor(title: "Every outing", detail: "Month by month, back to the first", symbol: "list.bullet", hue: hue,
                     identifier: "activities-log") {
                router.push(HealthRoute.log, on: .health)
            }
        }
    }

    // MARK: The long view

    private func long(_ read: TrainingRead) -> some View {
        // A month with one outing in it is still that month's total.
        let months = ReadColumns.months(read.months, format: .km, fromZero: true, few: 0, told: ReadColumns.judgedWhole(read.months))
        return VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "The long view")
            ForEach(read.long.filter { $0.key != "months" }) { ReadStopRow(stop: $0, hue: hue, symbol: "figure.run") }
            if months.drawable {
                ReadColumnsStop(stop: read.long.first { $0.key == "months" } ?? ReadStop(key: "months", title: "Month by month"), columns: months, hue: hue)
            }
            if !read.sports.isEmpty {
                SRLineHeading(text: "What it\u{2019}s made of")
                ForEach(read.sports.prefix(6)) { sport($0) }
            }
            bests
        }
    }

    /// "Walks, 212h. 62% of the time. 1,102 km · 10:21 /km lately"
    private func sport(_ sport: TrainingRead.Sport) -> some View {
        let hue = Sport.hue(sport.sport), share = Int((sport.share * 100).rounded())
        let detail = "\(share == 0 ? "Under 1%" : "\(share)%") of the time. \(sport.detail)"
        return SRStopRow(stop: SRStop(mark: .symbol(Sport.icon(sport.sport), hue), title: sport.label, detail: detail, figure: sport.figure,
                                      trend: .bars(sport.trend), trendColour: hue.onPage, titleLines: 2, detailLines: 4, tint: hue.onPage))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ReadWords.spoken(sport.label, sport.figure, detail))
            .accessibilityIdentifier("sport-\(sport.sport)")
    }

    /// The front page's records: the ones to beat.
    @ViewBuilder
    private var bests: some View {
        if !records.isEmpty {
            SRLineHeading(text: "Your bests")
            ForEach(records) { record in
                SRStopRow(stop: SRStop(mark: .symbol("trophy.fill", hue), title: OutingLine.record(record.label), detail: record.date.map { OutingLine.day($0) ?? $0 },
                                       figure: record.display, titleLines: 2, tint: hue.onPage))
                    .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Ahead, and further in

    private func ahead(_ read: TrainingRead) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadLinks(links: read.links, unlinked: read.unlinked, subject: "Pace", heading: "What goes with a quick one")
            if !read.ahead.isEmpty {
                SRLineHeading(text: "What\u{2019}s ahead")
                ForEach(read.ahead) { ReadStopRow(stop: $0, hue: hue, symbol: "figure.run", later: true) }
                if read.year.ahead != nil {
                    ReadSays(text: "The month and the year are your last ninety days carried on, give or take how far out that has been before.", identifier: "read-record")
                }
            }
            ways
        }
    }

    private var ways: some View {
        VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "Further in")
            ReadDoor(title: "Segments", detail: "The stretches you have covered more than once", symbol: "flag.checkered", hue: .steps,
                     identifier: "activities-segments") {
                router.push(HealthRoute.segments, on: .health)
            }
            ReadDoor(title: "Routes", detail: "Somewhere to go next", symbol: "map.fill", hue: .trips, identifier: "activities-routes") {
                router.push(HealthRoute.routes, on: .health)
            }
        }
    }
}

// MARK: - Every outing

/// The whole log, newest first, by the month it was lived in: "December, 12
/// outings, 84.2 km" is how anybody remembers one. Each month stands on the
/// next of the page's posters, and each row draws its own length of the line,
/// since a list has only the rows near the screen.
struct OutingLogScreen: View {
    @StateObject private var store = ActivitiesStore(pageSize: 30)
    @State private var sport: String?

    private static let all = "all"

    private enum Row: Identifiable {
        case month(Month)
        case outing(ActivityRow, poster: Int)
        case more
        case nothing(String)

        var id: String {
            switch self {
            case .month(let month): return "month-\(month.key)"
            case .outing(let row, _): return row.id
            case .more: return "more"
            case .nothing: return "nothing"
            }
        }
    }

    private struct Month {
        let key: String
        let poster: Int
        var rows: [ActivityRow]
        /// Its first page is in and so is its last: the total is a total.
        var whole = true
    }

    var body: some View {
        let months = self.months, rows = self.rows(months)
        // It leaves from the first outing, not from the month over it.
        let spans = [LineSpan(above: .none, below: .none)] + LineSpan.run(later: rows.dropFirst().map { _ in false })
        let ramp = SRPaint.current.thread ?? [SR.Hue.health.onPage, SR.Hue.steps.onPage]
        List {
            if store.rows.isEmpty && store.state != .loaded {
                ReadWaiting(state: store.state, what: "Your log", retry: again).srInkRow(poster: 0)
            } else {
                ReadTop(sentence: sentence(months.first), identifier: "log-sentence").srInkRow(poster: 0)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    draw(row, span: spans[index], ramp: ramp)
                }
            }
        }
        // Edge to edge, and each row as tall as what is in it, or the line
        // would have gaps.
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .accessibilityIdentifier("activity-log")
        .srRefreshable { await store.load() }
        .srPinnedStrip {
            if chips.count > 2 {
                SRChipStrip(chips: chips, selected: sport ?? Self.all, identifier: "log-sport") { chip in
                    sport = chip.id == Self.all ? nil : chip.id
                }
            }
        }
        .srGround(.vital, page: .health)
        .navigationTitle("Every outing")
        .navigationBarTitleDisplayMode(.inline)
        .task { if store.rows.isEmpty { await store.load() } }
    }

    private func again() {
        Task { await store.load() }
    }

    /// Not the row's own `.task`: see `ActivitiesStore.loadMore`.
    private func more() {
        Task { await store.loadMore() }
    }

    @ViewBuilder
    private func draw(_ row: Row, span: LineSpan, ramp: [Color]) -> some View {
        switch row {
        case .month(let month):
            SRLineHeading(text: heading(month), span: span, ramp: ramp).srInkRow(poster: month.poster)
        case .outing(let outing, let poster):
            OutingStop(row: outing, span: span, ramp: ramp).srInkRow(poster: poster)
        case .more where store.stuck:
            Button {
                SRHaptic.tap()
                more()
            } label: {
                SRStopRow(stop: SRStop(mark: .ring(SR.warn), title: "The rest didn\u{2019}t come", detail: "Tap to try again"), span: span, ramp: ramp)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("log-more-retry")
            .srInkRow(poster: months.last?.poster ?? 0)
        case .more:
            // The list going on is what every list on a phone does; a "More"
            // at the end is a control you have to find.
            SRLineRow(mark: .ring(SR.inkGhost), span: span, ramp: ramp) {
                ProgressView().tint(SR.accent)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading more")
            .srInkRow(poster: months.last?.poster ?? 0)
            .onAppear { more() }
            // Still in sight after a page of other sports: on to the next. Or
            // it came into sight while the top was being read again.
            .onChange(of: store.nextBefore) { more() }
            .onChange(of: store.state) { more() }
        case .nothing(let words):
            SRStopRow(stop: SRStop(mark: .ring(SR.inkGhost), title: words), span: span, ramp: ramp).srInkRow(poster: 0)
        }
    }

    // MARK: What is on it

    private var shown: [ActivityRow] {
        guard let sport else { return store.rows }
        return store.rows.filter { Sport.key($0.activityType) == sport }
    }

    private var chips: [SRChip] {
        let counts = Dictionary(grouping: store.rows, by: { Sport.key($0.activityType) }).mapValues(\.count)
        let sports = counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
        return [SRChip(id: Self.all, title: "All")] + sports.map { SRChip(id: $0.key, title: Sport.label($0.key), icon: Sport.icon($0.key)) }
    }

    /// The rows arrive newest first, and this keeps their order.
    private var months: [Month] {
        var out: [Month] = []
        for row in shown {
            let key = ActivityDay.key(row).map { String($0.prefix(7)) } ?? "earlier"
            if out.last?.key == key {
                out[out.count - 1].rows.append(row)
            } else {
                out.append(Month(key: key, poster: out.count % 4, rows: [row]))
            }
        }
        // The oldest may only be half in: half a month's total is a wrong one.
        if store.hasMore, !out.isEmpty { out[out.count - 1].whole = false }
        return out
    }

    private func rows(_ months: [Month]) -> [Row] {
        var rows = months.flatMap { month in [Row.month(month)] + month.rows.map { .outing($0, poster: month.poster) } }
        if store.hasMore {
            rows.append(.more)
        } else if rows.isEmpty {
            rows.append(.nothing(sport == nil ? "No outings yet" : "None in this sport"))
        }
        return rows
    }

    private func sentence(_ newest: Month?) -> LineSentence {
        guard let newest, newest.key != "earlier" else { return OutingLine.log(month: "", tally: .init(), whole: false, sport: sport) }
        return OutingLine.log(month: String(ReadWords.month(newest.key).split(separator: " ").first ?? ""), tally: tally(newest), whole: newest.whole, sport: sport)
    }

    /// Counted the way the Activities page counts it, or the two would give
    /// one month two totals.
    private func tally(_ month: Month) -> OutingLine.Tally {
        OutingLine.tally(month.rows.map { (outing: $0.outing(day: $0.shortDay), caught: $0.origin == "companion") })
    }

    /// "December 2026, 12 outings, 84.2 km"
    private func heading(_ month: Month) -> String {
        let name = month.key == "earlier" ? "Earlier" : ReadWords.month(month.key)
        return month.whole ? OutingLine.heading(name, tally(month)) : name
    }
}
