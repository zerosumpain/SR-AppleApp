import SwiftUI

// The stretches covered more than once, and one of them. All of them: which
// way they are going, what is within reach, and when the bests came. One: every
// go there has been, quicker upwards, with the best there had been by then as
// the line, and that line goes on to be the page's.

extension SegmentRow {
    var tone: ReadTone {
        switch form?.direction {
        case "improving": return .good
        case "slipping": return .watch
        default: return .plain
        }
    }

    var stop: SRStop {
        let hue = SR.Hue.steps, tone = self.tone.tone.colour
        // Quicker is higher, wherever a time is drawn.
        let goes = (form?.spark ?? []).map { -$0 }, trend: LineTrend? = goes.count > 1 ? .days(goes) : nil
        return SRStop(mark: .symbol(terrainIcon, hue), title: name, detail: words, figure: bestDurationS.map(TrailFormat.duration),
                      trend: trend, trendColour: self.tone == .plain ? hue.onPage : tone, titleLines: 2, detailLines: 3, tint: hue.onPage)
    }

    /// "Getting quicker, −3.2%. 0.91 km climb at 4.1%, 7 goes"
    var words: String {
        let going: String? = form.flatMap { form in
            let by = form.deltaPct.map { ", \(TrailFormat.signedPercent($0))" } ?? ""
            switch form.direction {
            case "improving": return "Getting quicker" + by
            case "slipping": return "Getting slower" + by
            case "holding": return "Holding"
            default: return nil
            }
        }
        let steep = abs(gradientPct) >= 0.5 ? " at \(String(format: "%.1f%%", gradientPct).replacingOccurrences(of: "-", with: "−"))" : ""
        let ground = "\(TrailFormat.km(distanceM)) km \(terrain)\(steep), \(effortCount == 1 ? "1 go" : "\(effortCount) goes")"
        return [going, ground].compactMap { $0 }.joined(separator: ". ")
    }

    var spoken: String { ReadWords.spoken(name, bestDurationS.map { "best \(TrailFormat.duration($0))" }, words) }
}

/// One segment as a stop, opening its page.
struct SegmentStop: View {
    let row: SegmentRow
    @EnvironmentObject private var router: Router

    var body: some View {
        Button {
            SRHaptic.tap()
            router.push(SegmentRef(id: row.id, name: row.name), on: .health)
        } label: {
            SRStopRow(stop: row.stop)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("segment-\(row.id)")
    }
}

// MARK: - All of them

/// `GET api/native/health/segments`, and `…/overview` for what the whole of
/// them say, which may fail on its own. The bests that could go next are the
/// hub's, which the Health page already holds.
struct SegmentsScreen: View {
    @ObservedObject var hub: HealthHubStore
    @StateObject private var store = SegmentsStore()
    @StateObject private var overview = ReadStore<SegmentsRead>(ReadPath.segments)
    @EnvironmentObject private var router: Router
    @State private var going = Going.all
    @State private var whole = false

    private static let few = 12
    private let hue = SR.Hue.steps

    /// Which way they are going.
    enum Going: String, CaseIterable, Identifiable {
        case all, improving, holding, slipping

        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: return "All"
            case .improving: return "Quicker"
            case .holding: return "Holding"
            case .slipping: return "Slower"
            }
        }
    }

    var body: some View {
        ReadPage(title: "Segments", ramp: [hue.onPage], identifier: "segments", asOf: overview.asOf, refresh: refresh) {
            if store.rows.isEmpty, store.state != .loaded || !overview.settled {
                ReadWaiting(state: store.state, what: "Your segments", retry: again)
            } else {
                head.srPoster(0)
                VStack(alignment: .leading, spacing: 0) {
                    reach
                    ForEach(overview.value?.lately ?? []) { stop($0) }
                }
                .srPoster(1, room: 10, foot: 8)
                long.srPoster(2, foot: overview.value == nil ? 0 : 8)
                list.srPoster(3, foot: 8)
            }
        }
        .task {
            async let rows: Void = loadRows()
            async let all: Void = overview.load()
            async let near: Void = hub.load()
            _ = await (rows, all, near)
        }
    }

    private func loadRows() async {
        if store.rows.isEmpty { await store.load() }
    }

    private func refresh() async {
        // Not awaited: it is all of Health, and the pull ends when the segments
        // are back.
        Task { await hub.load(fresh: true) }
        async let rows: Void = store.load()
        async let all: Void = overview.load(fresh: true)
        _ = await (rows, all)
    }

    private func again() {
        Task { await store.load() }
    }

    // MARK: Which way they are going

    private var forms: SegmentsRead.Forms {
        if let forms = overview.value?.forms { return forms }
        func count(_ direction: String) -> Int { store.rows.filter { $0.form?.direction == direction }.count }
        let (up, level, down) = (count("improving"), count("holding"), count("slipping"))
        return .init(improving: up, holding: level, slipping: down, noRead: store.rows.count - up - level - down, total: store.rows.count)
    }

    private var head: some View {
        let forms = self.forms, lead = overview.value?.lead ?? []
        return VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: lead.isEmpty ? OutingLine.segments(quicker: forms.improving, slower: forms.slipping, of: forms.total) : LineSentence(lead),
                    identifier: "segments-sentence")
            if forms.improving + forms.holding + forms.slipping > 0 {
                ReadRing(parts: [.init(name: "getting quicker", count: forms.improving, shade: .good), .init(name: "holding", count: forms.holding, shade: .level),
                                 .init(name: "getting slower", count: forms.slipping, shade: .watch)],
                         counts: "compared", hue: hue,
                         note: forms.noRead > 0 ? "\(HomeBriefing.grouped(forms.noRead)) more with too few goes to say" : nil, identifier: "segments-forms")
                    .padding(.bottom, 34)
            }
        }
    }

    // MARK: Within reach

    /// As the site judged them. Told apart by name, so one the list does not
    /// hold still shows, and opens nothing.
    private var gettable: [HubDigest.Segments.Gettable] { hub.hub?.segments?.gettable ?? [] }

    @ViewBuilder
    private var reach: some View {
        if !gettable.isEmpty {
            SRLineHeading(text: "Bests within reach")
            ForEach(gettable) { near in
                let row = store.rows.first { $0.name == near.name }, id = near.segment ?? row?.id
                ReadTap(open: id.map { id in { router.push(SegmentRef(id: id, name: near.name), on: .health) } }) {
                    SRStopRow(stop: SRStop(mark: .symbol("scope", hue), title: near.name, detail: OutingLine.reach(near.detail, best: row?.bestDurationS),
                                           figure: String(format: "%.1f%% off", near.gapPct), titleLines: 2, detailLines: 2, tint: hue.onPage))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("segment-reach-\(id.map(String.init) ?? near.name)")
            }
            if !(overview.value?.lately ?? []).isEmpty { SRLineHeading(text: "Lately") }
        }
    }

    /// One of the site's. A stop about one segment ends in its number.
    @ViewBuilder
    private func stop(_ stop: ReadStop) -> some View {
        if let id = stop.about {
            Button {
                SRHaptic.tap()
                router.push(SegmentRef(id: id, name: store.rows.first { $0.id == id }?.name ?? "Segment"), on: .health)
            } label: {
                SRStopRow(stop: stop.drawn(hue, symbol: "flag.checkered"))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stop.spoken)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("read-\(stop.key)")
        } else {
            ReadStopRow(stop: stop, hue: hue, symbol: "flag.checkered")
        }
    }

    // MARK: The long view

    @ViewBuilder
    private var long: some View {
        if let read = overview.value {
            let months = ReadColumns.months(read.bests, format: .count, fromZero: true, few: 0)
            VStack(alignment: .leading, spacing: 0) {
                if months.drawable || !read.long.isEmpty { SRLineHeading(text: "The long view") }
                if months.drawable {
                    ReadColumnsStop(stop: read.long.first { $0.key == "months" }
                        ?? ReadStop(key: "months", title: "Bests a month", detail: "How many you set, over the last twelve"), columns: months, hue: hue)
                }
                ForEach(read.long.filter { $0.key != "months" }) { stop($0) }
            }
        } else {
            VStack(spacing: 0) {}
        }
    }

    // MARK: Every one

    private var shown: [SegmentRow] {
        going == .all ? store.rows : store.rows.filter { $0.form?.direction == going.rawValue }
    }

    private var list: some View {
        let shown = self.shown, forms = Set(store.rows.compactMap { $0.form?.direction })
        return VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "Most recently covered")
            if forms.subtracting(["unknown"]).count > 1 {
                SRLineRow(mark: nil) {
                    Picker("Which way they are going", selection: $going) {
                        ForEach(Going.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("segments-going")
                }
                .padding(.bottom, 4)
            }
            if shown.isEmpty {
                ReadSays(text: store.rows.isEmpty ? "None yet. One appears once the same stretch has been covered more than once."
                    : "None of the last \(store.rows.count).", identifier: "segments-none")
            }
            ForEach(whole ? shown : Array(shown.prefix(Self.few))) { SegmentStop(row: $0) }
            ReadMore(open: $whole, shown: Self.few, of: shown.count, identifier: "segments-all")
        }
    }
}

extension ReadStop {
    /// The segment a stop is about: "busiest:41".
    var about: Int? {
        let parts = key.split(separator: ":")
        return parts.count == 2 ? Int(parts[1]) : nil
    }
}

// MARK: - One of them

/// `GET api/native/health/segments/<id>`, and `…/trend`.
struct SegmentDetailScreen: View {
    let ref: SegmentRef
    @StateObject private var store = SegmentDetailStore()
    @StateObject private var trend: ReadStore<SegmentRead>
    /// See `ActivityDetailScreen.waited`.
    @State private var waited = false

    init(ref: SegmentRef) {
        self.ref = ref
        _trend = StateObject(wrappedValue: ReadStore(ReadPath.segment(ref.id)))
    }

    var body: some View {
        ReadPage(title: store.detail?.segment.row.name ?? ref.name, ramp: [SR.Hue.steps.onPage], identifier: "segment-detail", asOf: trend.asOf,
                 refresh: {
                     async let own: Void = store.load(ref.id)
                     async let rest: Void = trend.load(fresh: true)
                     _ = await (own, rest)
                 }) {
            if let detail = store.detail, trend.settled || waited {
                SegmentDetailBody(detail: detail, read: trend.value)
            } else {
                ReadWaiting(state: store.detail == nil ? store.state : .loading, what: "This segment", retry: again)
            }
        }
        .task {
            async let own: Void = loadOwn()
            async let rest: Void = trend.load()
            async let patience: Void = wait()
            _ = await (own, rest, patience)
        }
    }

    private func loadOwn() async {
        if store.detail == nil { await store.load(ref.id) }
    }

    private func wait() async {
        try? await Task.sleep(for: .seconds(0.9))
        waited = true
    }

    private func again() {
        Task { await store.load(ref.id) }
    }
}

/// The page itself, apart from its loading: see `ActivityDetailBody`.
struct SegmentDetailBody: View {
    let detail: SegmentDetailResponse
    var read: SegmentRead? = nil
    @EnvironmentObject private var router: Router
    @State private var touched: Double?
    @State private var year: String?
    @State private var whole = false

    /// The picture has every one of them; the list needs only the last few.
    static let few = 6
    private let hue = SR.Hue.steps

    private var row: SegmentRow { detail.segment.row }
    private var paced: Bool { Sport.isPace(row.activityType) }

    /// The goes in the segment's own sport, and the other bike's only where
    /// that is all there is, which is how the site takes them (SR-Health,
    /// `getSegmentTrend`). Newest first.
    private var own: [SegmentEffort] {
        let mine = detail.efforts.filter { Sport.sameBike($0.activityType, row.activityType) }
        return mine.isEmpty ? detail.efforts : mine
    }

    /// The site sends the last hundred with a segment, and every one there has
    /// been with what it reads in them.
    private var cut: Bool { detail.efforts.count >= 100 }
    private var best: Double? { (read?.goes ?? []).map(\.seconds).min() ?? (cut ? nil : own.map(\.durationS).min()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: sentence, identifier: "segment-sentence")
            goes
        }
        .srPoster(0)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(read?.lately ?? []) { ReadStopRow(stop: $0, hue: hue, symbol: "flag.checkered") }
            ground
        }
        .srPoster(1, room: 10, foot: 8)
        VStack(alignment: .leading, spacing: 0) {
            long
            if let read { ReadLinks(links: read.links, unlinked: read.unlinked, subject: "Your time", heading: "What goes with a quick one") }
            if let conditions = detail.segment.conditions, let words = Self.conditions(conditions), read?.links.contains(where: { $0.key == "temperature" }) != true {
                ReadSays(text: words, identifier: "segment-conditions")
            }
        }
        .srPoster(2, foot: 8)
        VStack(alignment: .leading, spacing: 0) {
            ahead
            each
        }
        .srPoster(3, foot: 8)
    }

    private var sentence: LineSentence {
        if let lead = read?.lead, !lead.isEmpty { return LineSentence(lead) }
        return OutingLine.segment(goes: max(own.count, row.effortCount), best: own.count == detail.efforts.count ? row.bestDurationS : best)
    }

    // MARK: Every go

    private var picture: EffortsPicture {
        if let goes = read?.goes, !goes.isEmpty {
            return EffortsPicture(goes.enumerated().compactMap { index, go in ReadWords.Day(go.day).map { (id: index, day: $0, seconds: go.seconds) } })
        }
        // By the day it was here, as the list under it has it.
        return EffortsPicture(own.reversed().compactMap { effort in
            isoDate(effort.startedAt).map { (id: effort.id, day: ReadWords.day($0), seconds: effort.durationS) }
        }, cut: cut ? own.count : nil)
    }

    @ViewBuilder
    private var goes: some View {
        let picture = self.picture
        if picture.drawable, let last = picture.last {
            let on = touched.flatMap { picture.nearest($0) }
            VStack(alignment: .leading, spacing: 0) {
                ReadReading(reading: picture.reading(on ?? last))
                    .padding(.bottom, 6)
                EffortsPictureView(picture: picture, colour: hue.onPage, ramp: [hue.onPage], touched: $touched)
                    .srLampHere()
                Color.clear.frame(height: ReadDraw.sweep)
            }
            .padding(.horizontal, SRLine.trailing)
        }
    }

    // MARK: The ground

    @ViewBuilder
    private var ground: some View {
        ReadPicture(symbol: detail.segment.route.isEmpty ? row.terrainIcon : "map.fill", hue: detail.segment.route.isEmpty ? hue : .trips,
                    title: "The ground", detail: under) {
            if !detail.segment.route.isEmpty { RouteMap(route: detail.segment.route, height: 180) }
        }
    }

    /// "0.91 km of climb, 37 m up at 4.1%"
    private var under: String {
        var words = "\(TrailFormat.km(row.distanceM)) km"
        switch row.terrain {
        case "climb": words += " of climb"
        case "descent": words += " downhill"
        case "rolling": words += ", rolling"
        default: words += ", flat"
        }
        if row.elevationGainM >= 1 { words += ", \(ReadWords.figure(row.elevationGainM, .metres)) up" }
        if abs(row.gradientPct) >= 0.5 { words += " at \(String(format: "%.1f%%", row.gradientPct).replacingOccurrences(of: "-", with: "−"))" }
        return words
    }

    // MARK: The long view

    @ViewBuilder
    private var long: some View {
        if let read {
            let years = OutingLine.years(read.years)
            if years.drawable || !read.long.isEmpty { SRLineHeading(text: "The long view") }
            if years.drawable {
                let on = years.columns.first { $0.id == year }
                ReadPicture(symbol: "clock.arrow.circlepath", hue: hue, title: "Year by year",
                            detail: on.map { years.spoken($0) } ?? "The middle of each year\u{2019}s goes. Quicker is higher") {
                    ReadColumnsView(columns: years, colour: hue.onPage, touched: $year)
                        .readAloud("Year by year", years.spoken, identifier: "segment-years")
                }
            }
            ForEach(read.long) { ReadStopRow(stop: $0, hue: hue, symbol: "flag.checkered") }
        }
    }

    /// "Usually 11°, 9° when you were quickest and 18° when you were slowest."
    static func conditions(_ c: SegmentConditions) -> String? {
        func degrees(_ value: Double) -> String { ReadWords.figure(value, .degrees) }
        let ends = [c.quickestC.map { "\(degrees($0)) when you were quickest" }, c.slowestC.map { "\(degrees($0)) when you were slowest" }].compactMap { $0 }
        let words = [c.meanC.map { "usually \(degrees($0))" }, ends.isEmpty ? nil : ends.joined(separator: " and ")].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: ", ").uppercasedFirst + "."
    }

    // MARK: Ahead, and every go

    @ViewBuilder
    private var ahead: some View {
        if let next = read?.next {
            SRLineHeading(text: "What\u{2019}s ahead")
            SRStopRow(stop: SRStop(mark: .ring(SR.Hue.trips.onPage), title: "The next time", detail: next.detail, figure: ReadWords.duration(next.value),
                                   detailLines: 2, later: true, tint: SR.Hue.trips.onPage))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("segment-next")
            ReadSays(text: next.record, identifier: "read-record")
        } else if let short = read?.nextShort {
            SRLineHeading(text: "What\u{2019}s ahead")
            ReadSays(text: short, identifier: "read-ahead-short")
        }
    }

    @ViewBuilder
    private var each: some View {
        let own = self.own, best = self.best
        if !own.isEmpty {
            SRLineHeading(text: cut ? "The last \(own.count) goes, newest first" : "Every go, newest first")
            ForEach(whole ? own : Array(own.prefix(Self.few))) { effort in
                // To the tenth of a second, which is how the best comes.
                let top = best.map { effort.durationS < $0 + 0.06 } ?? false, words = effort.words(paced: paced, best: top)
                ReadTap(open: effort.activityId.isEmpty ? nil : { router.push(ActivityRef(id: effort.activityId, name: effort.activityName), on: .health) }) {
                    SRStopRow(stop: SRStop(mark: .symbol(top ? "trophy.fill" : Sport.icon(effort.activityType), top ? hue : Sport.hue(effort.activityType)),
                                           title: effort.activityName, detail: words, figure: TrailFormat.duration(effort.durationS),
                                           figureColour: top ? SR.good : SR.ink, titleLines: 2, detailLines: 2, tint: hue.onPage))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ReadWords.spoken(effort.activityName, TrailFormat.duration(effort.durationS), words))
                .accessibilityAddTraits(effort.activityId.isEmpty ? [] : .isButton)
                .accessibilityIdentifier("segment-go-\(effort.id)")
            }
            ReadMore(open: $whole, shown: Self.few, of: own.count, identifier: "segment-goes-all")
            if let other = OutingLine.otherBike(detail.efforts.count - own.count) { ReadSays(text: other, identifier: "segment-other-bike") }
        }
    }
}

private extension SegmentEffort {
    /// "Your best. 14 Aug 2026, 4:28 /km, 158 bpm"
    func words(paced: Bool, best: Bool) -> String {
        var how = [TrailFormat.day(startedAt)]
        if let pace = paceSPerKm, pace > 0 { how.append(paced ? ReadWords.figure(pace, .pace) : ReadWords.figure(3600 / pace, .speed)) }
        if let bpm = avgHeartrate, bpm > 0 { how.append(ReadWords.figure(bpm, .bpm)) }
        return (best ? "Your best. " : "") + how.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
