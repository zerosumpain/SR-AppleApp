import SwiftUI

/// The top of Home: the three things worth knowing — six on the large size —
/// each a figure, what it means and where it came from, and each a tap into
/// that place.
///
/// The ranking is `HomeBriefing`, pure. This view only gathers the facts from
/// the stores the tiles already fill (it asks the site for nothing of its
/// own) and draws the lines. A fixed height, like every tile: three rows'
/// room whether one line or three came back, so nothing under it moves.
///
/// The owner's tile ends in a "Morning report" row (`report`), the day's
/// written briefing; Home gives the tile that row's height as well
/// (`HomeGrid.briefingReport`). Nobody else's phone draws it.
struct HomeBriefingTile: View {
    let health: TodayHealth?
    let rings: ActivityRingsStore.Rings?
    let news: TodayNews?
    let household: HouseholdView?
    @ObservedObject var flows: FlowAttentionStore
    let open: (HomeInsight) -> Void
    var hide: (() -> Void)? = nil
    var customise: (() -> Void)? = nil
    /// Opens the morning report. Nil — no row — for anyone but the owner.
    var report: (() -> Void)? = nil

    @ObservedObject private var steps = FamilyStepsStore.shared
    @ObservedObject private var tasks = FamilyTasksStore.shared
    @ObservedObject private var forecast = FamilyForecastStore.shared
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var daydream = DaydreamStore.shared
    @ObservedObject private var messages = FamilyMessagesStore.shared
    @EnvironmentObject private var games: GamesStore
    @ObservedObject private var weather = TripWeatherStore.shared
    @Environment(\.homeColours) private var colours
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.homeTileSize) private var size

    /// Three lines on the wide tile, six on the large one; one fewer of
    /// each at the larger text sizes, where a last line of big type would be
    /// cut at the foot.
    private var limit: Int {
        let large = size == .hero
        if typeSize >= .xxLarge { return large ? 4 : 2 }
        return large ? 6 : 3
    }

    var body: some View {
        // Once a minute: "leaves in 25 min" must not sit still.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let lines = HomeBriefing.rank(facts(now: context.date), limit: limit)
            HomeTileFrame(kind: .briefing, look: .glass, badge: context.date.formatted(date: .omitted, time: .shortened)) {
                VStack(spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                        if index > 0 { Divider().overlay(SR.divider) }
                        HomeInsightRow(line: line) { open(line) }
                    }
                    Spacer(minLength: 0)
                    // The wide and large tiles only: Home gives those the row's room.
                    if let report, size == .wide || size == .hero {
                        Divider().overlay(SR.divider)
                        HomeMorningReportRow(action: report)
                    }
                }
            }
        }
        .contextMenu {
            if let report {
                Button { report() } label: { Label("Morning report", systemImage: "sun.horizon") }
            }
            if let hide {
                Button { hide() } label: { Label("Hide from Home", systemImage: "eye.slash") }
            }
            if let customise {
                Button { customise() } label: { Label("Arrange Home…", systemImage: "square.grid.2x2") }
            }
            if let colours {
                Button { colours() } label: { Label("Colours…", systemImage: "paintpalette") }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Worth knowing")
        .accessibilityIdentifier("home-briefing")
    }

    private func facts(now: Date) -> HomeBriefing.Facts {
        HomeFacts.gather(now: now, health: health, rings: rings, news: news, household: household, flows: flows, games: games)
    }
}

/// The foot of the owner's briefing tile: the day's written report, a push
/// away. One line, shrinking a little before it would be cut, so it fits the
/// row's fixed (scaled) height at every text size.
struct HomeMorningReportRow: View {
    let action: () -> Void

    var body: some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sun.horizon.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(SR.accentInk)
                    .accessibilityHidden(true)
                Text("Morning report")
                    .font(SR.Text.title(15))
                    .foregroundStyle(SR.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SR.inkGhost)
                    .accessibilityHidden(true)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Morning report")
        .accessibilityHint("The day's written briefing")
        .accessibilityIdentifier("home-morning-report")
    }
}

/// One line of the briefing: the source's mark in its hue, the figure set
/// large in the line's tone, what it means, and the quieter detail under it.
struct HomeInsightRow: View {
    let line: HomeInsight
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var mark: CGFloat = 32

    var body: some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: Self.symbol(line.source))
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Self.hue(line.source).onFill)
                    .frame(width: mark, height: mark)
                    .background(Circle().fill(Self.hue(line.source).gradient))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    headline
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let detail = line.detail {
                        Text(detail)
                            .font(SR.Text.secondary(13))
                            .foregroundStyle(SR.inkMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
                Spacer(minLength: 0)
                if line.source != .calm {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(SR.inkGhost)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(line.source == .calm)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spoken)
        .accessibilityAddTraits(line.source == .calm ? [] : .isButton)
        .accessibilityIdentifier("home-insight-\(line.source.rawValue)")
    }

    /// The figure and the words as one run of text, so a long line wraps or
    /// shrinks as a sentence rather than as two boxes side by side.
    private var headline: Text {
        let words = Text(line.text).font(SR.Text.title(15)).foregroundStyle(SR.ink)
        guard let figure = line.figure else { return words }
        return Text(figure).font(SR.Text.figure(18)).foregroundStyle(tone) + Text(" ") + words
    }

    private var tone: Color {
        switch line.tone {
        case .good: return SR.good
        case .warn: return SR.warn
        case .bad: return SR.error
        case .plain: return SR.ink
        }
    }

    static func hue(_ source: HomeInsight.Source) -> SR.Hue {
        switch source {
        case .watch, .moves: return SR.Hue.family
        case .diary, .trip, .weather: return SR.Hue.trips
        case .tasks, .rewards: return SR.Hue.tasks
        case .readiness, .vitals, .sleep, .calm: return SR.Hue.health
        case .rings: return SR.Hue.rings
        case .steps, .lead: return SR.Hue.steps
        case .flows: return SR.Hue.flows
        case .games, .turn: return SR.Hue.games
        case .messages, .mentions: return SR.Hue.messages
        case .daydream: return SR.Hue.daydream
        case .news: return SR.Hue.news
        case .waiting: return SR.Hue.move
        case .research: return SR.Hue.backlog
        }
    }

    static func symbol(_ source: HomeInsight.Source) -> String {
        switch source {
        case .watch: return "exclamationmark.triangle.fill"
        case .diary: return "calendar"
        case .trip: return "suitcase.rolling.fill"
        case .moves: return "clock.arrow.2.circlepath"
        case .tasks: return "checklist"
        case .readiness: return "gauge.with.dots.needle.67percent"
        case .vitals: return "waveform.path.ecg"
        case .rings: return "flame.fill"
        case .steps: return "figure.walk"
        case .flows: return "point.3.connected.trianglepath.dotted"
        case .games: return "gamecontroller.fill"
        case .messages: return "bubble.left.and.text.bubble.right.fill"
        case .mentions: return "at"
        case .weather: return "cloud.sun.rain.fill"
        case .sleep: return "bed.double.fill"
        case .turn: return "hand.point.right.fill"
        case .lead: return "crown.fill"
        case .rewards: return "sterlingsign.circle.fill"
        case .daydream: return "cloud.fill"
        case .news: return "newspaper.fill"
        case .waiting: return "hand.raised.fill"
        case .research: return "doc.text.magnifyingglass"
        case .calm: return "checkmark"
        }
    }
}
