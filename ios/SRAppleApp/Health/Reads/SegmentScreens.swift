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
/// them say, which may fail on its own.
struct SegmentsScreen: View {
    /// The bests that could go next, as the site judged them. Told apart by
    /// name, so one the list does not hold still shows, and opens nothing.
    var gettable: [HubDigest.Segments.Gettable] = []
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
        ReadPage(title: "Segments", ramp: [hue.onPage], identifier: "segments",
                 refresh: {
                     async let rows: Void = store.load()
                     async let all: Void = overview.load(fresh: true)
                     _ = await (rows, all)
                 }) {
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
            _ = await (rows, all)
        }
    }

    private func loadRows() async {
        if store.rows.isEmpty { await store.load() }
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
                SegmentFormsHead(forms: forms, hue: hue).padding(.bottom, 34)
            }
        }
    }

    // MARK: Within reach

    @ViewBuilder
    private var reach: some View {
        if !gettable.isEmpty {
            SRLineHeading(text: "Bests within reach")
            ForEach(gettable) { near in
                let row = store.rows.first { $0.name == near.name }
                Button {
                    guard let row else { return }
                    SRHaptic.tap()
                    router.push(SegmentRef(id: row.id, name: row.name), on: .health)
                } label: {
                    SRStopRow(stop: SRStop(mark: .symbol("scope", hue), title: near.name, detail: OutingLine.reach(near.detail, best: row?.bestDurationS),
                                           figure: String(format: "%.1f%% off", near.gapPct), titleLines: 2, detailLines: 2, tint: hue.onPage))
                }
                .buttonStyle(.plain)
                .disabled(row == nil)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("segment-reach-\(row.map { String($0.id) } ?? near.name)")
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

/// Every segment there is enough of to say which way it is going, as one ring.
struct SegmentFormsHead: View {
    let forms: SegmentsRead.Forms
    let hue: SR.Hue
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.srPoster) private var poster

    private struct Part: Identifiable {
        let id: Int
        let name: String
        let count: Int
        let colour: Color
    }

    private var parts: [Part] {
        let level = (poster?.mark ?? hue.onPage).opacity(0.42)
        return [Part(id: 0, name: "getting quicker", count: forms.improving, colour: poster?.mark ?? SR.good),
                Part(id: 1, name: "holding", count: forms.holding, colour: level),
                Part(id: 2, name: "getting slower", count: forms.slipping, colour: poster?.two ?? SR.warn)]
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize, all = forms.improving + forms.holding + forms.slipping
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 22))
        layout {
            if large { key }
            ring(all)
                .frame(width: 176, height: 176)
                .srLineStart(.bottom)
                .srLampHere()
            if !large { key }
        }
        .padding(.horizontal, SRLine.trailing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Of \(HomeBriefing.grouped(all)) with enough goes to compare, " + parts.map { "\($0.count) \($0.name)" }.joined(separator: ", "))
        .accessibilityIdentifier("segments-forms")
    }

    private func ring(_ all: Int) -> some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), line = side * 0.1
            ZStack {
                Circle().stroke(SR.line, lineWidth: line).padding(line / 2)
                ForEach(arcs(all)) { arc in
                    Circle()
                        .trim(from: arc.from, to: arc.to)
                        .stroke(parts[arc.id].colour, style: StrokeStyle(lineWidth: line, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                        .padding(line / 2)
                }
                VStack(spacing: -2) {
                    Text(HomeBriefing.grouped(all))
                        .font(SRType.rounded(side * 0.2, .heavy, .largeTitle).monospacedDigit())
                        .foregroundStyle(SR.ink)
                    Text("compared")
                        .font(SR.Text.label(12))
                        .foregroundStyle(SR.inkSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: side * 0.62)
            }
            .frame(width: side, height: side)
        }
    }

    private struct Arc: Identifiable {
        let id: Int
        let from: Double
        let to: Double
    }

    private func arcs(_ all: Int) -> [Arc] {
        guard all > 0 else { return [] }
        let there = parts.filter { $0.count > 0 }, gap = there.count > 1 ? 0.008 : 0
        var at = 0.0
        return there.map { part in
            let wide = Double(part.count) / Double(all), from = at
            at += wide
            return Arc(id: part.id, from: from, to: max(from + 0.004, at - gap))
        }
    }

    private var key: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(parts) { part in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Circle().fill(part.colour).frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(HomeBriefing.grouped(part.count))
                            .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                            .foregroundStyle(SR.ink)
                        Text(part.name)
                            .font(SR.Text.secondary(14))
                            .foregroundStyle(SR.inkSecondary)
                    }
                }
            }
            if forms.noRead > 0 {
                Text("\(HomeBriefing.grouped(forms.noRead)) more with too few goes to say")
                    .font(SR.Text.mono(12))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
        ReadPage(title: store.detail?.segment.row.name ?? ref.name, ramp: [SR.Hue.steps.onPage], identifier: "segment-detail",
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
        return OutingLine.segment(goes: max(detail.efforts.count, row.effortCount), best: row.bestDurationS)
    }

    // MARK: Every go

    @ViewBuilder
    private var goes: some View {
        let picture = EffortsPicture(detail.efforts.compactMap { effort in ReadWords.Day(effort.startedAt).map { (id: effort.id, day: $0, seconds: effort.durationS) } })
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
        if !detail.efforts.isEmpty {
            SRLineHeading(text: "Every go, newest first")
            ForEach(whole ? detail.efforts : Array(detail.efforts.prefix(Self.few))) { effort in
                Button {
                    SRHaptic.tap()
                    router.push(ActivityRef(id: effort.activityId, name: effort.activityName), on: .health)
                } label: {
                    SRStopRow(stop: SRStop(mark: .symbol(effort.isBest ? "trophy.fill" : Sport.icon(effort.activityType), effort.isBest ? hue : Sport.hue(effort.activityType)),
                                           title: effort.activityName, detail: effort.words(paced: paced), figure: TrailFormat.duration(effort.durationS),
                                           figureColour: effort.isBest ? SR.good : SR.ink, titleLines: 2, detailLines: 2, tint: hue.onPage))
                }
                .buttonStyle(.plain)
                .disabled(effort.activityId.isEmpty)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ReadWords.spoken(effort.activityName, TrailFormat.duration(effort.durationS), effort.words(paced: paced)))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("segment-go-\(effort.id)")
            }
            ReadMore(open: $whole, shown: Self.few, of: detail.efforts.count, identifier: "segment-goes-all")
        }
    }
}

private extension SegmentEffort {
    /// "Your best. 14 Aug 2026, 4:28 /km, 158 bpm"
    func words(paced: Bool) -> String {
        var how = [TrailFormat.day(startedAt)]
        if let pace = paceSPerKm, pace > 0 { how.append(paced ? ReadWords.figure(pace, .pace) : ReadWords.figure(3600 / pace, .speed)) }
        if let bpm = avgHeartrate, bpm > 0 { how.append(ReadWords.figure(bpm, .bpm)) }
        return (isBest ? "Your best. " : "") + how.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
