import SwiftUI

/// Everything Health has worked out, on one line.
///
/// It opens on what goes with what: every measure with a link, round a circle,
/// and a line for each link. That is the page's picture, and the line leaves
/// from its foot, down through those links in words, what needs attention, how
/// every measure is going and where it is heading, and the moves the site would
/// make. Behind it are the parts it is made from: each measure's own page, each
/// link's, the instruments, the tripwires, the moves, the experiments and the
/// verdict.
///
/// `GET api/native/health/measures`, over the hub the Health page already
/// holds. Either can fail and leave the other's half standing.
struct HealthInsightsScreen: View {
    @ObservedObject var hub: HealthHubStore
    @ObservedObject var noticed: HealthNoticedStore
    /// So a note rated here, or on Home, leaves this list too.
    @ObservedObject private var feedback = NoticedFeedback.shared
    @StateObject private var store = ReadStore<MeasuresRead>(ReadPath.measures)
    @EnvironmentObject private var router: Router
    /// The one on the web whose links are being read; nil for them all.
    @State private var picked: String?

    private let hue = SR.Hue.health

    var body: some View {
        ReadPage(title: "Insights", ramp: [hue.onPage], identifier: "insights", asOf: store.asOf ?? (hub.current == nil ? nil : hub.asOf), refresh: refresh) {
            if !store.settled || (store.value == nil && hub.current == nil) {
                ReadWaiting(state: waiting, what: "The deeper read", retry: again)
            } else {
                head.srPoster(0)
                VStack(alignment: .leading, spacing: 0) {
                    links
                    if let digest = hub.current { InsightsAttention(hub: digest) }
                }
                .srPoster(1, room: 10, foot: 8)
                VStack(alignment: .leading, spacing: 0) {
                    if let digest = hub.current { InsightsReadiness(hub: digest) }
                    going
                }
                .srPoster(2, foot: 8)
                VStack(alignment: .leading, spacing: 0) {
                    ahead
                    if let digest = hub.current { InsightsMoves(hub: digest) }
                    notes
                    if let digest = hub.current { InsightsDoors(hub: digest) }
                }
                .srPoster(3, foot: 8)
            }
        }
        .task {
            // Both, always: the front page's hub may be last evening's.
            async let web: Void = store.load()
            async let deep: Void = hub.load()
            _ = await (web, deep)
        }
    }

    // MARK: Loading

    private func refresh() async {
        async let web: Void = store.load(fresh: true)
        async let deep: Void = hub.load(fresh: true)
        async let notes: Void = noticed.load()
        _ = await (web, deep, notes)
    }

    /// See `HealthScreen.reload`: an action that is only a `Task` is named.
    private func again() {
        Task { await refresh() }
    }

    private var waiting: TrailLoad { store.settled && hub.failed && !hub.loading ? store.state : .loading }

    // MARK: What goes with what

    private var head: some View {
        let tripped = hub.current?.tripwires.filter { $0.tripped && !InsightsWords.welcome($0.key) }.count ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: InsightsWords.lead(store.value?.lead ?? [], lede: hub.current?.lede, tripped: tripped), identifier: "insights-sentence")
            if let read = store.value, !read.links.isEmpty {
                InsightsWeb(read: read, picked: $picked)
                Color.clear.frame(height: 18)
            }
        }
    }

    @ViewBuilder
    private var links: some View {
        if let read = store.value, !read.links.isEmpty {
            let node = read.nodes.first { $0.key == picked }
            SRLineHeading(text: InsightsWords.heading(node, of: read.links.count))
            ForEach(InsightsWords.shown(read.links, picked: picked)) { edge in
                InsightsLinkStop(edge: edge, title: InsightsWords.title(edge, read.nodes)) {
                    router.push(edge.link.map { HealthRoute.link(measure: edge.to, link: $0) } ?? .measure(edge.to), on: .health)
                }
            }
            ReadSays(text: "\(read.links.count) of the \(read.tried) pairs tried on your own days hold up. They go together. That is not one causing the other.",
                     identifier: "insights-tried")
        }
    }

    // MARK: How everything is going

    @ViewBuilder
    private var going: some View {
        if let measures = store.value?.measures, !measures.isEmpty {
            SRLineHeading(text: "How each has been going")
            ForEach(measures) { measure in
                let hue = ReadMark.hue(measure.key), colour = measure.tone == .plain ? hue.onPage : measure.tone.tone.colour
                Button {
                    open(measure.key)
                } label: {
                    SRStopRow(stop: SRStop(mark: .symbol(ReadMark.symbol(measure.key), hue), title: measure.label, detail: measure.detail, figure: measure.figure,
                                           figureColour: measure.tone == .plain ? SR.ink : colour, trend: measure.trend.count > 1 ? .days(measure.trend) : nil,
                                           trendColour: colour, detailLines: 2, tint: hue.onPage))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ReadWords.spoken(measure.label, measure.figure, measure.detail))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("insights-measure-\(measure.key)")
            }
        }
    }

    @ViewBuilder
    private var ahead: some View {
        let measures = (store.value?.measures ?? []).filter { $0.ahead != nil }
        if !measures.isEmpty {
            SRLineHeading(text: "Four weeks from now")
            ForEach(measures) { measure in
                if let next = measure.ahead {
                    let trips = SR.Hue.trips.onPage
                    Button {
                        open(measure.key)
                    } label: {
                        SRStopRow(stop: SRStop(mark: .ring(trips), title: measure.label, detail: next.detail, figure: next.figure,
                                               trend: next.values.count > 1 ? .days(next.values) : nil, trendColour: trips, detailLines: 2, later: true, tint: trips))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(ReadWords.spoken("\(measure.label) in four weeks", next.figure, next.detail))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("insights-ahead-\(measure.key)")
                }
            }
        }
    }

    private func open(_ key: String) {
        SRHaptic.tap()
        router.push(key == "sleep" ? HealthRoute.sleep : .measure(key), on: .health)
    }

    // MARK: Noticed

    @ViewBuilder
    private var notes: some View {
        let notes = noticed.notes.filter(feedback.isShowing)
        if !notes.isEmpty {
            SRLineHeading(text: "Noticed")
            ForEach(notes) { NoticedNoteRow(note: $0) }
        }
    }
}

// MARK: - The web

/// Everything that goes with something, round a circle, and a line for each two
/// that do: thicker the surer it is, whole when they rise together and broken
/// when one rises as the other falls. Each way has its colour as well, but a
/// look may have only the one ink (Signal). Touch one for its own.
struct InsightsWeb: View {
    let read: MeasuresRead
    @Binding var picked: String?
    @Environment(\.srPoster) private var poster

    private var together: Color { poster?.mark ?? SR.Hue.health.onPage }
    private var apart: Color { poster?.two ?? SR.Hue.trips.onPage }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 18) {
                if read.links.contains(where: \.rises) { sample(together, "Rise together", rises: true) }
                if read.links.contains(where: { !$0.rises }) { sample(apart, "One up, one down", rises: false) }
            }
            .padding(.horizontal, SRLine.trailing)
            .accessibilityHidden(true)
            WebFrame(count: read.nodes.count) {
                GeometryReader { proxy in drawn(in: proxy.size) }
            }
            .srLampHere()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights-web")
    }

    private func sample(_ colour: Color, _ words: String, rises: Bool) -> some View {
        HStack(spacing: 7) {
            Canvas { context, size in
                var path = Path()
                path.move(to: CGPoint(x: 1.5, y: size.height / 2))
                path.addLine(to: CGPoint(x: size.width - 1.5, y: size.height / 2))
                context.stroke(path, with: .color(colour), style: Self.stroke(3, rises: rises))
            }
            .frame(width: 26, height: 6)
            Text(words).font(SR.Text.secondary(13)).foregroundStyle(SR.inkSecondary)
        }
    }

    /// Dashes, and long ones: the line is dotted to what has not happened yet.
    private static func stroke(_ width: CGFloat, rises: Bool) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, dash: rises ? [] : [6 + width, 4 + width])
    }

    private func drawn(in size: CGSize) -> some View {
        let fit = WebLayout.fit(read.nodes.count, in: size.width)
        let radius = WebLayout.radius(in: size.width, mark: fit.mark, name: fit.name)
        let spots = WebLayout.spots(read.nodes.count, in: size, radius: radius, mark: fit.mark, name: fit.name)
        let places = Dictionary(zip(read.nodes.map(\.key), spots.map(\.at)), uniquingKeysWith: { a, _ in a })
        let near = Set(InsightsWords.shown(read.links, picked: picked, few: .max).flatMap { [$0.from, $0.to] })
        return ZStack(alignment: .topLeading) {
            Canvas { context, _ in lines(places, CGPoint(x: size.width / 2, y: size.height / 2), in: context) }
                .accessibilityHidden(true)
            if let foot = spots.first {
                Color.clear
                    .frame(width: 2, height: 2)
                    .srLineStart(.bottom)
                    .position(x: foot.at.x, y: foot.at.y + fit.mark / 2 - 1)
                    .accessibilityHidden(true)
            }
            ForEach(Array(zip(read.nodes, spots)), id: \.0.key) { node, spot in
                let lit = near.contains(node.key)
                name(node, spot, fit.name, lit: lit)
                mark(node, fit.mark, lit: lit).position(spot.at)
            }
        }
    }

    /// The strongest drawn last, over the rest.
    private func lines(_ places: [String: CGPoint], _ centre: CGPoint, in context: GraphicsContext) {
        for edge in read.links.reversed() {
            guard let a = places[edge.from], let b = places[edge.to] else { continue }
            var path = Path()
            path.move(to: a)
            path.addQuadCurve(to: b, control: WebLayout.bend(a, b, centre: centre))
            let (width, sure): (CGFloat, Double) = edge.strength == "strong" ? (3.5, 1) : edge.strength == "clear" ? (2.25, 0.8) : (1.25, 0.6)
            let shown = picked.map { $0 == edge.from || $0 == edge.to ? 1 : 0.1 } ?? sure
            context.stroke(path, with: .color((edge.rises ? together : apart).opacity(shown)), style: Self.stroke(width, rises: edge.rises))
        }
    }

    private func mark(_ node: MeasuresRead.Node, _ size: CGFloat, lit: Bool) -> some View {
        let behind = poster?.ground ?? SR.paper
        return Button {
            pick(node.key)
        } label: {
            SRSymbolMark(symbol: ReadMark.symbol(node.key), hue: ReadMark.hue(node.key), size: size, glyph: size * 0.44)
                .opacity(lit ? 1 : 0.3)
                // Nothing shows through one that has stood back.
                .background(Circle().fill(behind).padding(-2))
                .overlay { if picked == node.key { Circle().strokeBorder(SR.ink, lineWidth: 2).padding(-4) } }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(node.label)
        .accessibilityValue(InsightsWords.spoken(node, read.links, read.nodes))
        .accessibilityHint("Shows only its links")
        .accessibilityAddTraits(picked == node.key ? [.isSelected] : [])
        .accessibilityIdentifier("insights-node-\(node.key)")
    }

    private func name(_ node: MeasuresRead.Node, _ spot: WebLayout.Spot, _ room: CGSize, lit: Bool) -> some View {
        let two = room.height > 20
        return Text(two ? node.label.replacingOccurrences(of: " ", with: "\n") : node.label)
            // One size at every text setting, because it has this much room
            // and no more: the words under the web are the ones that grow, and
            // say every name again. `SR.Text` would grow whatever it is told.
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(lit ? SR.ink : SR.inkMuted)
            .multilineTextAlignment(spot.side < 0 ? .trailing : spot.side > 0 ? .leading : .center)
            .lineLimit(two ? 2 : 1)
            .minimumScaleFactor(0.6)
            .frame(width: room.width, height: room.height, alignment: spot.side < 0 ? .trailing : spot.side > 0 ? .leading : .center)
            .contentShape(Rectangle())
            .onTapGesture { pick(node.key) }
            .position(spot.name)
            .accessibilityHidden(true)
    }

    private func pick(_ key: String) {
        SRHaptic.select()
        withAnimation(.snappy(duration: 0.25)) { picked = picked == key ? nil : key }
    }
}

/// As wide as it is given, and as tall as the web is at that width.
private struct WebFrame: Layout {
    let count: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.map { $0.isFinite ? $0 : 390 } ?? 390
        return WebLayout.size(count, in: width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// One link of the web in words, opening the page about the two.
struct InsightsLinkStop: View {
    let edge: MeasuresRead.Edge
    let title: String
    let open: () -> Void

    var body: some View {
        let hue = ReadMark.hue(edge.from), detail = InsightsWords.detail(edge.detail)
        Button {
            SRHaptic.tap()
            open()
        } label: {
            SRStopRow(stop: SRStop(mark: .symbol(ReadMark.symbol(edge.from), hue), title: title, detail: detail, figure: edge.figure,
                                   titleLines: 2, detailLines: 4, tint: hue.onPage))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReadWords.spoken(title, edge.figure, detail))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("insights-link-\(edge.from)-\(edge.to)")
    }
}

/// A link opened from the web, whose page needs the measure's own answer.
struct ReadLinkOpening: View {
    let measure: String
    let link: String
    @StateObject private var store: ReadStore<MeasureRead>

    init(measure: String, link: String) {
        self.measure = measure
        self.link = link
        _store = StateObject(wrappedValue: ReadStore(ReadPath.measure(measure)))
    }

    var body: some View {
        Group {
            if let read = store.value, let link = read.links.first(where: { $0.key == link }) {
                ReadLinkScreen(ref: ReadLinkRef(subject: read.label, link: link))
            } else {
                ReadPage(title: ReadMark.title(measure), ramp: [ReadMark.hue(measure).onPage], identifier: "health-link") {
                    // The measure came and this is no longer one of its links.
                    ReadWaiting(state: store.value == nil ? store.state : .missing(""), what: "That link", retry: again)
                }
            }
        }
        .task { await store.load() }
    }

    private func again() {
        Task { await store.load() }
    }
}

// MARK: - The hub's parts

/// What has crossed the line it was given, or is about to.
struct InsightsAttention: View {
    let hub: HubDigest
    @EnvironmentObject private var router: Router

    var body: some View {
        let good = hub.tripwires.filter { $0.tripped && InsightsWords.welcome($0.key) }
        let live = hub.tripwires.filter { $0.live && !good.contains($0) }.sorted { $0.tripped && !$1.tripped }
        let clear = hub.tripwires.filter { $0.state == "clear" }.count
        let ways = InsightsWords.wires(live: live.count + good.count, clear: clear, unread: hub.tripwires.count - live.count - good.count - clear)
        if !hub.tripwires.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if !live.isEmpty { SRLineHeading(text: "Needs a look") }
                ForEach(live) { TripwireStop(tripwire: $0) }
                if !good.isEmpty { SRLineHeading(text: "Within reach") }
                ForEach(good) { TripwireStop(tripwire: $0) }
                ReadDoor(title: ways.title, detail: ways.detail, symbol: "checkmark", hue: .steps, identifier: "insights-tripwires") {
                    router.push(HealthRoute.tripwires, on: .health)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("insights-attention")
        }
    }
}

/// One tripwire: what it watches, where that is, and how far it has got. It
/// opens the page about what it watches.
struct TripwireStop: View {
    let tripwire: HubDigest.Tripwire
    @EnvironmentObject private var router: Router

    private var welcome: Bool { InsightsWords.welcome(tripwire.key) }

    private var word: String {
        switch tripwire.state {
        case "tripped": return welcome ? "Within reach" : "Tripped"
        case "close": return "Close"
        case "clear": return "Clear"
        default: return "No reading"
        }
    }

    private var colour: Color {
        switch tripwire.state {
        case "tripped": return welcome ? SR.good : SR.error
        case "close": return SR.warn
        case "clear": return SR.good
        default: return SR.inkMuted
        }
    }

    private var symbol: String {
        switch tripwire.state {
        case "tripped": return welcome ? "flag.checkered" : "exclamationmark.triangle.fill"
        case "close": return "exclamationmark"
        case "clear": return "checkmark"
        default: return "questionmark"
        }
    }

    private var hue: SR.Hue {
        switch tripwire.state {
        case "tripped" where !welcome: return .alerts
        case "close": return .rings
        default: return .steps
        }
    }

    private var detail: String {
        let now = tripwire.now == "—" ? nil : "\(tripwire.now.replacingOccurrences(of: " · ", with: ", ").replacingOccurrences(of: "/night", with: " a night"))."
        return SleepWords.spaced([now, "\(InsightsWords.trigger(tripwire.trigger))." as String?, tripwire.meaning].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
    }

    var body: some View {
        let to = InsightsWords.watches(tripwire.key)
        ReadTap(open: to.map { to in { router.push(to.route, on: .health) } }) {
            SRStopRow(stop: SRStop(mark: .symbol(symbol, hue), title: tripwire.signal, detail: detail, figure: word, figureColour: colour,
                                   titleLines: 2, detailLines: 12, long: true, tint: hue.onPage))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReadWords.spoken(tripwire.signal, word, detail))
        .accessibilityAddTraits(to == nil ? [] : .isButton)
        .accessibilityIdentifier("tripwire-\(tripwire.key)")
    }
}

extension InsightsWords.Watches {
    var route: HealthRoute {
        switch self {
        case .measure("sleep"): return .sleep
        case .measure(let key): return .measure(key)
        case .activities: return .activities
        case .segments: return .segments
        }
    }
}

/// Today as one score, how it reads, and what it is made of.
struct InsightsReadiness: View {
    let hub: HubDigest
    @EnvironmentObject private var router: Router

    var body: some View {
        if let readiness = hub.readiness {
            SRLineHeading(text: "Ready for today")
            ReadShareRow(title: "\(InsightsWords.eased(readiness.label).lowercased().uppercasedFirst)", detail: readiness.recommendation, figure: "\(Int(readiness.score.rounded()))",
                         share: readiness.score / 100, symbol: "gauge.with.needle", hue: .health)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("insights-readiness")
            ForEach(readiness.factors) { factor in
                let key = InsightsWords.factor(factor.key), hue = ReadMark.hue(key ?? factor.key)
                ReadTap(open: key.map { key in { router.push(InsightsWords.Watches.measure(key).route, on: .health) } }) {
                    ReadShareRow(title: factor.label, detail: "\(Int((factor.weight * 100).rounded()))% of it", figure: "\(Int(factor.score.rounded()))",
                                 share: factor.score / 100, symbol: ReadMark.symbol(key ?? factor.key), hue: hue)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(factor.label), \(Int(factor.score.rounded())) out of 100")
                .accessibilityAddTraits(key == nil ? [] : .isButton)
                .accessibilityIdentifier("insights-factor-\(factor.key)")
            }
        }
        if let lede = hub.lede, !lede.isEmpty { ReadSays(text: lede, identifier: "insights-lede") }
        if hub.isMock { ReadSays(text: "These are made-up figures. No real reading landed in this window.", identifier: "insights-mock") }
    }
}

/// The first few of the site's moves, and the way to them all.
struct InsightsMoves: View {
    let hub: HubDigest
    @EnvironmentObject private var router: Router

    var body: some View {
        if !hub.moves.isEmpty {
            SRLineHeading(text: "What would help most")
            ForEach(hub.moves.prefix(3)) { move in
                Button(action: open) { MoveStop(move: move) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("insights-move-\(move.rank)")
            }
            if hub.moves.count > 3 {
                ReadDoor(title: "All \(hub.moves.count) moves", detail: "What each buys and costs", symbol: "list.number", hue: .flows, identifier: "insights-moves", open: go)
            }
        }
    }

    private func open() {
        SRHaptic.tap()
        go()
    }

    private func go() { router.push(HealthRoute.moves, on: .health) }
}

/// A move: its place, what it is, what it buys and costs, and its leverage.
struct MoveStop: View {
    let move: HubDigest.Move
    var whole = false

    var body: some View {
        let leverage = InsightsWords.leverage(move.leverage), title = InsightsWords.eased(move.title)
        let says = [move.buys, move.costs.isEmpty ? "" : "Costs: \(move.costs.lowercasedFirst)", whole ? leverage.map { "\($0.detail)." } ?? "" : ""]
        let detail = SleepWords.spaced(says.filter { !$0.isEmpty }.joined(separator: " "))
        SRStopRow(stop: SRStop(mark: .number(move.rank, .flows), title: title, detail: detail, figure: leverage?.figure, titleLines: 3, detailLines: whole ? 20 : 4,
                               long: true, tint: SR.Hue.flows.onPage))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ReadWords.spoken("\(move.rank). \(title)", nil, [detail, leverage?.spoken].compactMap { $0 }.joined(separator: " ")))
    }
}

/// The pages the rest is on.
struct InsightsDoors: View {
    let hub: HubDigest
    @EnvironmentObject private var router: Router

    var body: some View {
        SRLineHeading(text: "Further in")
        if !hub.instruments.isEmpty {
            let watching = hub.instruments.filter { $0.tone == .watch || $0.tone == .bad }.count
            ReadDoor(title: "Instruments", detail: watching == 0 ? "All \(hub.instruments.count) in range" : "\(watching) of \(hub.instruments.count) to watch",
                     symbol: "gauge.with.dots.needle.33percent", hue: .health, identifier: "insights-instruments") { go(.instruments) }
        }
        if !hub.experiments.isEmpty {
            let live = hub.experiments.filter(\.live).count
            ReadDoor(title: "Experiments", detail: "\(live) running, \(hub.experiments.count - live) waiting", symbol: "testtube.2", hue: .wildmind,
                     identifier: "insights-experiments") { go(.experiments) }
        }
        if let verdict = hub.verdict {
            ReadDoor(title: "The verdict", detail: InsightsWords.eased(verdict.headline.joined(separator: " ")), symbol: "text.quote", hue: .daydream,
                     identifier: "insights-verdict") { go(.verdict) }
        }
    }

    private func go(_ route: HealthRoute) { router.push(route, on: .health) }
}
