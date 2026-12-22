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
    @Published private(set) var payload: TodayPayload?
    @Published private(set) var loading = false
    @Published var message: String?

    private let client = SiteClient.shared

    func load(fresh: Bool = false) async {
        guard AccessStore.ownerSite, !loading else { return }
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
    @StateObject private var store = TodayStore()
    /// Today's Move, Exercise and Stand, live from Apple Health on this phone.
    @StateObject private var rings = ActivityRingsStore()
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
    @StateObject private var flowAttention = FlowAttentionStore()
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
                             open: open)
            }
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .srGround(.warm)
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
        defer { settled = true }
        if access.current.owner && site.paired { await flowAttention.load() }
        guard access.familyBoards else { return }
        await FamilyStepsStore.shared.load()
        await FamilyTasksStore.shared.load()
        await FamilyMessagesStore.shared.load()
        // Every read of it also reschedules this phone's leave-by reminders.
        await FamilyForecastStore.shared.load()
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
        case .calm: break
        }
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
