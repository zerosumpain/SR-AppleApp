import SwiftUI

/// Stats: the whole of what the valley counts, for the two of them.
///
/// It opens on this life against every other, drawn, since that is what a
/// death's alert brings somebody here to see. The line leaves this life's bar
/// and runs down through how they are now, what they have left, where today has
/// gone, how it has all been going, this life's totals and every life before
/// it. The two are always side by side, JKai on the left.
///
/// `GET api/native/wildmind/stats` (`WildmindFeeds.stats`), once a minute. The
/// words and the rules for them are `WildmindLine`'s.
struct WildmindStatsScreen: View {
    @ObservedObject private var feed = WildmindFeeds.stats
    @ObservedObject private var store = WildmindStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var span: WildmindLine.Span = .recent
    /// The trend whose chart is open. The first, until somebody chooses.
    @State private var chosen: String?
    @State private var everyLife = false

    /// The parts of the page, in order: what the strip jumps to.
    private enum Part: String, CaseIterable {
        case now, stores, today, trends, totals, lives

        var chip: SRChip {
            switch self {
            case .now: return SRChip(id: rawValue, title: "Now", icon: symbol)
            case .stores: return SRChip(id: rawValue, title: "Put by", icon: symbol)
            case .today: return SRChip(id: rawValue, title: "Today", icon: symbol)
            case .trends: return SRChip(id: rawValue, title: "Trends", icon: symbol)
            case .totals: return SRChip(id: rawValue, title: "This life", icon: symbol)
            case .lives: return SRChip(id: rawValue, title: "Every life", icon: symbol)
            }
        }

        var symbol: String {
            switch self {
            case .now: return "heart.fill"
            case .stores: return "basket.fill"
            case .today: return "clock.fill"
            case .trends: return "chart.xyaxis.line"
            case .totals: return "sum"
            case .lives: return "trophy.fill"
            }
        }

        var hue: SR.Hue {
            switch self {
            case .now: return .health
            case .stores: return .steps
            case .today: return .trips
            case .trends: return .daydream
            case .totals: return .backlog
            case .lives: return .wildmind
            }
        }

        /// The line's colour as it comes into this part.
        var before: SR.Hue {
            switch self {
            case .now: return .health
            case .stores: return .health
            case .today: return .steps
            case .trends: return .trips
            case .totals: return .daydream
            case .lives: return .backlog
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Group {
                    if let digest = feed.value { page(digest) } else { without }
                }
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("wildmind-stats-screen")
            .srRefreshable { await ask() }
            .srPinnedStrip {
                if feed.value != nil {
                    SRChipStrip(chips: Part.allCases.map(\.chip), identifier: "wildmind-stats-strip") { chip in
                        withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(chip.id, anchor: .top) }
                    }
                }
            }
        }
        .srGround(.wire)
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                await ask()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func ask() async {
        await feed.load()
        if feed.value == nil { await store.load() }
    }

    private func names(_ d: WildmindDigest) -> (main: String, companion: String) {
        (d.person(WildmindWho.main)?.name ?? "JKai", d.person(WildmindWho.companion)?.name ?? "Wren")
    }

    // MARK: - Without the route

    /// A valley or a site from before the stats: what the public snapshot has.
    @ViewBuilder
    private var without: some View {
        if feed.phase != .loading, let snapshot = store.answer?.snapshot {
            VStack(alignment: .leading, spacing: SR.sectionGap) {
                VStack(alignment: .leading, spacing: 12) {
                    SRLead(sentence: WildmindLine.sentence(snapshot, state: store.state), identifier: "wildmind-stats-sentence")
                    WildmindStaleNote(text: "The valley\u{2019}s stats didn\u{2019}t come just now, so this is what it tells everybody.")
                }
                WildmindReadings(snapshot: snapshot, state: store.state)
            }
            .padding(.horizontal, SR.gutter)
            .padding(.top, 10)
        } else {
            WildmindLaneStateView(phase: feed.phase, what: "Stats") {
                Task { await ask() }
            }
            .padding(.horizontal, SR.gutter)
        }
    }

    // MARK: - The page

    private func page(_ d: WildmindDigest) -> some View {
        let lives = WildmindLine.lives(d)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                SRLead(sentence: WildmindLine.summary(d), identifier: "wildmind-stats-sentence")
                if feed.stale { WildmindStaleNote() }
            }
            .padding(.horizontal, SRLine.trailing)
            .padding(.top, 10)
            .padding(.bottom, 16)
            if !lives.isEmpty {
                WildmindLives(lives: lives)
                WildmindFall(colours: [WildmindTone.drawn(.wildmind), WildmindTone.drawn(.health)], from: Self.foot(lives.count))
            }
            now(d)
            stores(d)
            today(d)
            trends(d)
            totals(d)
            every(d, lives)
        }
    }

    /// Under this life's bar, the last of them.
    private static func foot(_ count: Int) -> (CGFloat) -> CGFloat {
        { wide in
            let bars = wide - WildmindLives.margin * 2
            return WildmindLives.margin + bars * (CGFloat(count) - 0.5) / CGFloat(max(1, count))
        }
    }

    private func part<Content: View>(_ part: Part, _ title: String, detail: String? = nil, last: Bool = false,
                                     @ViewBuilder content: () -> Content) -> some View {
        WildmindPart(symbol: part.symbol, hue: part.hue, title: title, detail: detail, content: content)
            .wildmindRail(from: WildmindTone.drawn(part.before), WildmindTone.drawn(part.hue), after: !last)
            .id(part.rawValue)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("wildmind-stats-\(part.rawValue)")
    }

    // MARK: Now

    private func now(_ d: WildmindDigest) -> some View {
        part(.now, "Now", detail: WildmindLine.air(d)) {
            let vitals = WildmindLine.vitals(d)
            if vitals.isEmpty {
                WildmindSays("There is nobody left to read.", quiet: true)
            } else {
                WildmindSides(pairs: vitals, names: names(d), whole: true)
                WildmindSays("Out of 100. Under 35 is trouble, and under 15 is close to killing them.", quiet: true)
            }
        }
    }

    // MARK: What is put by

    private func stores(_ d: WildmindDigest) -> some View {
        part(.stores, "What they have put by", detail: "How long it would last, and the last fortnight") {
            let shelves = WildmindLine.shelves(d)
            if shelves.isEmpty {
                WildmindSays("Nothing, now that nobody is there to eat it.", quiet: true)
            }
            ForEach(shelves) { shelf in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(shelf.label)
                            .font(SR.Text.title(15))
                            .foregroundStyle(SR.ink)
                        if let note = shelf.note {
                            Text(note)
                                .font(SR.Text.secondary(13))
                                .foregroundStyle(SR.inkMuted)
                        }
                    }
                    ForEach(shelf.stocks) { WildmindStockRow(stock: $0) }
                }
            }
        }
    }

    // MARK: Today

    private func today(_ d: WildmindDigest) -> some View {
        part(.today, "Today", detail: d.valley?.day.map { "Day \(HomeBriefing.grouped($0)) so far" }) {
            let rows = WildmindLine.today(d)
            if rows.isEmpty {
                WildmindSays("The day has only just begun.", quiet: true)
            } else {
                WildmindSides(pairs: rows, names: names(d))
            }
        }
    }

    // MARK: Trends

    @ViewBuilder
    private func trends(_ d: WildmindDigest) -> some View {
        part(.trends, "Trends", detail: "Tap one to open it, and a day to read it") {
            if d.trends?.list.isEmpty == false {
                Picker("Over", selection: $span) {
                    ForEach(WildmindLine.Span.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("wildmind-stats-span")
            } else {
                WildmindSays("Trends start once a day or two has been lived.", quiet: true)
            }
        }
        if let trends = d.trends {
            ForEach(WildmindLine.groups) { group in
                let list = trends.list.filter { $0.group == group.id }
                if !list.isEmpty {
                    SRLineHeading(text: group.label)
                        .wildmindRail(from: WildmindTone.drawn(.daydream), WildmindTone.drawn(.daydream))
                    ForEach(list) { trend($0, trends, d) }
                }
            }
        }
    }

    @ViewBuilder
    private func trend(_ trend: WildmindDigest.Trend, _ trends: WildmindDigest.Trends, _ d: WildmindDigest) -> some View {
        let line = WildmindTone.drawn(.daydream)
        let isOpen = trend.key == (chosen ?? trends.list.first?.key)
        Button {
            SRHaptic.select()
            withAnimation(.easeOut(duration: 0.25)) { chosen = isOpen ? "" : trend.key }
        } label: {
            WildmindTrendRow(trend: trend, trends: trends, span: span, names: names(d), hue: .daydream, isOpen: isOpen)
        }
        .buttonStyle(.plain)
        .wildmindRail(from: line, line)
        .accessibilityIdentifier("wildmind-trend-\(trend.key)")
        if isOpen {
            SRLineRow(mark: nil) {
                WildmindTrendChart(trend: trend, trends: trends, span: span, names: names(d))
                    .id("\(trend.key)-\(span.rawValue)")
            }
            .wildmindRail(from: line, line)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("wildmind-trend-chart")
        }
    }

    // MARK: This life

    private func totals(_ d: WildmindDigest) -> some View {
        part(.totals, "This life so far", detail: d.life.map { "Life \($0.n), \(WildmindLine.days($0.days))" }) {
            WildmindSides(pairs: WildmindLine.totals(d), names: names(d))
        }
    }

    // MARK: Every life

    @ViewBuilder
    private func every(_ d: WildmindDigest, _ lives: [WildmindDigest.Past]) -> some View {
        let endings = WildmindLine.endings(d)
        let line = WildmindTone.drawn(.wildmind)
        // Newest first, and this one is what the page opened on.
        let past = Array(lives.filter { !$0.current }.reversed())
        let shown = everyLife ? past : Array(past.prefix(8))
        part(.lives, "Every life", detail: past.isEmpty ? "This is the first" : "What ended the \(HomeBriefing.grouped(past.count)) before this one", last: past.isEmpty) {
            if !endings.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(endings) { ending in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(ending.id)
                                    .font(SR.Text.secondary(14))
                                    .foregroundStyle(SR.inkSecondary)
                                Spacer(minLength: 8)
                                Text(HomeBriefing.grouped(ending.n))
                                    .font(SRType.rounded(15, .heavy, .subheadline).monospacedDigit())
                                    .foregroundStyle(SR.ink)
                            }
                            WildmindBar(share: ending.share, colour: line)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(ending.id), \(ending.n)")
                    }
                }
            }
        }
        ForEach(shown) { life in
            let end = life.id == shown.last?.id && shown.count == past.count
            SRStopRow(stop: SRStop(mark: life.who == WildmindWho.companion ? .ring(SR.accentInk) : .dot(SR.accent),
                                   title: "Life \(life.n)", detail: WildmindLine.end(life), figure: WildmindLine.days(life.days)))
                .wildmindRail(from: line, line, after: !end)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(WildmindLine.told(life))
        }
        if shown.count < past.count {
            SRLineRow(mark: .ring(line)) {
                Button {
                    SRHaptic.tap()
                    withAnimation(.easeOut(duration: 0.25)) { everyLife = true }
                } label: {
                    SRAnswer(title: "All \(HomeBriefing.grouped(past.count))")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wildmind-every-life")
                Spacer(minLength: 0)
            }
            .wildmindRail(from: line, line, after: false)
        }
    }
}

/// What one of them has of one thing: how long it would last, how much there
/// is, and the last fortnight.
private struct WildmindStockRow: View {
    let stock: WildmindLine.Stock

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            WildmindDot(who: stock.id)
            VStack(alignment: .leading, spacing: 1) {
                Text(stock.figure)
                    .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                    .foregroundStyle(WildmindTone.ink(stock.tone))
                if let held = stock.held {
                    Text(held)
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let trend = stock.trend { SRTrend(trend: trend, colour: WildmindTone.of(who: stock.id)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stock.spoken)
    }
}
