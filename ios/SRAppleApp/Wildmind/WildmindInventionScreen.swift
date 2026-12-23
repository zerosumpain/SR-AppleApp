import SwiftUI

/// One invention, explained: what it is, why they wanted it, how it is made and
/// what that does, why it works, what it changed, how much it is used, and what
/// it came from and led to.
///
/// The thing itself is at the top, drawn, and the line that leaves it is in the
/// colour of the problem it solves all the way down. Only what the valley knows
/// is on the page, and only the parts there is something to say in
/// (`WildmindThings.parts`).
///
/// `GET api/native/wildmind/invention?id=` (`WildmindFeeds.invention`). While it
/// is on its way, and from a valley that cannot explain its inventions, the
/// page is made of what the list says of it.
struct WildmindInventionScreen: View {
    let id: String
    @ObservedObject private var feed: WildmindFeed<WildmindExplainedReply>
    @ObservedObject private var list = WildmindFeeds.inventions
    @Environment(\.scenePhase) private var scenePhase
    /// The parts whose long list has been opened out.
    @State private var opened: Set<WildmindThings.Part> = []

    init(id: String) {
        self.id = id
        _feed = ObservedObject(wrappedValue: WildmindFeeds.invention(id))
    }

    private var entry: WildmindInventionEntry? { list.value?.inventions.first { $0.id == id } }
    private var explained: WildmindExplained? {
        feed.value?.invention ?? entry.map { WildmindThings.explained($0, problems: list.value?.problems ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let explained { page(explained) } else { without }
            }
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("wildmind-invention-screen")
        .srRefreshable {
            WildmindStills.shared.again()
            await ask()
        }
        .srGround(.wire)
        .navigationTitle(explained?.name ?? "Invention")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await ask()
        }
    }

    /// The page, and the list where there is none yet: it knows what its
    /// relations are for, and is the page itself on an older valley.
    private func ask() async {
        await feed.load()
        if list.value == nil { await list.load() }
    }

    @ViewBuilder
    private var without: some View {
        if feed.phase == .missing {
            SREmpty(title: "Not in this valley", icon: "lightbulb.slash", message: WildmindThings.gone)
                .accessibilityIdentifier("wildmind-invention-gone")
        } else {
            // The list may still have it.
            WildmindLaneStateView(phase: list.phase == .loading ? .loading : feed.phase, what: "What it is and how it works") {
                Task { await ask() }
            }
            .padding(.horizontal, SR.gutter)
        }
    }

    // MARK: - The page

    private func page(_ x: WildmindExplained) -> some View {
        let hue = WildmindTone.need(x.need?.key)
        let line = WildmindTone.drawn(hue)
        let parts = WildmindThings.parts(x)
        return VStack(alignment: .leading, spacing: 0) {
            SRLead(sentence: WildmindThings.lead(x), identifier: "wildmind-invention-sentence")
                .padding(.horizontal, SRLine.trailing)
                .padding(.top, 10)
                .padding(.bottom, 18)
            WildmindPlinth(id: x.id, need: x.need?.key, drawable: x.picture)
                .frame(maxWidth: .infinity)
            if parts.isEmpty {
                WildmindSays("Nobody wrote anything down about this one.", quiet: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)
            } else {
                WildmindFall(colours: [line, line])
                ForEach(parts, id: \.self) { part in
                    section(part, x, hue, last: part == parts.last)
                }
            }
            if let note { WildmindStaleNote(text: note).padding(.horizontal, SRLine.trailing).padding(.top, 18) }
        }
    }

    /// Why there is no more of it than this.
    private var note: String? {
        if feed.value != nil { return feed.stale ? WildmindStaleNote().text : nil }
        switch feed.phase {
        case .loading, .ready: return nil
        case .notOnSite, .offline: return "The rest of its story needs a newer valley than this one."
        default: return "The rest of its story didn\u{2019}t load. Pull down to try again."
        }
    }

    @ViewBuilder
    private func section(_ part: WildmindThings.Part, _ x: WildmindExplained, _ hue: SR.Hue, last: Bool) -> some View {
        let line = WildmindTone.drawn(hue)
        let head = part == .made || part == .from || part == .ledTo
        WildmindPart(symbol: part.symbol, hue: hue, title: WildmindThings.title(part, x), detail: WildmindThings.detail(part, x)) {
            switch part {
            case .what: what(x)
            case .why: why(x, line)
            case .works: works(x)
            case .changed: changed(x, line)
            case .use: use(x)
            case .tries: tries(x)
            case .made, .from, .ledTo: EmptyView()
            }
        }
        // Before the first there is only the fall, in the same colour.
        .wildmindRail(from: line, line, after: head || !last)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wildmind-part-\(part.rawValue)")
        switch part {
        case .made: WildmindRecipe(x: x, hue: hue, last: last)
        case .from: family(part, WildmindThings.from(x), line, last: last)
        case .ledTo: family(part, WildmindThings.ledTo(x), line, last: last)
        default: EmptyView()
        }
    }

    // MARK: What it is

    @ViewBuilder
    private func what(_ x: WildmindExplained) -> some View {
        if let what = x.what { WildmindSays(what, strong: true) }
        if !x.figures.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(x.figures.enumerated()), id: \.offset) { _, figure in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(figure.label)
                            .font(SR.Text.secondary(14))
                            .foregroundStyle(SR.inkSecondary)
                        Text(figure.value)
                            .font(SRType.rounded(15, .heavy, .subheadline))
                            .foregroundStyle(SR.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Why they wanted it

    @ViewBuilder
    private func why(_ x: WildmindExplained, _ line: Color) -> some View {
        if let why = x.why {
            if let matters = why.matters { WildmindSays(matters, strong: true) }
            if let problem = why.problem { WildmindQuote(text: problem, who: x.who, name: x.by) }
            if let idea = why.idea { WildmindQuote(text: idea, who: x.who, name: why.problem == nil ? x.by : nil) }
            if let then = why.then { WildmindSays(then) }
            let week = WildmindThings.week(why.spent)
            if !week.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hours a day, the week before")
                        .font(SR.Text.label(13))
                        .foregroundStyle(SR.inkMuted)
                    ForEach(week) { hour in
                        WildmindMeasure(label: hour.label, figure: hour.figure, share: hour.share, colour: hour.lit ? line : SR.inkGhost)
                    }
                }
            }
        }
    }

    // MARK: Why it works

    @ViewBuilder
    private func works(_ x: WildmindExplained) -> some View {
        if let how = x.how {
            if let reason = how.reason { WildmindSays(reason, strong: true) }
            points(how.using, symbol: "plus")
            points(how.notes, symbol: "checkmark")
            points(how.limits, symbol: "exclamationmark")
        }
    }

    @ViewBuilder
    private func points(_ list: [String], symbol: String) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, text in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: symbol)
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(SR.inkMuted)
                            .frame(width: 14)
                            .accessibilityHidden(true)
                        WildmindSays(text)
                    }
                }
            }
        }
    }

    // MARK: What it changed

    private func changed(_ x: WildmindExplained, _ line: Color) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(WildmindThings.changes(x.changed)) { change in
                VStack(alignment: .leading, spacing: 8) {
                    WildmindSays(change.text, strong: change.doubt == nil)
                    ForEach(Array(change.bars.enumerated()), id: \.offset) { index, bar in
                        WildmindMeasure(label: bar.label, figure: bar.figure, share: bar.share, colour: index == 0 ? SR.inkGhost : line, hollow: change.doubt != nil)
                    }
                    if let doubt = change.doubt {
                        Label(doubt, systemImage: "questionmark.circle")
                            .font(SR.Text.label(13))
                            .foregroundStyle(SR.inkMuted)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: How much it is used

    @ViewBuilder
    private func use(_ x: WildmindExplained) -> some View {
        if let says = x.use?.says { WildmindSays(says, strong: true) }
        let split = WildmindThings.split(x.use)
        if !split.isEmpty { WildmindSplit(shares: split) }
    }

    // MARK: Where it came from, and what it led to

    @ViewBuilder
    private func family(_ part: WildmindThings.Part, _ all: [WildmindThings.Relative], _ line: Color, last: Bool) -> some View {
        let few = opened.contains(part) ? all : Array(all.prefix(6))
        let more = WildmindThings.more(few.count, of: all.count)
        ForEach(few) { one in
            relative(one)
                .wildmindRail(from: line, line, after: !(last && more == nil && one.id == few.last?.id))
        }
        if let more {
            SRLineRow(mark: .ring(line)) {
                Button {
                    SRHaptic.tap()
                    withAnimation(.easeOut(duration: 0.25)) { _ = opened.insert(part) }
                } label: {
                    SRAnswer(title: more)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wildmind-more-\(part.rawValue)")
                Spacer(minLength: 0)
            }
            .wildmindRail(from: line, line, after: !last)
        }
    }

    @ViewBuilder
    private func relative(_ one: WildmindThings.Relative) -> some View {
        if one.invented {
            NavigationLink(value: WildmindPage.invention(one.id)) {
                WildmindThingRow(id: one.id, need: WildmindFeeds.entry(one.id)?.solves) {
                    VStack(alignment: .leading, spacing: 2) {
                        SRStopWords(title: one.name, detail: one.how, titleLines: 2, detailLines: 2)
                        if let credit = one.credit {
                            Text(credit)
                                .font(SR.Text.mono())
                                .foregroundStyle(SR.inkMuted)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel([one.name, one.how, one.credit].compactMap { $0 }.joined(separator: ". "))
            .accessibilityIdentifier("wildmind-relative-\(one.id)")
        } else {
            // Something they were born knowing: there is no page about it.
            SRStopRow(stop: SRStop(mark: .ring(SR.inkGhost), title: one.name, detail: one.how, titleLines: 2, detailLines: 2))
                .accessibilityElement(children: .combine)
        }
    }

    // MARK: The tries before it

    @ViewBuilder
    private func tries(_ x: WildmindExplained) -> some View {
        ForEach(Array((x.tries?.list ?? []).enumerated()), id: \.offset) { _, one in
            VStack(alignment: .leading, spacing: 3) {
                if let day = one.day {
                    Text("Day \(HomeBriefing.grouped(day))")
                        .font(SR.Text.mono())
                        .foregroundStyle(SR.inkMuted)
                }
                WildmindSays(one.what.uppercasedFirst)
                if let verdict = one.verdict { WildmindSays(verdict.uppercasedFirst, quiet: true) }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// A label, a bar and its figure, in a column of them.
private struct WildmindMeasure: View {
    let label: String
    let figure: String
    let share: Double
    let colour: Color
    var hollow = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var labelWidth: CGFloat = 72
    @ScaledMetric(relativeTo: .subheadline) private var figureWidth: CGFloat = 66

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        name
                        Spacer(minLength: 8)
                        value
                    }
                    bar
                }
            } else {
                HStack(spacing: 8) {
                    name.frame(width: labelWidth, alignment: .leading)
                    bar
                    value.frame(width: figureWidth, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(figure)")
    }

    private var name: some View {
        Text(label)
            .font(SR.Text.secondary(14))
            .foregroundStyle(SR.inkSecondary)
            .lineLimit(1)
    }

    private var value: some View {
        Text(figure)
            .font(SRType.rounded(15, .heavy, .subheadline).monospacedDigit())
            .foregroundStyle(SR.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private var bar: some View { WildmindBar(share: share, colour: colour, hollow: hollow) }
}

/// Whose hands they came from: one bar, shared.
private struct WildmindSplit: View {
    let shares: [WildmindThings.Share]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let room = geo.size.width - 2 * CGFloat(shares.count - 1)
                HStack(spacing: 2) {
                    ForEach(shares) { one in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(WildmindTone.of(who: one.id))
                            .frame(width: max(4, room * CGFloat(one.share)))
                    }
                }
            }
            .frame(height: 12)
            HStack {
                ForEach(shares) { one in
                    HStack(spacing: 6) {
                        WildmindDot(who: one.id)
                        Text(one.name)
                            .font(SR.Text.secondary(14))
                            .foregroundStyle(SR.inkSecondary)
                        Text(HomeBriefing.grouped(one.n))
                            .font(SRType.rounded(15, .heavy, .subheadline).monospacedDigit())
                            .foregroundStyle(SR.ink)
                    }
                    if one.id != shares.last?.id { Spacer(minLength: 8) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shares.map { "\($0.name) \($0.n)" }.joined(separator: ", "))
    }
}
