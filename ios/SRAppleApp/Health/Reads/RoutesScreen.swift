import CoreLocation
import SwiftUI

// Somewhere to go next: the routes saved, the ones already waymarked nearby,
// and the maps kept on this iPhone for following one with no signal. The head
// of the page is how far each of them is. Planning a new one is
// `PlanRouteScreen.swift`, and one of them is `PlannedRouteScreen.swift`.

// MARK: - Saved

/// `GET api/native/health/routes`, and the outings to put them beside, which
/// may fail on their own.
struct RoutesScreen: View {
    @StateObject private var store = RoutesStore()
    @StateObject private var past = ReadStore<ActivitiesPage>(ReadPath.past)
    @ObservedObject private var queue = RecordingQueue.shared
    @ObservedObject private var offline = OfflineMaps.shared
    @EnvironmentObject private var router: Router
    /// See `ActivityDetailScreen.waited`.
    @State private var waited = false
    @State private var whole = false

    private static let few = 12
    private let hue = SR.Hue.trips

    var body: some View {
        ReadPage(title: "Routes", ramp: [hue.onPage], identifier: "routes", refresh: { await load() }) {
            if refused {
                unanswered
                further.srPoster(2, foot: 8)
            } else if !store.rows.isEmpty || store.state == .loaded, past.settled || waited {
                saved(RouteBeside(past.value).log)
                further.srPoster(2, foot: 8)
            } else {
                // With hardly any signal this is a long wait, and it is when the
                // maps on this iPhone are wanted.
                ReadWaiting(state: .loading, what: "Your routes", retry: again) { RouteAnswers { plan(first: true) } }
                    .srPoster(0, foot: 8)
                further.srPoster(2, foot: 8)
            }
        }
        .task {
            async let own: Void = load()
            async let patience: Void = wait()
            _ = await (own, patience)
        }
    }

    /// The list did not come, and there is none on the page from before.
    private var refused: Bool {
        switch store.state {
        case .idle, .loading, .loaded: return false
        case .unavailable, .missing, .failed: return store.rows.isEmpty
        }
    }

    private func load() async {
        async let own: Void = store.load()
        async let others: Void = past.load()
        _ = await (own, others)
        await queue.flush()
    }

    private func wait() async {
        try? await Task.sleep(for: .seconds(0.9))
        waited = true
    }

    private func again() {
        Task { await load() }
    }

    // MARK: How far each of them is

    @ViewBuilder
    private func saved(_ log: RouteLine.Log) -> some View {
        let rows = store.rows, full = !rows.isEmpty || waiting != nil
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: RouteLine.saved(rows.map { $0.measured }, offline: rows.filter { works($0.id) }.count), identifier: "routes-sentence")
            RouteAnswers { plan(first: true) }
            head(rows)
        }
        .srPoster(0)
        VStack(alignment: .leading, spacing: 0) {
            uploads
            if !rows.isEmpty { SRLineHeading(text: "Saved, newest first") }
            ForEach(Array((whole ? rows : Array(rows.prefix(Self.few))).enumerated()), id: \.element.id) { index, row in
                stop(row, place: index + 1, log)
            }
            ReadMore(open: $whole, shown: Self.few, of: rows.count, identifier: "routes-all")
        }
        .srPoster(1, room: full ? 10 : 0, foot: full ? 8 : 0)
    }

    @ViewBuilder
    private func head(_ rows: [PlannedRouteSummary]) -> some View {
        let metres: [Double?] = rows.map { $0.distanceM }
        let spread = RouteSpread(metres)
        if spread.drawable {
            RouteSpreadHead(spread: spread, sports: rows.map { $0.sport }, ramp: [hue.onPage],
                            aloud: RouteLine.aloud(zip(rows, metres).map { (name: $0.0.name, metres: $0.1) }), identifier: "routes-picture")
        }
    }

    /// The page's one accent, or a quieter one beside it.
    private func plan(first: Bool) -> some View {
        Button {
            SRHaptic.tap()
            router.push(HealthRoute.planRoute, on: .health)
        } label: {
            SRAnswer(title: "Plan a route", icon: "point.topleft.down.to.point.bottomright.curvepath",
                     ink: first ? SR.paper : SR.ink, fill: first ? SR.accent : SR.surface)
        }
        .buttonStyle(SRPressStyle())
        .accessibilityIdentifier("routes-plan")
    }

    // MARK: Each of them

    private func stop(_ row: PlannedRouteSummary, place: Int, _ log: RouteLine.Log) -> some View {
        let hue = Sport.hue(row.sport), figure = RouteLine.far(row.distanceM)
        let detail = RouteLine.row(row.measured, log, published: row.source == "imported", offline: works(row.id))
        return Button {
            SRHaptic.tap()
            router.push(RouteRef(id: row.id, name: row.name), on: .health)
        } label: {
            SRStopRow(stop: SRStop(mark: .number(place, hue), title: row.name, detail: detail, figure: figure,
                                   titleLines: 2, detailLines: 4, tint: hue.onPage))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) { delete(row.id) } label: { Label("Delete", systemImage: "trash") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReadWords.spoken(row.name, figure, detail))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Delete") { delete(row.id) }
        .accessibilityIdentifier("saved-route-\(row.id)")
    }

    private func delete(_ id: String) {
        Task { await store.delete(id) }
    }

    /// Its map is on the phone, all of it, so it can be followed with no signal.
    private func works(_ id: String) -> Bool { offline.saved.contains { $0.routeId == id && $0.complete } }

    private var waiting: (title: String, detail: String)? { RouteLine.waiting(queue.pending.count, why: queue.lastError) }

    @ViewBuilder
    private var uploads: some View {
        if let waiting {
            SRStopRow(stop: SRStop(mark: .symbol("icloud.and.arrow.up", hue), title: waiting.title, detail: waiting.detail,
                                   titleLines: 2, detailLines: 4, tint: hue.onPage))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("routes-waiting")
        }
    }

    // MARK: When they do not come

    /// The ones with their maps on this iPhone need nothing from the site.
    @ViewBuilder
    private var unanswered: some View {
        let kept = offline.saved.filter { $0.complete && !RouteLine.isTripDay($0.routeId) }, full = !kept.isEmpty || waiting != nil
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: RouteLine.unanswered(offline: kept.count), identifier: "routes-sentence")
            RouteAnswers {
                Button {
                    SRHaptic.tap()
                    again()
                } label: {
                    SRAnswer(title: "Try again", icon: "arrow.counterclockwise", ink: SR.paper, fill: SR.accent)
                }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("read-retry")
                plan(first: false)
            }
        }
        .srPoster(0)
        VStack(alignment: .leading, spacing: 0) {
            uploads
            if !kept.isEmpty { SRLineHeading(text: "With maps on this iPhone") }
            ForEach(kept) { map in
                ReadDoor(title: map.name, detail: "Works with no signal", symbol: "map.fill", hue: hue, identifier: "saved-route-\(map.routeId)") {
                    router.push(RouteRef(id: map.routeId, name: map.name), on: .health)
                }
            }
        }
        .srPoster(1, room: full ? 10 : 0, foot: full ? 8 : 0)
    }

    // MARK: Further in

    private var further: some View {
        VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "Further in")
            ReadDoor(title: "Published routes nearby", detail: "Already waymarked, within 15 km of you", symbol: "signpost.right.and.left", hue: hue,
                     identifier: "routes-nearby") {
                router.push(HealthRoute.nearbyRoutes, on: .health)
            }
            if !offline.saved.isEmpty {
                ReadDoor(title: "Offline maps", detail: "What is kept on this iPhone, taking \(RouteSize.words(offline.totalBytes))", symbol: "arrow.down.circle", hue: hue,
                         figure: "\(offline.saved.count)", identifier: "routes-offline") {
                    router.push(HealthRoute.offlineMaps, on: .health)
                }
            }
        }
    }
}

/// "4.2 MB"
enum RouteSize {
    static func words(_ bytes: UInt64) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
}

// MARK: - Published nearby

/// `GET api/native/health/routes/discover`: what OpenStreetMap has waymarked
/// near here, for one sport at a time.
struct NearbyRoutesScreen: View {
    @EnvironmentObject private var router: Router
    @StateObject private var store = NearbyRoutesStore()
    @StateObject private var past = ReadStore<ActivitiesPage>(ReadPath.past)
    @State private var search = Search()
    /// The one whose answer is on the page, which coming back to it need not
    /// ask for again.
    @State private var found: Search?
    @State private var here: CLLocationCoordinate2D?
    /// This iPhone was asked where it is, and could not say.
    @State private var lost = false
    /// One of them, once it is among your own.
    @State private var saved: RouteRef?

    /// Asked again whenever any of it changes, and the last one is given up.
    private struct Search: Equatable {
        var sport = RouteSport.walk
        var tries = 0
    }

    private let hue = SR.Hue.trips

    var body: some View {
        let log = RouteBeside(past.value).log
        ReadPage(title: "Published routes", ramp: [hue.onPage], identifier: "nearby", refresh: { await look() }) {
            VStack(alignment: .leading, spacing: 0) {
                SRChipStrip(chips: RouteSport.chips, selected: search.sport.rawValue, identifier: "nearby-sport") { chip in
                    if let sport = RouteSport(rawValue: chip.id) { search.sport = sport }
                }
                answer
            }
            .srPoster(0)
            if store.state == .loaded, !lost, !store.rows.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SRLineHeading(text: "From OpenStreetMap")
                    ForEach(Array(store.rows.enumerated()), id: \.element.osmId) { index, route in stop(route, place: index + 1, log) }
                    ReadSays(text: "Tap one to save it to your routes.", identifier: "nearby-how")
                }
                .srPoster(1, room: 10, foot: 8)
            }
        }
        .alert("Published routes", isPresented: Binding(
            get: { store.error != nil },
            set: { if !$0 { store.error = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.error ?? "")
        }
        .task(id: search) { if found != search { await look() } }
        .task { await past.load() }
        .readThen($saved) { router.push($0, on: .health) }
    }

    private func look() async {
        // Nothing is, until this has an answer: going back to the sport before
        // must ask for that one again.
        found = nil
        if here == nil {
            lost = false
            let fix = await OneFix.current()
            guard !Task.isCancelled else { return }
            here = fix
        }
        guard let here else {
            lost = true
            return
        }
        let asked = search
        if await store.load(near: here, sport: asked.sport) { found = asked }
    }

    private func again() { search.tries += 1 }

    /// Why they did not come. It is OpenStreetMap that is not answering as a
    /// rule, and not Health, and the site says which.
    private var refusal: TrailLoad {
        switch store.state {
        case .unavailable(let why), .failed(let why): return .failed(RouteLine.refused(why))
        default: return store.state
        }
    }

    @ViewBuilder
    private var answer: some View {
        let sport = search.sport.rawValue
        if lost {
            ReadTop(sentence: RouteLine.lost, identifier: "nearby-sentence")
            RouteAnswers {
                Button {
                    SRHaptic.tap()
                    again()
                } label: {
                    SRAnswer(title: "Try again", icon: "location.fill", ink: SR.paper, fill: SR.accent)
                }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("read-retry")
            }
        } else if store.state == .loaded {
            ReadTop(sentence: RouteLine.near(store.rows.map { $0.distanceKm }, sport: sport), identifier: "nearby-sentence")
            picture(store.rows, sport: sport)
        } else if store.state == .idle || store.state == .loading {
            ReadTop(sentence: RouteLine.looking(sport), identifier: "nearby-sentence")
            RouteAnswers { ProgressView().tint(SR.inkMuted).frame(minHeight: SR.tapTarget) }
        } else {
            ReadWaiting(state: refusal, what: "Published routes", retry: again)
        }
    }

    @ViewBuilder
    private func picture(_ rows: [DiscoveredRoute], sport: String) -> some View {
        let metres: [Double?] = rows.map { route in route.distanceKm.map { $0 * 1000 } }
        let spread = RouteSpread(metres)
        if spread.drawable {
            RouteSpreadHead(spread: spread, sports: rows.map { _ in sport }, ramp: [hue.onPage],
                            aloud: RouteLine.aloud(zip(rows, metres).map { (name: $0.0.name, metres: $0.1) }), identifier: "nearby-picture")
        }
    }

    // MARK: Each of them

    private func stop(_ route: DiscoveredRoute, place: Int, _ log: RouteLine.Log) -> some View {
        let sport = search.sport.rawValue, hue = Sport.hue(sport), busy = store.saving == route.osmId
        let detail = busy ? "Saving it to your routes" : RouteLine.published(km: route.distanceKm, sport: sport, ref: route.ref, by: route.operator, log)
        return ReadTap(open: store.saving == nil ? { save(route) } : nil) {
            SRStopRow(stop: SRStop(mark: .number(place, hue), title: route.name, detail: detail, figure: route.distanceKm.map { ReadWords.figure($0, .km) },
                                   titleLines: 2, detailLines: 4, tint: hue.onPage))
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Saves it to your routes")
        .accessibilityIdentifier("nearby-\(route.osmId)")
    }

    private func save(_ route: DiscoveredRoute) {
        let sport = search.sport
        Task { saved = await store.save(route, sport: sport) }
    }
}

// MARK: - Maps kept on the phone

/// Every map kept on this iPhone, and what each takes.
struct OfflineMapsScreen: View {
    @ObservedObject private var maps = OfflineMaps.shared
    @EnvironmentObject private var router: Router
    @Environment(\.dynamicTypeSize) private var typeSize

    private let hue = SR.Hue.trips

    var body: some View {
        let whole = maps.saved.filter { $0.complete }, coming = maps.saved.filter { self.coming($0) != nil }.count
        ReadPage(title: "Offline maps", ramp: [hue.onPage], identifier: "offline-maps") {
            ReadTop(sentence: RouteLine.offline(whole.count, coming: coming, unfinished: maps.saved.count - whole.count - coming,
                                                size: RouteSize.words(whole.reduce(UInt64(0)) { $0 + $1.bytes })),
                    identifier: "offline-sentence")
                .srPoster(0)
            if !maps.saved.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    SRLineHeading(text: "On this iPhone")
                    ForEach(maps.saved) { stop($0) }
                    ReadSays(text: "Map data © OpenStreetMap contributors, OpenMapTiles, served by OpenFreeMap.", identifier: "offline-credit")
                }
                .srPoster(1, room: 10, foot: 8)
            }
        }
    }

    /// How much of one still on its way is here.
    private func coming(_ map: OfflineMaps.Saved) -> Double? {
        guard !map.complete, case .downloading(let share) = maps.state(for: map.routeId) else { return nil }
        return share
    }

    /// Its words open the route, and the answer beside them lets the map go. In
    /// the largest type there is no beside: it is under them.
    private func stop(_ map: OfflineMaps.Saved) -> some View {
        let trip = RouteLine.isTripDay(map.routeId)
        let detail = RouteLine.kept(size: RouteSize.words(map.bytes), complete: map.complete, coming: coming(map), trip: trip)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 13))
        return SRLineRow(mark: .symbol(map.complete ? "map.fill" : "arrow.down.circle", hue), tint: hue.onPage) {
            layout {
                ReadTap(open: trip ? nil : { router.push(RouteRef(id: map.routeId, name: map.name), on: .health) }) {
                    SRStopWords(title: map.name, detail: detail, titleLines: 2, detailLines: 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("offline-map-\(map.routeId)")
                Button {
                    SRHaptic.tap()
                    maps.delete(map.routeId)
                } label: {
                    SRAnswer(title: "Remove", ink: SR.error)
                }
                .buttonStyle(SRPressStyle())
                .accessibilityLabel("Remove the map of \(map.name)")
                .accessibilityIdentifier("offline-remove-\(map.routeId)")
            }
        }
    }
}
