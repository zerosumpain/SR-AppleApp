import SwiftUI
import Combine

// MARK: - What one request answers with

struct TodayHealth: Decodable {
    let isMock: Bool
    let strap: String
    let readiness: HealthReadiness?
    let figures: [HealthFigure]
    let generatedAt: String
}

struct TodayAlerts: Decodable {
    let pending: Int
    let unread: Int
    let latest: [Latest]

    struct Latest: Decodable, Identifiable, Hashable {
        let id: String
        let category: String
        let title: String
        let severity: String
        let createdAt: String
    }
}

extension TodayAlerts {
    /// What the Today card lists: the newest few that have not been cleared.
    ///
    /// The inbox the app already holds is preferred — it is 25 deep, so a
    /// cleared row makes room for the next one down instead of leaving the card
    /// short. Today's own three are the fallback for the first paint, before
    /// the inbox has answered.
    static func rows(
        recent: [SiteAlert],
        latest: [Latest],
        cleared: Set<String>,
        limit: Int = 3
    ) -> [Latest] {
        let source = recent.isEmpty
            ? latest
            : recent.map {
                Latest(id: $0.id, category: $0.category, title: $0.title, severity: $0.severity, createdAt: $0.createdAt)
            }
        return Array(source.filter { !cleared.contains($0.id) }.prefix(limit))
    }
}

struct TodayNews: Decodable {
    let updatedAt: String?
    let unseen: Int
    let stories: [Story]

    struct Story: Decodable, Identifiable, Hashable {
        let key: String
        let title: String
        let sourceLabel: String
        let url: String?
        let heat: Double?

        var id: String { key }
    }
}

struct TodayThread: Decodable, Hashable {
    let id: String
    let title: String?
    let updatedAt: String
}

struct TodayPayload: Decodable {
    let generatedAt: String
    let health: TodayHealth?
    let alerts: TodayAlerts?
    let news: TodayNews?
    let lastThread: TodayThread?
    /// Site connections needing the owner. Absent on a server older than the
    /// connection monitor, which decodes as nil and means nothing to show.
    let connections: TodayConnections?
    /// The daydream loop's latest notes. Absent on a server older than the
    /// loop — the synthesised decoder reads a missing key as nil, and
    /// `DaydreamFeed` never throws, so a malformed block costs only the card.
    let daydream: DaydreamFeed?

}

/// The first screen's data, in one request.
///
/// Four calls would be the tidy decomposition and the wrong one — this is the
/// screen the app opens on, over whatever the phone happens to be connected to,
/// and four round trips is four chances to show a spinner. The server settles
/// them in parallel and degrades each card on its own.
@MainActor
final class TodayStore: ObservableObject {
    /// Home's, which Chat opens on the day from too.
    static let shared = TodayStore()

    @Published private(set) var payload: TodayPayload?
    @Published private(set) var loading = false
    @Published var message: String?

    private let client = SiteClient.shared
    private let reading = SharedRead()

    func load(fresh: Bool = false) async {
        guard AccessStore.ownerSite else { return }
        await reading.join(again: fresh) { await self.read(fresh: fresh) }
    }

    private func read(fresh: Bool) async {
        loading = true
        defer { loading = false }
        do {
            // Annotated: assigning into the optional would infer `TodayPayload?`
            // as the decoded type. See HealthStore for the same note.
            let fetched: TodayPayload = try await client.send(
                "api/native/today\(fresh ? "?fresh=1" : "")"
            )
            payload = fetched
            message = nil
        } catch SiteError.unpaired {
            payload = nil
        } catch {
            message = error.localizedDescription
        }
    }
}

/// Home (the `today` tab).
///
/// One line through the day (John, 2026-12-22: "a much cleaner, pretty landing
/// page with only key facts; less modular, more integrated connected"): a
/// sentence about you, the family round the house, and one line that leaves
/// the house and runs down through the few things that need you. No tiles, no
/// arranging: a feature with nothing to say is not here, and is one tap away
/// in the tray or More. `HomeLinePage` draws it; `HomeLine` decides it.
///
/// This file is what feeds it: the loads and when they repeat, the bar's bat
/// phone and bell, the alert sheet, and where each stop goes.
///
/// What it kept from the tiles that were here (Prism, 2026-10-18): one request
/// for the owner's figures (`/api/native/today`), nothing under the sentence
/// moving as data lands, and nothing animating while the page is idle.
struct TodayScreen: View {
    /// Held, not observed: it publishes on every upload and status line, and
    /// each one redrew all of Today. The one value drawn from it is mirrored
    /// in `companionPaired`.
    let companion: Companion
    @State private var companionPaired: Bool?
    /// When Today last re-read past the site's cache after an upload.
    @State private var freshAfterUpload = Date.distantPast
    @ObservedObject var alerts: AlertStore
    @ObservedObject var site: SitePairingModel
    @ObservedObject var family: FamilyStore
    @ObservedObject private var store = TodayStore.shared
    /// Today's Move, Exercise and Stand, live from Apple Health on this phone.
    @ObservedObject private var rings = ActivityRingsStore.shared
    /// What the line's tail draws and nothing above it needs: the figures with
    /// their last fortnight, the week's activities, and past days' steps.
    @ObservedObject private var figures = HealthStore.shared
    @ObservedObject private var activities = ActivitiesStore.shared
    @State private var stepDays: [Double] = []
    private var daydream: DaydreamStore { DaydreamStore.shared }
    /// What this person may use. The owner's cards (the site's figures,
    /// alerts, workflows, what the loop noticed) are not drawn for anybody
    /// else — their endpoints would only refuse a member.
    @ObservedObject private var access = AccessStore.shared
    @EnvironmentObject private var router: Router
    @EnvironmentObject private var connections: ConnectionsStore
    @Environment(\.scenePhase) private var scenePhase
    /// The alert tapped on the card, read in full in a sheet.
    @State private var opened: SiteAlert?
    /// Urgent alerts waved off the page this session. Dismissing also marks
    /// the alert read, so this only bridges the moment before the inbox agrees.
    @State private var waved: Set<String> = []
    /// Today is the tab in front — the bell only rings while it is.
    @State private var onScreen = false
    /// What Home may bring up — Settings → Home. The stored layout is the
    /// tiles' own, so what somebody had taken off Home stays off it.
    @AppStorage(HomeLayout.key) private var homeLayout = ""
    /// The owner's workflows, for the ones that are failing.
    @ObservedObject private var flowAttention = FlowAttentionStore.shared
    /// The boards have all answered (or refused) once.
    @State private var settled = false

    /// How often the numbers are re-read while Today is on screen. Readiness
    /// and recovery move when a sync lands on the site; five minutes is often
    /// enough to catch that and rare enough to cost nothing.
    static let refreshInterval: Duration = .seconds(300)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                connect
                    .srAbovePosters()
                HomeLinePage(health: store.payload?.health, rings: rings.rings, news: store.payload?.news,
                             family: family, flows: flowAttention, hasFamily: access.allows(.family),
                             hasReport: access.current.owner && site.paired, settled: settled,
                             live: onScreen && scenePhase == .active, shows: { shows($0) }, urgent: urgent,
                             openUrgent: { alert in
                                 SRHaptic.tap()
                                 opened = alert
                                 Task { await alerts.markRead(alert.id) }
                             },
                             dismissUrgent: { alert in
                                 SRHaptic.select()
                                 withAnimation(.snappy) { _ = waved.insert(alert.id) }
                                 Task { await alerts.markRead(alert.id) }
                             },
                             openFamily: { router.show(.family) },
                             openPerson: { subject in
                                 router.show(.family)
                                 router.push(FamilyPersonRoute(subject: subject), on: .family)
                             },
                             open: open, tail: tail, openBody: openBody)
            }
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .srGround(.warm, page: .home)
        .navigationTitle("Home")
        // Trips push onto Today's own stack: no tab of their own.
        .tripDestinations()
        // Inline, and the title itself is replaced by the `sr.` mark. There is
        // no headline on the page either: see `SRPageHeader` for why a large
        // title is not an option on this OS with a custom face, and the body
        // above for why the page does not need one.
        .navigationBarTitleDisplayMode(.inline)
        .srRefreshable {
            rings.start()
            await family.load()
            await loadFamilyBoards()
            await store.load(fresh: true)
            daydream.seed(store.payload?.daydream)
            await loadTail(fresh: true)
            await alerts.refresh()
            await connections.refresh()
            if companion.paired { await companion.sync() }
            if access.current.owner || access.current.family { await TripStore.shared.refresh() }
        }
        .srTabBar()
        .toolbar {
            // Where every other place has the house. Home is where that goes,
            // so its corner has the one thing that must always be in reach.
            if access.familyBoards {
                ToolbarItem(placement: .topBarLeading) { BatPhoneButton(size: .bar) }
            }
            // The bell is the site's inbox, which is the owner's.
            if access.current.owner {
                ToolbarItem(placement: .topBarTrailing) {
                    TodayBell(unread: alerts.unread, active: onScreen && scenePhase == .active) {
                        SRHaptic.tap()
                        router.openAlerts()
                    }
                }
            }
            // Settings are in the hub (⊞), for everyone.
        }
        // Not in the background. A `.task` outlives the app leaving the front,
        // and with Always location the process can live all day: this loop
        // kept reading Today, the household and the family boards every five
        // minutes with nobody looking. Restarted, with a fresh read, when the
        // app comes back; `.inactive` (Control Center, a banner) keeps it.
        .task(id: scenePhase != .background) {
            guard scenePhase != .background else { return }
            // The Watch's health figures and Today's first alerts come from
            // this store's payload — no second request.
            WatchBridge.shared.attach(today: store)
            HealthWidgetBridge.shared.attach(today: store, rings: rings)
            rings.start()
            // Not awaited before Today's own request: the family is a glance, and
            // the first paint must not wait on a second server.
            Task { await family.load() }
            Task { await loadFamilyBoards() }
            Task { await loadTrips() }
            await store.load()
            daydream.seed(store.payload?.daydream)
            await connections.reconcile(with: store.payload?.connections)
            await loadTail()
            // Then keep the day's numbers moving for as long as Today is on
            // screen. The task is cancelled when the tab goes away and starts
            // again, with a fresh read, when it comes back.
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.refreshInterval)
                guard !Task.isCancelled else { break }
                rings.start()
                await store.load()
                daydream.seed(store.payload?.daydream)
                await family.load()
                await loadFamilyBoards()
                await loadTail()
            }
        }
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onChange(of: scenePhase) { _, phase in
            // The ring's live query delivered every Watch sample all day in
            // the background; the task starts it again on the way back.
            if phase == .background { rings.stop() }
            guard phase == .active else { return }
            // A planner job left running in the background: pick it up. The
            // re-reads come from the task above, restarted on the way back.
            TripJobs.shared.resume()
        }
        // The companion just put new health data on the site: re-read, past
        // the site's cache, so recovery and readiness reflect it.
        //
        // Health uploads only: location points upload every thirty seconds
        // while moving, and re-reading the whole day past the cache on each
        // one kept the radio busy for nothing. And at most once in five
        // minutes, for a backfill that lands batch after batch.
        .onReceive(companion.$lastHealthUpload.removeDuplicates().dropFirst()) { _ in
            guard onScreen, scenePhase == .active, Date().timeIntervalSince(freshAfterUpload) > 300 else { return }
            freshAfterUpload = Date()
            Task { await store.load(fresh: true) }
        }
        .onReceive(companion.$paired.removeDuplicates()) { companionPaired = $0 }
        .overlay(alignment: .bottom) {
            if let message = store.message { SRBanner(text: message, tone: SR.error) }
        }
        .sheet(item: $opened) { alert in
            NavigationStack {
                AlertDetailScreen(alert: alert, alerts: alerts) {
                    withAnimation(.snappy) { alerts.clearFromToday([alert.id]) }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { opened = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var urgent: SiteAlert? {
        access.current.owner ? TodayAlerts.urgent(in: alerts.forToday, dismissed: waved) : nil
    }

    /// Whether a fact may be on Home: this person has the feature, and has not
    /// switched it off in Settings → Home.
    private func shows(_ source: HomeInsight.Source) -> Bool {
        guard let kind = HomeTileKind.home(for: source) else { return true }
        return HomeTileKind.available(access: access.current, sitePaired: site.paired).contains(kind)
            // Somebody off their usual pattern is a warning, not a choice.
            && (source == .watch || HomeLayout.decode(homeLayout).shows(kind))
    }

    /// Above everything until this phone is connected.
    @ViewBuilder
    private var connect: some View {
        Group {
            if access.current.owner && !site.paired {
                // The owner's QR. A member's phone pairs itself, and a
                // member with neither chat nor news has nothing to pair.
                connectCard
            } else if !(companionPaired ?? companion.paired) && !access.current.owner {
                // Nobody knows who this is yet: the companion is where that
                // answer comes from.
                companionCard
            }
        }
        .padding(.horizontal, SR.gutter)
        .padding(.bottom, 12)
    }

    /// The boards the line is drawn from. Read whatever Settings → Home says:
    /// the widgets, the Watch and More's doors are fed by the same reads.
    private func loadFamilyBoards() async {
        await HomeFacts.loadBoards()
        settled = true
    }

    // MARK: - The tail

    /// The foot of the line, after everything above it: it is below the fold.
    private func loadTail(fresh: Bool = false) async {
        stepDays = await LiveSteps.before(days: 6)
        guard AccessStore.ownerSite else { return }
        await figures.load(fresh: fresh)
        await activities.load()
    }

    private var tail: HomeBody.Facts {
        var f = HomeBody.Facts(stepDays: stepDays)
        // The owner's own: nobody else's phone is sent them, and the owner
        // looking at the app as somebody else must not see them there.
        guard AccessStore.ownerSite, let summary = figures.summary, !summary.isMock else { return f }
        HomeFacts.add(summary, week: activities, to: &f)
        return f
    }

    /// Trips: refreshed on a foreground when online (every bundle on its
    /// ETag, so an unchanged trip costs a 304), and the running day's Lock
    /// Screen card and geofences brought up to date.
    private func loadTrips() async {
        guard site.paired && (access.current.owner || access.current.family) else { return }
        await TripStore.shared.refreshIfStale()
        TripLive.shared.refresh()
        TripArrivals.shared.refresh()
        TripOffPlan.shared.refresh()
    }

    // MARK: - Cards

    /// Before the companion is paired the app cannot know who is holding it,
    /// so it offers only the pairing every person needs.
    private var companionCard: some View {
        SRCard(accented: true) {
            VStack(alignment: .leading, spacing: 12) {
                SRSectionLabel(text: "Not connected", prominent: true)
                Text("Connect this iPhone")
                    .font(SR.Text.display())
                    .foregroundStyle(SR.ink)
                Text("Pair with your own code from strangeramblings.com/welcome. One code connects health, location, chat and news, as you.")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { SRHaptic.tap(); router.openSettings(.connections) } label: {
                    SRButtonLabel(title: "Connect", icon: "qrcode.viewfinder", fill: true)
                }
                .srButton(.prominent)
                .controlSize(.large)
                .accessibilityLabel("CONNECT")
                .padding(.top, 4)
            }
        }
    }

    private var connectCard: some View {
        SRCard(accented: true) {
            VStack(alignment: .leading, spacing: 12) {
                SRSectionLabel(text: "Not connected", prominent: true)
                Text("Connect this iPhone")
                    .font(SR.Text.display())
                    .foregroundStyle(SR.ink)
                Text("Pair with your code from strangeramblings.com/welcome to read your threads, the news desk and your health figures here.")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { SRHaptic.tap(); router.openSettings(.connections) } label: {
                    SRButtonLabel(title: "Connect", icon: "qrcode.viewfinder", fill: true)
                }
                .srButton(.prominent)
                .controlSize(.large)
                .accessibilityLabel("CONNECT")
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Where a stop goes

    /// The place it came from, as near the thing itself as the app goes.
    private func open(_ stop: HomeStop) {
        guard let source = stop.source else {
            router.openMorningReport()
            return
        }
        switch source {
        case .watch, .moves, .diary: router.show(.family)
        case .trip, .weather: openTrip()
        case .tasks, .rewards: router.openFamilyPage(.tasks)
        case .steps, .lead: router.openFamilyPage(.steps)
        case .messages, .mentions: router.openFamilyPage(.messages)
        case .readiness, .sleep, .vitals, .rings: router.show(.health)
        case .flows: router.show(.flows)
        case .games, .turn: router.show(.games)
        case .daydream: router.openDaydream()
        case .news: router.show(.news)
        case .waiting: router.openWaiting()
        case .research: router.openResearch(ResearchLink(runId: ResearchNewStore.shared.new.flatMap { ResearchWords.homeLine($0)?.runId }))
        case .calm: break
        }
    }

    /// A stop on the tail opens the page about it, not the tab it is under.
    private func openBody(_ stop: HomeBody.Stop) {
        switch stop.kind {
        case .sleep: openHealth(HealthRoute.sleep)
        case .week: openHealth(HealthRoute.activities)
        case .recovery: openFigure("recovery")
        case .hrv: openFigure("hrv")
        case .heart: openFigure("rhr")
        case .rings: router.show(.health)
        case .steps: router.openFamilyPage(.steps)
        }
    }

    private func openHealth(_ route: HealthRoute) {
        router.show(.health)
        guard access.allows(.health) else { return }
        router.push(route, on: .health)
    }

    private func openFigure(_ key: String) {
        guard let figure = figures.summary?.figures.first(where: { $0.key == key }) ?? store.payload?.health?.figures.first(where: { $0.key == key })
        else { return router.show(.health) }
        router.openHealthFigure(figure)
    }

    /// The day running now; else the next trip, at the first question it is
    /// waiting on; else the list.
    private func openTrip() {
        let trips = TripStore.shared
        if let running = trips.running() {
            router.openTrips(day: TripDayRef(tripId: running.bundle.trip.id, date: running.date))
        } else if let next = trips.upcoming(), let question = HomeTripWords.openQuestions(trips.bundles[next.id]).first {
            router.openTrip(TripLink(tripId: next.id, date: nil, questionId: question.id))
        } else {
            router.openTrips()
        }
    }
}
