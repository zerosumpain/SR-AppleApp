import SwiftUI

/// The health tab, as one line (John, 2026-12-22, of Home: "i want the same
/// design system approach to flow through").
///
/// /health has nine sections and is read top to bottom at a desk. A phone is
/// opened for one question, "how am I doing", so the tab answers it in a
/// sentence that says why, and then runs down through what the answer is made
/// of:
///
/// 0. the owner's coach, on a poster of its own: what to do about it;
/// 1. today's rings with readiness in the middle, which the line leaves from;
/// 2. last night, recovery, HRV and resting heart rate, each against your own
///    normal with a fortnight behind it, and each opening its own page;
/// 3. the last day's heart rate from this iPhone, drawn where the line is;
/// 4. today's steps and the week's training;
/// 5. the pages that are further in: Insights, Routes and Segments;
/// 6. the family.
///
/// Last night is the way in to Sleep and the week is the way in to
/// Activities, so nothing is on the page twice. What is said is decided in
/// `HealthLine` and `HomeBody`; the site's half is the owner's, and everybody
/// has the rest.
struct HealthScreen: View {
    /// Held, not observed: a tab root observing it redrew the whole tab on
    /// every fix and upload (the queue count moves with each one) — the #124
    /// fixes, one tab later. What the tab shows of it is mirrored below, and
    /// the upload line observes it on its own (`HeartFoot`).
    let companion: Companion
    @State private var companionPaired: Bool?
    @ObservedObject private var store = HealthStore.shared
    @StateObject private var hub = HealthHubStore()
    /// What to do today. The coach's own page draws from the same one, so an
    /// answer given there changes the front page too.
    @StateObject private var coach = ReadStore<CoachRead>(CoachPath.coach)
    @StateObject private var heart = HeartTimelineStore()
    /// Today's Move, Exercise and Stand, from this iPhone.
    @ObservedObject private var rings = ActivityRingsStore.shared
    @ObservedObject private var steps = FamilyStepsStore.shared
    /// The week's bars.
    @ObservedObject private var activities = ActivitiesStore.shared
    @State private var stepDays: [Double] = []
    /// The site has answered, or refused, once.
    @State private var settled = false
    /// What the daydream loop noticed about health. Silent when it fails.
    /// Loaded here so Insights opens on it; its stop counts it.
    @StateObject private var noticed = HealthNoticedStore()
    @ObservedObject private var feedback = NoticedFeedback.shared
    /// The site's figures and the pages behind them are the owner's /health.
    /// Gated on OWNER, not on the site being paired: a member's phone may hold
    /// a site credential for chat or news. Everybody keeps what is theirs:
    /// this phone's rings, steps and heart rate, and the family.
    @ObservedObject private var access = AccessStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .title2) private var leadHeight: CGFloat = 104

    /// The strip under the bar: the areas of /health, a tap from the top —
    /// the same furniture as Family's places and Games' sections. The owner's:
    /// the areas are the owner's /health.
    static let areas: [(chip: SRChip, route: HealthRoute)] = [
        (SRChip(id: "coach", title: "Coach", icon: "figure.strengthtraining.traditional"), .coach),
        (SRChip(id: "goals", title: "Goals", icon: "target"), .goals),
        (SRChip(id: "activities", title: "Activities", icon: "figure.run"), .activities),
        (SRChip(id: "sleep", title: "Sleep", icon: "bed.double.fill"), .sleep),
        (SRChip(id: "insights", title: "Insights", icon: "sparkle.magnifyingglass"), .insights),
        (SRChip(id: "routes", title: "Routes", icon: "map.fill"), .routes),
        (SRChip(id: "segments", title: "Segments", icon: "flag.checkered"), .segments),
    ]

    var body: some View {
        // The strip is pinned over the page, not stacked above it: stacked,
        // the page began under the strip and never scrolled behind the `sr.`
        // bar the way every other tab's does (John, 2026-10-27).
        page
            .srRefreshable {
                withAnimation(.easeOut(duration: 0.3)) { feedback.settleHeld() }
                rings.start()
                async let summary: Void = store.load(fresh: true)
                async let deep: Void = hub.load(fresh: true)
                async let heartRate: Void = heart.load(companion: companion)
                async let notes: Void = noticed.load()
                async let days: Void = loadDays()
                async let trainer: Void = coach.load(fresh: true)
                _ = await (summary, deep, heartRate, notes, days, trainer)
                settled = true
                try? await companion.refresh()
            }
            .srPinnedStrip {
                if access.current.owner {
                    SRChipStrip(chips: Self.areas.map(\.chip), identifier: "health-strip") { chip in
                        guard let area = Self.areas.first(where: { $0.chip.id == chip.id }) else { return }
                        router.push(area.route, on: .health)
                    }
                }
            }
            .srGround(.vital, page: .health)
        .onReceive(companion.$paired.removeDuplicates()) { companionPaired = $0 }
        .navigationTitle("Health")
        // Inline, not large. A large title renders BLANK on this OS with this
        // appearance proxy — the bar lays out at full height and paints no text.
        // Verified in CI screenshots; inline titles in the same build draw in
        // Inter Display correctly. A compact bar also gives a list more of the
        // screen, which on a phone is the thing actually being asked for.
        .navigationBarTitleDisplayMode(.inline)
        .srTabBar()
        // The Watch offers what the coach says, and hears of it from here.
        .onAppear { WatchBridge.shared.attach(coach: coach) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.openSettings(.health) } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Health settings")
            }
        }
        .navigationDestination(for: HealthFigure.self) { MeasureScreen(key: $0.key) }
        .navigationDestination(for: HealthFigureRef.self) { MeasureScreen(key: $0.today.key) }
        .navigationDestination(for: ReadLinkRef.self) { ReadLinkScreen(ref: $0) }
        // Every trails screen is pushed by value onto THIS stack, so an activity
        // can open a segment that opens another activity, and each is one swipe
        // back. Registered once, here, at the root.
        .navigationDestination(for: ActivityRef.self) { ActivityDetailScreen(ref: $0) }
        .navigationDestination(for: SegmentRef.self) { SegmentDetailScreen(ref: $0) }
        .navigationDestination(for: RouteRef.self) { PlannedRouteScreen(ref: $0) }
        .navigationDestination(for: HealthRoute.self) { route in
            switch route {
            case .coach: CoachScreen(store: coach)
            case .goals: GoalsScreen(coach: coach)
            case .activities: ActivitiesScreen(week: store.summary?.week, records: store.summary?.records ?? [])
            case .log: OutingLogScreen()
            case .segments: SegmentsScreen(hub: hub)
            case .routes: RoutesScreen()
            case .planRoute: PlanRouteScreen()
            case .nearbyRoutes: NearbyRoutesScreen()
            case .offlineMaps: OfflineMapsScreen()
            case .insights: HealthInsightsScreen(hub: hub, noticed: noticed)
            case .sleep: SleepAnalyticsScreen(hub: hub)
            case .measure(let key): MeasureScreen(key: key)
            case .link(let measure, let link): ReadLinkOpening(measure: measure, link: link)
            case .instruments: if let h = hub.hub { InstrumentsScreen(hub: h) }
            case .tripwires: if let h = hub.hub { TripwiresScreen(hub: h) }
            case .moves: if let h = hub.hub { MovesScreen(hub: h) }
            case .experiments: if let h = hub.hub { ExperimentsScreen(hub: h) }
            case .verdict: if let h = hub.hub, let v = h.verdict { VerdictScreen(verdict: v, asOf: h.asOf) }
            }
        }
        // A note rated here stays put while the tab is read; it goes once left.
        .onDisappear { feedback.settleHeld() }
        // Home stops the rings when the app leaves the front, whichever tab
        // was on it, and only Home's own task would start them again.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            rings.start()
            wake()
        }
        .task {
            // The rings are local and answer at once; then the sentence and
            // the figures, one small request; then everything else together,
            // filling in beneath them.
            rings.start()
            async let trainer: Void = coach.load()
            await store.load()
            settled = true
            async let deep: Void = hub.load()
            async let heartRate: Void = heart.load(companion: companion)
            async let notes: Void = noticed.load()
            async let days: Void = loadDays()
            _ = await (deep, heartRate, notes, days, trainer)
        }
    }

    // MARK: - The page

    private var page: some View {
        let owner = access.current.owner
        let facts = self.facts
        let stops = HealthLine.stops(facts.body, apart: owner ? apart : nil)
        // Until the site has answered once, the owner's page keeps its shape
        // rather than filling in from under the reader.
        let waiting = AccessStore.ownerSite && store.summary == nil && !settled
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    lead(HealthLine.sentence(facts), waiting: waiting)
                    if owner, coach.value != nil || !coach.settled {
                        CoachFront(read: coach.value) { router.push(HealthRoute.coach, on: .health) }
                            .padding(.bottom, 26)
                    }
                    if owner || !HealthRingsHead.empty(facts.readiness, rings.rings) {
                        HealthRingsHead(readiness: facts.readiness, rings: rings.rings, updated: updated)
                            .padding(.bottom, 34)
                    }
                }
                .srPoster(0)
                VStack(alignment: .leading, spacing: 0) {
                    if waiting { HealthWaiting() }
                    ForEach(stops.night) { figure($0) }
                    HealthHeartStop(companion: companion, paired: (companionPaired ?? companion.paired) || Self.demo,
                                    timeline: heart.timeline, failed: heart.failed)
                    ForEach(stops.day) { figure($0) }
                }
                .srPoster(1, room: 14, foot: 8)
                VStack(alignment: .leading, spacing: 0) {
                    if owner { ways((stops.night + stops.day).map(\.kind)) }
                    family
                }
                .srPoster(2)
            }
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .srLine([SR.Hue.move.onPage])
        }
    }

    private func lead(_ sentence: LineSentence, waiting: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SRLead(sentence: sentence, identifier: "health-sentence")
                .redacted(reason: waiting ? .placeholder : [])
            if store.unavailable && store.summary == nil && access.current.owner {
                Button("Try again", action: reload)
                    .srButton()
                    .accessibilityIdentifier("health-retry")
            }
        }
        // Three lines, whichever way today reads: the rings do not move when
        // the figures land.
        .frame(maxWidth: .infinity, minHeight: leadHeight, alignment: .topLeading)
        .padding(.horizontal, SRLine.trailing)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    /// One figure, opening the page about it.
    private func figure(_ stop: HomeBody.Stop) -> some View {
        Button {
            SRHaptic.tap()
            open(stop.kind)
        } label: {
            SRStopRow(stop: roomy(stop.drawn))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(stop.spoken)
        .accessibilityIdentifier(Self.identifier(stop.kind))
    }

    /// Room to say that the Watch and the strap disagree as well.
    private func roomy(_ stop: SRStop) -> SRStop {
        var stop = stop
        stop.detailLines = 3
        return stop
    }

    /// The pages further in than the figures.
    @ViewBuilder
    private func ways(_ passed: [HomeBody.Stop.Kind]) -> some View {
        SRLineHeading(text: "Further in")
        ForEach(HealthLine.doors(behind, stops: passed)) { door in
            Button {
                SRHaptic.tap()
                router.push(Self.route(door.kind), on: .health)
            } label: {
                HealthDoorStop(door: door)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(door.spoken)
            .accessibilityIdentifier(Self.identifier(door.kind))
        }
    }

    @ViewBuilder
    private var family: some View {
        if !companion.family.isEmpty {
            SRLineHeading(text: "The family, where they chose to share it")
            ForEach(companion.family) { HealthFamilyStop(member: $0, faces: FamilyFaces()) }
        }
    }

    // MARK: - What it knows

    private var facts: HealthLine.Facts {
        var f = HealthLine.Facts()
        f.body.rings = HomeFacts.rings(rings.rings)
        f.body.steps = HomeFacts.steps()
        f.body.stepDays = stepDays
        guard access.current.owner else { return f }
        f.silent = store.unavailable && store.summary == nil
        guard let summary = store.summary else { return f }
        f.mock = summary.isMock
        f.readiness = summary.readiness.map { .init(score: $0.score, label: $0.label, recommendation: $0.recommendation) }
        HomeFacts.add(summary, week: activities, to: &f.body)
        return f
    }

    /// "SpO₂ apart", when the Watch and the strap read last night differently.
    private var apart: String? {
        guard let vitals = hub.current?.vitals, vitals.rows.contains(where: { $0.disagree != nil }) else { return nil }
        return vitals.headline
    }

    private var behind: HealthLine.Behind {
        var b = HealthLine.Behind(noticed: noticed.notes.filter(feedback.isShowing).count)
        if let track = coach.value?.brief.verdict.track {
            b.aim = track.goal
            b.aimed = track.word
        }
        guard let hub = hub.current else { return b }
        b.tripped = hub.tripwires.filter { $0.tripped && !InsightsWords.welcome($0.key) }.map(\.signal)
        b.close = hub.tripwires.filter(\.close).map(\.signal)
        b.watching = !hub.tripwires.isEmpty
        if let segments = hub.segments {
            b.compared = true
            b.nearest = segments.gettable.first?.name
            b.improving = segments.improving
            b.slipping = segments.slipping
        }
        return b
    }

    private var updated: String? {
        guard access.current.owner, let summary = store.summary else { return nil }
        let ago = shortAgo(summary.generatedAt)
        return ago.isEmpty ? nil : "Updated \(ago) ago"
    }

    /// The bars behind today's steps and behind the week's distance.
    private func loadDays() async {
        stepDays = await LiveSteps.before(days: 6)
        await activities.load()
    }

    /// Taken out again after long enough for a night to have come in: this page
    /// and the ones pushed over it draw from these two.
    private func wake() {
        guard let made = store.summary.flatMap({ isoDate($0.generatedAt) }), Date().timeIntervalSince(made) > 300 else { return }
        Task {
            await store.load()
            await hub.load()
        }
    }

    /// See `ThreadListScreen.startThread` — a closure that is only a `Task`
    /// infers `Task<(), Never>` as its return type, and coercing that into an
    /// action tuple crashes the type checker.
    private func reload() {
        Task { await store.load(fresh: true) }
    }

    // MARK: - Where a stop goes

    private func open(_ kind: HomeBody.Stop.Kind) {
        switch kind {
        case .sleep: router.push(HealthRoute.sleep, on: .health)
        case .week: router.push(HealthRoute.activities, on: .health)
        // On this stack, so Back comes back here. Without the family's boards
        // there is the site's own page about them, or Home's.
        case .steps:
            if access.familyBoards { router.push(FamilyPage.steps, on: .health) }
            else if AccessStore.ownerSite { router.push(HealthRoute.measure("steps"), on: .health) }
            else { router.openFamilyPage(.steps) }
        case .recovery: open("recovery")
        case .hrv: open("hrv")
        case .heart: open("rhr")
        case .rings: break
        }
    }

    private func open(_ key: String) {
        guard let figure = store.summary?.figures.first(where: { $0.key == key }) else { return }
        router.push(figure, on: .health)
    }

    private static func route(_ kind: HealthLine.Door.Kind) -> HealthRoute {
        switch kind {
        case .goals: return .goals
        case .sleep: return .sleep
        case .activities: return .activities
        case .insights: return .insights
        case .routes: return .routes
        case .segments: return .segments
        }
    }

    /// A page is known by one name, whichever stop is the way in to it today.
    private static func identifier(_ kind: HealthLine.Door.Kind) -> String {
        kind == .activities ? "health-all-activities" : "health-\(kind.rawValue)"
    }

    private static func identifier(_ kind: HomeBody.Stop.Kind) -> String {
        switch kind {
        case .sleep: return identifier(HealthLine.Door.Kind.sleep)
        case .week: return identifier(HealthLine.Door.Kind.activities)
        default: return "health-figure-\(kind.rawValue)"
        }
    }

    /// Demo mode: the review demo, or `-SRDemo`.
    static var demo: Bool { SRDemo.isOn }

    /// A HealthKit-ish kind ("heart_rate_variability") as a reader-facing
    /// label ("Heart rate variability"). Kinds are catalogued with their
    /// groups, not with a display name of their own, so this is the display
    /// name — derived, not looked up.
    static func label(for kind: String) -> String {
        kind.replacingOccurrences(of: "_", with: " ").capitalizedFirst
    }
}

fileprivate extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension HealthFigure {
    /// The value and the unit apart, for a tile that sets them in two faces.
    /// Percent stays attached — "62 %" reads as two things.
    var inkValue: (value: String, unit: String?) {
        guard measured else { return ("—", nil) }
        switch unit {
        case "%": return ("\(display)%", nil)
        case "h", "": return (display, nil)
        default: return (display, unit)
        }
    }
}

/// A figure opened from Home, by the figure: its page is the measure's own.
struct HealthFigureRef: Hashable {
    let today: HealthFigure
}
