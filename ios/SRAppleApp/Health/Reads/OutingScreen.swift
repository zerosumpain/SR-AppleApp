import CoreLocation
import SwiftUI

// One outing. Its head is the outing itself: the shape of where it went, with
// the time it took round it by how hard the heart was going, and the page's
// line leaving from the foot. Then where it went, what stood out, how it sits
// among the outings like it, how it went a kilometre at a time, and how your
// body was either side of it.

extension ReadPath {
    /// One outing beside the outings like it.
    static func beside(_ id: String) -> String { TrailPath.activity(id) + "/beside" }
}

/// `GET api/native/health/activities/<id>`, and `…/beside` for what is known of
/// the others like it, which may fail on its own.
struct ActivityDetailScreen: View {
    let ref: ActivityRef
    @StateObject private var store = ActivityDetailStore()
    @StateObject private var beside: ReadStore<OutingRead>
    /// Long enough for the two to be drawn together, so the sentence is not
    /// changed under whoever is reading it; and no longer.
    @State private var waited = false

    init(ref: ActivityRef) {
        self.ref = ref
        _beside = StateObject(wrappedValue: ReadStore(ReadPath.beside(ref.id)))
    }

    var body: some View {
        let hue = Sport.hue(store.detail?.activity.row.activityType ?? "run")
        ReadPage(title: ref.name, ramp: [hue.onPage], identifier: "activity-detail",
                 refresh: {
                     async let own: Void = store.load(ref.id)
                     async let others: Void = beside.load(fresh: true)
                     _ = await (own, others)
                 }) {
            if let detail = store.detail, beside.settled || waited {
                ActivityDetailBody(detail: detail, read: beside.value)
            } else {
                ReadWaiting(state: store.detail == nil ? store.state : .loading, what: "This activity", retry: again)
            }
        }
        .task {
            async let own: Void = loadOwn()
            async let others: Void = beside.load()
            async let patience: Void = wait()
            _ = await (own, others, patience)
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

/// The page itself, apart from its loading so that it can be drawn from a
/// sample, which is how the unit tests photograph it.
struct ActivityDetailBody: View {
    let detail: ActivityDetailResponse
    var read: OutingRead? = nil
    @EnvironmentObject private var router: Router
    /// A long walk can have fourteen highlights and forty segments.
    @State private var allHighlights = false
    @State private var allSegments = false
    @State private var beat: Double?
    @State private var height: Double?
    @State private var kilometre: String?
    @State private var alike: String?
    @State private var lastAlike: String?

    static let highlightLimit = 4
    static let segmentLimit = 6

    private var activity: ActivityDetail { detail.activity }
    private var row: ActivityRow { detail.activity.row }
    private var hue: SR.Hue { Sport.hue(row.activityType) }
    private var paced: Bool { Sport.isPace(row.activityType) }
    private var zones: [OutingZones.Part] { OutingZones.parts((detail.physio?.zones ?? []).map { (zone: $0.zone, seconds: $0.seconds) }) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: sentence, identifier: "outing-sentence")
            OutingHead(detail: activity, zones: zones, hue: hue)
                .padding(.bottom, 34)
        }
        .srPoster(0)
        VStack(alignment: .leading, spacing: 0) {
            went
            highlights
        }
        .srPoster(1, room: 10, foot: 8)
        VStack(alignment: .leading, spacing: 0) {
            if let read { others(read) }
        }
        .srPoster(2, foot: read == nil ? 0 : 8)
        VStack(alignment: .leading, spacing: 0) {
            effort
            segments
            if let read, !read.body.isEmpty { around(read.body) }
            source
        }
        .srPoster(3, foot: 8)
    }

    /// The site's, where there are enough like it to say more than what it was.
    private var sentence: LineSentence {
        if let lead = read?.lead, !lead.isEmpty { return LineSentence(lead) }
        return OutingLine.sentence(row.outing(day: row.shortDay))
    }

    // MARK: Where it went

    @ViewBuilder
    private var went: some View {
        if let with = OutingCompany.words(activity.together) {
            SRStopRow(stop: SRStop(mark: .symbol("person.2.fill", .family), title: OutingCompany.title(row.activityType), detail: with,
                                   titleLines: 2, detailLines: 4, tint: SR.Hue.family.onPage))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("outing-together")
        }
        ReadPicture(symbol: activity.route.isEmpty ? "calendar" : "map.fill", hue: activity.route.isEmpty ? hue : .trips,
                    title: activity.route.isEmpty ? "When" : "Where it went", detail: when) {
            if !activity.route.isEmpty { RouteMap(route: activity.route, height: 200) }
        }
    }

    /// "22 Dec 2026, 07:12, at 12°"
    private var when: String {
        [row.dateLine, activity.temperatureC.map { "at \(ReadWords.figure($0, .degrees))" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    // MARK: What stood out

    @ViewBuilder
    private var highlights: some View {
        let all = detail.highlights
        if !all.isEmpty {
            SRLineHeading(text: "What stood out")
            ForEach(Array((allHighlights ? all : Array(all.prefix(Self.highlightLimit))).enumerated()), id: \.offset) { index, highlight in
                SRStopRow(stop: SRStop(mark: .symbol("star.fill", hue), title: highlight.label, detail: highlight.detail,
                                       titleLines: 2, detailLines: 4, tint: hue.onPage))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("outing-highlight-\(index)")
            }
            ReadMore(open: $allHighlights, shown: Self.highlightLimit, of: all.count, identifier: "outing-highlights-all")
        }
    }

    // MARK: Beside the others like it

    @ViewBuilder
    private func others(_ read: OutingRead) -> some View {
        SRLineHeading(text: "Beside the others like it")
        if !read.places.isEmpty {
            ForEach(read.places) { OutingPlaceStop(place: $0) }
            if let against = read.against {
                ReadSays(text: OutingLine.against(against, load: placedLoad), identifier: "outing-against")
            }
        } else if let against = read.against {
            ReadSays(text: against, identifier: "outing-against")
        }
        if let like = read.like, like.outings.count > 1 { likeIt(like) }
        if let worth = OutingLine.worth(read.worth) { ReadSays(text: worth, identifier: "outing-worth") }
    }

    /// The last few of them side by side, and a way in to whichever is touched.
    private func likeIt(_ like: OutingRead.Like) -> some View {
        let columns = OutingLike.columns(like), picked = like.outings.first { $0.id == alike }
        // The finger is off the picture by the time it is on the button, so the
        // button keeps the last it was on.
        let opens = like.outings.first { $0.id == (alike ?? lastAlike) && !$0.me } ?? like.outings.last { !$0.me }
        return ReadPicture(symbol: "repeat", hue: hue, title: like.title, detail: picked.map(OutingLike.words) ?? OutingLike.range(like)) {
            ReadColumnsView(columns: columns, colour: hue.onPage, touched: $alike)
                .readAloud(like.title, columns.spoken, identifier: "outing-like")
            if let opens {
                Button {
                    SRHaptic.tap()
                    router.push(ActivityRef(id: opens.id, name: opens.name), on: .health)
                } label: {
                    SRAnswer(title: "Open \(OutingLike.day(opens))", icon: "arrow.right")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("outing-like-open")
            }
        }
        .onChange(of: alike) { _, now in if let now { lastAlike = now } }
    }

    // MARK: How it went

    @ViewBuilder
    private var effort: some View {
        let beats = ReadTrace(activity.heartRate.map { (x: $0.t, y: $0.v) }, along: .duration, up: .bpm, level: row.avgHeartrate)
        let ground = ReadTrace(activity.elevation.map { (x: $0.d / 1000, y: $0.e) }, along: .km, up: .metres, least: 40)
        let splits = OutingSplits.columns(activity.splits.map { .init(metres: $0.distanceM, pace: $0.paceSPerKm, climb: $0.elevationGainM) }, paced: paced)
        if beats.drawable || ground.drawable || splits.drawable || !zones.isEmpty || !loads.isEmpty { SRLineHeading(text: "How it went") }
        if beats.drawable {
            ReadPicture(symbol: "heart.fill", hue: .health, title: "Heart rate",
                        detail: beat.flatMap { beats.nearest($0) }.map { beats.spoken($0) } ?? heartRange, figure: row.avgHeartrate.map { ReadWords.figure($0, .bpm) }) {
                ReadTraceView(chart: beats, name: "Heart rate", colour: SR.Hue.health.onPage, level: row.avgHeartrate.map { ($0, "Average") },
                              identifier: "outing-heart", touched: $beat)
            }
        }
        if !zones.isEmpty {
            ReadPicture(symbol: "flame.fill", hue: .rings, title: "How hard", detail: OutingZones.words(zones)) { OutingZoneBars(parts: zones) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("outing-zones")
        }
        if splits.drawable {
            ReadPicture(symbol: "ruler.fill", hue: hue, title: "A kilometre at a time",
                        detail: splits.columns.first { $0.id == kilometre }.map { splits.spoken($0) + (climbed($0.id) ?? "") } ?? OutingSplits.words(splits)) {
                ReadColumnsView(columns: splits, colour: hue.onPage, touched: $kilometre)
                    .readAloud("Pace by the kilometre", splits.spoken, identifier: "outing-splits")
            }
        }
        if ground.drawable {
            ReadPicture(symbol: "mountain.2.fill", hue: .wildmind, title: "The ground", detail: height.flatMap { ground.nearest($0) }.map { ground.spoken($0) } ?? upAndDown) {
                ReadTraceView(chart: ground, name: "Height", colour: SR.Hue.wildmind.onPage, filled: true, identifier: "outing-ground", touched: $height)
            }
        }
        ForEach(loads, id: \.title) { load in
            SRStopRow(stop: SRStop(mark: .symbol(load.symbol, .rings), title: load.title, detail: load.detail, figure: load.figure,
                                   titleLines: 2, detailLines: 4, tint: SR.Hue.rings.onPage))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ReadWords.spoken(load.title, load.figure, load.detail))
        }
    }

    /// "Up to 172"
    private var heartRange: String? {
        let peak = activity.maxHeartrate ?? activity.heartRate.map(\.v).max()
        return peak.map { "Up to \(ReadWords.figure($0, .bpm)) at the most" }
    }

    /// "58 m up and 55 m down"
    private var upAndDown: String? {
        guard let up = row.elevationGainM else { return nil }
        return "\(ReadWords.figure(up, .metres)) up" + (activity.elevationLossM.map { " and \(ReadWords.figure($0, .metres)) down" } ?? "")
    }

    private func climbed(_ id: String) -> String? {
        guard let index = Int(id), activity.splits.indices.contains(index - 1), let up = activity.splits[index - 1].elevationGainM, up >= 1 else { return nil }
        return ", with \(ReadWords.figure(up, .metres)) of climb"
    }

    private struct Load {
        let title: String
        let figure: String
        let detail: String
        let symbol: String
    }

    /// Its load is one of the places among the others already.
    private var placedLoad: Bool { read?.places.contains { $0.key == "load" } == true }

    private var loads: [Load] {
        guard let physio = detail.physio else { return [] }
        var loads: [Load] = []
        if let trimp = physio.trimp, !placedLoad {
            loads.append(.init(title: "Training load", figure: ReadWords.figure(trimp, .count), detail: "Its minutes, counting for more the harder your heart was working", symbol: "bolt.fill"))
        }
        if let ground = physio.efficiencyFactor {
            loads.append(.init(title: "Ground for each heartbeat", figure: String(format: "%.2f m", ground), detail: "Further is easier going, on ground like this", symbol: "heart.circle.fill"))
        }
        if let drift = physio.decouplingPct {
            loads.append(.init(title: "Drift", figure: String(format: "%.1f%%", drift).replacingOccurrences(of: "-", with: "−"),
                               detail: drift <= 5 ? "The second half cost no more heartbeats than it should. Over 5% is a lot"
                                   : "The second half cost more heartbeats for the same ground. Over 5% is a lot", symbol: "arrow.up.forward"))
        }
        if let drop = physio.hrr60 {
            loads.append(.init(title: "A minute after", figure: ReadWords.figure(drop, .bpm), detail: "How far your heart rate had fallen by then", symbol: "arrow.down.heart.fill"))
        }
        return loads
    }

    // MARK: Segments

    @ViewBuilder
    private var segments: some View {
        // The best of them first: a best is what anybody opens an outing to see.
        let all = detail.segments.enumerated().sorted { a, b in
            let (one, two) = (a.element.best, b.element.best)
            return one == two ? a.offset < b.offset : one
        }.map(\.element)
        if !all.isEmpty {
            let bests = all.filter(\.best).count
            SRLineHeading(text: "\(OutingLine.count(all.count, "segment"))\(bests == 0 ? "" : ", \(OutingLine.count(bests, "best").lowercasedFirst)")")
            ForEach(allSegments ? all : Array(all.prefix(Self.segmentLimit))) { effort in
                Button {
                    SRHaptic.tap()
                    router.push(SegmentRef(id: effort.segmentId, name: effort.name), on: .health)
                } label: {
                    SRStopRow(stop: SRStop(mark: .symbol(effort.best ? "trophy.fill" : "flag.checkered", .steps), title: effort.name, detail: effort.words(paced: paced),
                                           figure: TrailFormat.duration(effort.durationS), figureColour: effort.best ? SR.good : SR.ink,
                                           titleLines: 2, detailLines: 3, tint: SR.Hue.steps.onPage))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ReadWords.spoken(effort.name, TrailFormat.duration(effort.durationS), effort.words(paced: paced)))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("outing-segment-\(effort.segmentId)")
            }
            ReadMore(open: $allSegments, shown: Self.segmentLimit, of: all.count, identifier: "outing-segments-all")
        }
    }

    // MARK: Either side of it

    @ViewBuilder
    private func around(_ stops: [ReadStop]) -> some View {
        SRLineHeading(text: "Your body either side of it")
        ForEach(stops) { stop in
            let key = stop.key == "night" ? "sleep" : stop.key == "next" ? "recovery" : stop.key
            Button {
                SRHaptic.tap()
                router.push(key == "sleep" ? HealthRoute.sleep : .measure(key), on: .health)
            } label: {
                SRStopRow(stop: stop.drawn(ReadMark.hue(key), symbol: ReadMark.symbol(key)))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stop.spoken)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("outing-body-\(stop.key)")
        }
    }

    // MARK: Where it came from

    @ViewBuilder
    private var source: some View {
        let sentences = Self.origin(row)
        if !row.origin.isEmpty {
            SRLineHeading(text: "Where it came from")
            SRStopRow(stop: SRStop(mark: .symbol(ActivityOrigin.icon(row.origin), .settings), title: ActivityOrigin.label(row.origin),
                                   detail: sentences.isEmpty ? nil : sentences.joined(separator: " "), detailLines: 12, long: true, tint: SR.Hue.settings.onPage))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("outing-source")
        }
        if AccessStore.shared.allows(.chat), let day = ActivityDay.key(row) {
            ReadAsk(title: "Ask jkai about it", prompt: "About \(row.name) on \(OutingLine.day(day) ?? row.dateLine): ", refs: [.healthDay(day)])
        }
    }

    /// What the origin means for the figures, then why a copy of it is not in
    /// the log, if there was one.
    static func origin(_ row: ActivityRow) -> [String] {
        [ActivityOrigin.explanation(row.origin), ActivityOrigin.foldedNote(row.origin, alsoFrom: row.alsoFrom)].compactMap { $0 }
    }
}

private extension ActivitySegmentEffort {
    var best: Bool { rankByTime == 1 && rankedByTimeOf > 1 }

    /// "Your best of 12. 0.84 km at 5:02 /km, 156 bpm"
    func words(paced: Bool) -> String {
        let rank = best ? "Your best of \(rankedByTimeOf)" : rankLine.map { $0 + " goes" }
        var how = "\(TrailFormat.km(distanceM)) km"
        if let pace = paceSPerKm, pace > 0 { how += " at " + (paced ? ReadWords.figure(pace, .pace) : ReadWords.figure(3600 / pace, .speed)) }
        if let bpm = avgHeartrate, bpm > 0 { how += ", \(ReadWords.figure(bpm, .bpm))" }
        return [rank, how].compactMap { $0 }.joined(separator: ". ")
    }
}

// MARK: - The head

/// The outing as one picture: the shape of where it went, the time it took
/// round it by how hard the heart was going, and what it came to beside.
struct OutingHead: View {
    let detail: ActivityDetail
    let zones: [OutingZones.Part]
    let hue: SR.Hue
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // See `HealthRingsHead`: too large to go beside, the figures go above,
        // so nothing is between the ring and the line leaving it.
        let large = typeSize.isAccessibilitySize, figures = Self.figures(detail.row)
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 22))
        layout {
            if large { beside(figures) }
            OutingRing(shape: RouteShape.points(detail.route.map { (lat: $0.latitude, lon: $0.longitude) }), symbol: Sport.icon(detail.row.activityType),
                       zones: zones, hue: hue)
                .frame(width: 176, height: 176)
                .srLineStart(.bottom)
                .srLampHere()
            if !large { beside(figures) }
        }
        .padding(.horizontal, SRLine.trailing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figures.map { "\($0.value) \($0.label)" }.joined(separator: ", ") + (OutingZones.words(zones).map { ". \($0)" } ?? "")
            + zones.map { ". \($0.name), \(ReadWords.duration($0.seconds))" }.joined())
        .accessibilityIdentifier("outing-head")
    }

    private func beside(_ figures: [Figure]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(figures.enumerated()), id: \.offset) { index, figure in
                if index == 0 {
                    VStack(alignment: .leading, spacing: -2) {
                        Text(figure.value).font(SR.Text.figure(32)).foregroundStyle(SR.ink)
                        Text(figure.label).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
                    }
                    .padding(.bottom, 3)
                } else {
                    (Text(verbatim: figure.value).font(SRType.rounded(16, .heavy, .subheadline).monospacedDigit()).foregroundColor(SR.ink)
                        + Text(verbatim: " \(figure.label)").font(SR.Text.secondary(13)).foregroundColor(SR.inkMuted))
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    struct Figure: Equatable {
        let value: String
        let label: String
    }

    /// How far first, which is what an outing is remembered by; or how long,
    /// for one that went nowhere.
    static func figures(_ row: ActivityRow) -> [Figure] {
        let time = Figure(value: TrailFormat.duration(row.timeS), label: row.movingS == nil ? "in all" : "moving")
        var figures: [Figure] = []
        if let metres = row.distanceM, metres > 0 { figures.append(.init(value: TrailFormat.km(metres), label: "kilometres")) }
        figures.append(time)
        if let pace = row.paceSPerKm, pace > 0 {
            figures.append(Sport.isPace(row.activityType) ? .init(value: TrailFormat.pace(pace), label: "/km") : .init(value: TrailFormat.speed(paceSPerKm: pace), label: "km/h"))
        }
        if let up = row.elevationGainM { figures.append(.init(value: TrailFormat.metres(up), label: "m up")) }
        if let bpm = row.avgHeartrate, bpm > 0 { figures.append(.init(value: "\(Int(bpm.rounded()))", label: "bpm")) }
        if let kcal = row.energyKcal, kcal > 0 { figures.append(.init(value: "\(Int(kcal.rounded()))", label: "kcal")) }
        return figures
    }
}

/// Where it went, north up, in a ring of the time it took: pale for the easy
/// part and solid for the hardest. With no track, what it was.
struct OutingRing: View {
    let shape: [CGPoint]
    let symbol: String
    let zones: [OutingZones.Part]
    let hue: SR.Hue
    /// Pressed, a stretch of the ring says what it is, where the route was.
    @State private var pressed: Int?
    @Environment(\.srPoster) private var poster

    var body: some View {
        let ink = poster?.mark ?? hue.onPage, behind = poster?.ground ?? SR.paper
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), line = side * 0.085
            let picked = zones.first { $0.zone == pressed }
            ZStack {
                Circle().stroke(ink.opacity(0.14), lineWidth: line).padding(line / 2)
                ForEach(zones) { part in
                    Circle()
                        .trim(from: part.from, to: part.to)
                        .stroke(ink.opacity(picked == nil ? part.strength : part == picked ? 1 : 0.16), style: StrokeStyle(lineWidth: part == picked ? line * 1.45 : line, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                        .padding(line / 2)
                }
                if let picked {
                    says(picked, side: side)
                } else if shape.count > 1 {
                    route(side: side, ink: ink, behind: behind)
                } else {
                    Image(systemName: symbol).font(.system(size: side * 0.3, weight: .semibold)).foregroundStyle(ink)
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { at in
                let part = OutingZones.part(atX: at.x / side - 0.5, y: at.y / side - 0.5, of: zones)
                guard part != nil || pressed != nil else { return }
                SRHaptic.tap()
                // The same one again, or anywhere off the ring, puts the route back.
                withAnimation(.snappy(duration: 0.25)) { pressed = part?.zone == pressed ? nil : part?.zone }
            }
        }
        .accessibilityHidden(true)
    }

    private func says(_ part: OutingZones.Part, side: CGFloat) -> some View {
        VStack(spacing: 1) {
            Text(part.name).font(SRType.rounded(side * 0.12, .heavy, .title3)).foregroundStyle(SR.ink)
            Text(ReadWords.duration(part.seconds)).font(SRType.rounded(side * 0.105, .heavy, .headline).monospacedDigit()).foregroundStyle(SR.ink)
            Text(OutingZones.share(part, of: zones)).font(SR.Text.secondary(12)).foregroundStyle(SR.inkSecondary)
            Text(OutingZones.band(part.zone)).font(SR.Text.secondary(11)).foregroundStyle(SR.inkSecondary).lineLimit(2).padding(.top, 2)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .multilineTextAlignment(.center)
        .frame(width: side * 0.64, height: side * 0.64)
        .transition(.opacity)
    }

    private func route(side: CGFloat, ink: Color, behind: Color) -> some View {
        Canvas { context, size in
            // The square that goes inside the ring, corners and all.
            let room = size.width * 0.54, off = (size.width - room) / 2
            let points = shape.map { CGPoint(x: off + $0.x * room, y: off + $0.y * room) }
            var path = Path()
            path.addLines(points)
            context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: SRThread.width, lineCap: .round, lineJoin: .round))
            // Where it set off from, and where it finished, open.
            for (at, open) in [(points.last, true), (points.first, false)] {
                guard let at else { continue }
                let spot = Path(ellipseIn: CGRect(x: at.x - 5, y: at.y - 5, width: 10, height: 10))
                context.stroke(spot, with: .color(behind), lineWidth: 5)
                context.fill(spot, with: .color(open ? behind : ink))
                if open { context.stroke(spot, with: .color(ink), lineWidth: 2.5) }
            }
        }
        .frame(width: side, height: side)
    }
}

// MARK: - Beside the others

/// Where one figure sits among the outings like it: from the least of them to
/// the most, with the middle marked.
struct OutingPlaceStop: View {
    let place: OutingRead.Place
    /// In place of what its key is drawn as.
    var symbol: String? = nil
    var hue: SR.Hue? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let hue = self.hue ?? ReadMark.hue(place.key)
        ReadPicture(symbol: symbol ?? ReadMark.symbol(place.key), hue: hue, title: place.title, detail: place.detail, figure: place.figure) {
            VStack(spacing: 3) {
                OutingTrack(at: place.place, colour: hue.onPage)
                Group {
                    if typeSize.isAccessibilitySize {
                        // No room for the three of them side by side.
                        VStack(alignment: .leading, spacing: 1) {
                            Text("From \(place.low) to \(place.high)".heldTogether)
                            Text("\(place.middle) in the middle".heldTogether)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ZStack {
                            Text(place.low).frame(maxWidth: .infinity, alignment: .leading)
                            Text(place.middle)
                            Text(place.high).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .lineLimit(1)
                    }
                }
                .font(SR.mono(11))
                .foregroundStyle(SR.inkMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(place.spoken)
        .accessibilityValue("From \(place.low) to \(place.high), with \(place.middle) in the middle")
        .accessibilityIdentifier("outing-place-\(place.key)")
    }
}

/// Every one of them along a track, the middle half of them darker, and this
/// one's place on it.
struct OutingTrack: View {
    /// 0 to 1, by how many of them it comes after.
    let at: Double
    let colour: Color
    @Environment(\.srPoster) private var poster

    var body: some View {
        let ink = poster?.mark ?? colour
        GeometryReader { geo in
            let wide = geo.size.width, y = geo.size.height / 2
            ZStack {
                Capsule().fill(ink.opacity(0.18)).frame(width: wide, height: 6).position(x: wide / 2, y: y)
                Rectangle().fill(ink.opacity(0.3)).frame(width: wide / 2, height: 6).position(x: wide / 2, y: y)
                Rectangle().fill(SR.inkSecondary).frame(width: 1.5, height: 14).position(x: wide / 2, y: y)
                ReadEnd(colour: ink, behind: poster?.ground ?? SR.paper, size: 13)
                    .position(x: 6.5 + (wide - 13) * min(1, max(0, at)), y: y)
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

/// The last few like it, as columns.
enum OutingLike {
    /// Quicker is higher, whichever way the number goes.
    static func columns(_ like: OutingRead.Like) -> ReadColumns {
        ReadColumns(like.outings.enumerated().map { index, one in
            // The ends say how far back they go.
            .init(id: one.id, label: index == 0 || index == like.outings.count - 1 ? day(one) : "", name: name(one),
                  value: like.lowerIsBetter ? -one.value : one.value, lit: one.me, said: one.figure)
        }, format: like.format, fromZero: false)
    }

    /// "12 Dec"
    static func day(_ one: OutingRead.Other) -> String { ReadWords.Day(one.day).map { ReadWords.dayMonth($0) } ?? one.day }

    static func name(_ one: OutingRead.Other) -> String { one.me ? "This one" : "\(one.name), \(day(one))" }

    /// "Evening walk, 12 Dec, 10:41 /km"
    static func words(_ one: OutingRead.Other) -> String { "\(name(one)), \(one.figure)" }

    /// "Between 5:19 /km and 6:02 /km"
    static func range(_ like: OutingRead.Like) -> String? {
        guard let low = like.outings.min(by: { $0.value < $1.value }), let high = like.outings.max(by: { $0.value < $1.value }), low.figure != high.figure else { return nil }
        return "Between \(low.figure) and \(high.figure)"
    }
}

// MARK: - How hard

/// Minutes at each strength of effort: the ring's key, and its numbers.
struct OutingZoneBars: View {
    let parts: [OutingZones.Part]
    @Environment(\.srPoster) private var poster

    var body: some View {
        let ink = poster?.mark ?? SR.Hue.health.onPage, most = parts.map(\.seconds).max() ?? 1
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
            ForEach(parts) { part in
                GridRow {
                    Text(part.name)
                        .font(SR.Text.secondary(13))
                        .foregroundStyle(SR.inkSecondary)
                        .fixedSize()
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(ink.opacity(part.strength))
                            .frame(width: max(4, geo.size.width * part.seconds / most))
                    }
                    .frame(height: 12)
                    Text(ReadWords.duration(part.seconds))
                        .font(SR.mono(12))
                        .foregroundStyle(SR.inkMuted)
                        .gridColumnAlignment(.trailing)
                        .fixedSize()
                }
            }
        }
    }
}

// MARK: - Small things

/// "All 14", under the first few of something.
struct ReadMore: View {
    @Binding var open: Bool
    let shown: Int
    let of: Int
    let identifier: String

    var body: some View {
        if of > shown {
            SRLineRow(mark: nil) {
                Button {
                    SRHaptic.tap()
                    open.toggle()
                } label: {
                    SRAnswer(title: open ? "Just the first \(shown)" : "All \(of)", icon: open ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(identifier)
                Spacer(minLength: 0)
            }
        }
    }
}

/// A question handed to jkai with the day it is about.
struct ReadAsk: View {
    let title: String
    let prompt: String
    let refs: [TurnRef]
    @EnvironmentObject private var router: Router

    var body: some View {
        SRLineRow(mark: nil) {
            Button {
                router.ask(prompt, refs: refs)
            } label: {
                SRAnswer(title: title, icon: "sparkle")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("read-ask")
            Spacer(minLength: 0)
        }
    }
}
