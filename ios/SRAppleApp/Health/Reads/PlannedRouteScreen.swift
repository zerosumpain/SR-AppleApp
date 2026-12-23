import CoreLocation
import SwiftUI

// One saved route. Its head is its climb, from the start to the finish, with
// the page's line leaving from there. Then where it goes and what is on the
// way, what it would be for you, and where it came from. Following it is
// `FollowRouteScreen.swift`.

/// `GET api/native/health/routes/<id>`, or this iPhone's own copy; and the
/// outings to put it beside, which may fail on their own.
struct PlannedRouteScreen: View {
    let ref: RouteRef
    @StateObject private var store = PlannedRouteStore()
    @StateObject private var past = ReadStore<ActivitiesPage>(ReadPath.past)
    @ObservedObject private var gifts = RouteGiftsStore.shared
    @EnvironmentObject private var router: Router
    /// See `ActivityDetailScreen.waited`.
    @State private var waited = false
    @State private var following = false
    /// Asking who in the family it should go to.
    @State private var sending = false
    /// Asking whether it should really go.
    @State private var parting = false
    /// The site has been asked to let it go.
    @State private var leaving = false
    /// It has gone, and there is nothing here to stay for.
    @State private var gone: RouteRef?
    /// It was to go, and the site did not take it.
    @State private var stayed = false

    var body: some View {
        ReadPage(title: ref.name, ramp: [Sport.hue(store.detail?.sport ?? "walk").onPage], identifier: "route", refresh: { await load() }) {
            if let detail = store.detail, past.settled || waited {
                PlannedRouteBody(detail: detail, name: ref.name, beside: RouteBeside(past.value), copy: store.copy, shares: !gifts.recipients.isEmpty, leaving: leaving,
                                 follow: { following = true }, send: { sending = true }, part: { parting = true })
            } else {
                ReadWaiting(state: store.detail == nil ? store.state : .loading, what: "This route", retry: again)
            }
        }
        .fullScreenCover(isPresented: $following) {
            if let detail = store.detail { FollowRouteScreen(detail: detail) }
        }
        .confirmationDialog("Send this route to", isPresented: $sending, titleVisibility: .visible) {
            ForEach(gifts.recipients) { person in
                Button(person.name) { send(person) }
            }
            Button("Not now", role: .cancel) {}
        }
        .confirmationDialog("Delete this route?", isPresented: $parting, titleVisibility: .visible) {
            Button("Delete it", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("It goes from the website as well, and its map goes from this iPhone.")
        }
        .alert("Route", isPresented: Binding(
            get: { gifts.message != nil },
            set: { if !$0 { gifts.message = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(gifts.message ?? "")
        }
        .alert("It could not be deleted", isPresented: $stayed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The site did not answer, so nothing has gone. Try again in a moment.")
        }
        .task {
            async let own: Void = loadOwn()
            async let others: Void = past.load()
            async let people: Void = loadPeople()
            async let patience: Void = wait()
            _ = await (own, others, people, patience)
        }
        .readThen($gone) { _ in router.pop(on: .health) }
    }

    private func load() async {
        async let own: Void = store.load(ref.id)
        async let others: Void = past.load()
        _ = await (own, others)
    }

    /// This iPhone's own copy is only for while the site has none to give.
    private func loadOwn() async {
        if store.detail == nil || store.fromCache { await store.load(ref.id) }
    }

    private func loadPeople() async {
        if gifts.recipients.isEmpty { await gifts.load() }
    }

    private func wait() async {
        try? await Task.sleep(for: .seconds(0.9))
        waited = true
    }

    private func again() {
        Task { await store.load(ref.id) }
    }

    private func send(_ person: RouteGiftRecipient) {
        Task { await gifts.send(routeId: ref.id, to: person) }
    }

    private func delete() {
        leaving = true
        Task {
            if await RouteEnd.delete(ref.id) { gone = ref } else { stayed = true }
            leaving = false
        }
    }
}

/// The page itself, apart from its loading.
struct PlannedRouteBody: View {
    let detail: PlannedRouteDetail
    /// As the page was opened by.
    let name: String
    let beside: RouteBeside
    /// Why this is the copy on this iPhone; nil when it is the site's.
    let copy: RouteLine.Copy?
    /// There is somebody in the family to send it to.
    let shares: Bool
    /// It is being deleted.
    let leaving: Bool
    let follow: () -> Void
    let send: () -> Void
    let part: () -> Void

    private var hue: SR.Hue { Sport.hue(detail.sport) }

    var body: some View {
        let way = RouteWay(route: detail.route, metres: detail.distanceM), profile = way.trace.drawable
        let route = RouteLine.Route(sport: Sport.key(detail.sport), metres: detail.distanceM, climb: detail.ascentM ?? (profile ? way.climb : nil),
                                    seconds: detail.durationS)
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: RouteLine.one(route, beside.log), identifier: "route-sentence")
            answers
            if profile {
                RouteClimbHead(way: way, route: route, down: detail.descentM, ramp: [hue.onPage])
            } else if !detail.route.isEmpty {
                // No heights to draw, so the page leaves from its map.
                VStack(alignment: .leading, spacing: 0) {
                    map(height: 260).srLineStart(.bottom).srLampHere()
                    Color.clear.frame(height: ReadDraw.sweep)
                }
                .padding(.horizontal, SRLine.trailing)
            }
        }
        .srPoster(0)
        VStack(alignment: .leading, spacing: 0) {
            if profile {
                ReadPicture(symbol: "map.fill", hue: .trips, title: "Where it goes", detail: way.shape) { map(height: 220) }
            } else if let shape = way.shape {
                RouteSaid(stop: ReadStop(key: "shape", title: "Where it goes", detail: shape), hue: .trips, symbol: "map.fill")
            }
            ForEach(points(way)) { point in
                SRStopRow(stop: SRStop(mark: .symbol(point.place.icon == "water" ? "drop.fill" : "mappin", .trips), title: point.place.name,
                                       detail: RouteLine.point(at: point.km, note: point.place.note), titleLines: 2, detailLines: 4,
                                       tint: SR.Hue.trips.onPage))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("route-waypoint-\(point.place.id)")
            }
            if let hardest = way.hardest { RouteSaid(stop: hardest, hue: .wildmind, symbol: "mountain.2.fill") }
            RouteMapStop(detail: detail)
        }
        .srPoster(1, room: 10, foot: 8)
        RouteForYou(route: route, beside: beside, from: detail.route.first?.coordinate, loops: way.loops, headed: profile)
            .srPoster(2, foot: 8)
        about(way)
            .srPoster(3, foot: 8)
    }

    // MARK: Going

    private var answers: some View {
        RouteAnswers {
            Button {
                SRHaptic.tap()
                follow()
            } label: {
                SRAnswer(title: "Follow it", icon: "figure.walk.motion", ink: SR.paper, fill: SR.accent)
            }
            .buttonStyle(SRPressStyle())
            .accessibilityLabel("Follow this route")
            .accessibilityIdentifier("route-follow")
            if shares {
                Button {
                    SRHaptic.tap()
                    send()
                } label: {
                    SRAnswer(title: "Send it", icon: "paperplane")
                }
                .buttonStyle(SRPressStyle())
                .accessibilityLabel("Send to someone in the family")
                .accessibilityIdentifier("route-send")
            }
        }
    }

    private func map(height: CGFloat) -> some View {
        RouteMap(route: detail.coordinates, height: height, offline: true)
            .accessibilityIdentifier("route-map")
    }

    // MARK: On the way

    private struct Point: Identifiable {
        let place: RouteWaypoint
        /// How far in it is, where it is on the route at all.
        let km: Double?
        var id: String { place.id }
    }

    /// In the order they are come to.
    private func points(_ way: RouteWay) -> [Point] {
        detail.waypoints.map { Point(place: $0, km: way.along(lat: $0.lat, lng: $0.lng)) }
            .sorted { ($0.km ?? .infinity) < ($1.km ?? .infinity) }
    }

    // MARK: About it

    private func about(_ way: RouteWay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "About it")
            // One place to another is as long as the ground between them.
            RouteSaid(stop: RouteLine.source(detail.source, name: name, saved: detail.createdAt, planned: way.loops ? detail.targetDistanceM : nil, copy: copy),
                      hue: hue, symbol: detail.source == "imported" ? "signpost.right.and.left" : "pencil")
            if let score = RouteLine.score(detail.score, loops: way.loops) { RouteSaid(stop: score, hue: hue, symbol: "star.fill") }
            if let notes = detail.notes, !notes.isEmpty {
                ReadPicture(symbol: "note.text", hue: hue, title: "Notes") {
                    Text(notes.heldTogether)
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("route-notes")
                }
            }
            SRLineRow(mark: nil) {
                Button {
                    guard !leaving else { return }
                    SRHaptic.tap()
                    part()
                } label: {
                    SRAnswer(title: "Delete this route", icon: "trash", ink: SR.error, busy: leaving)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("route-delete")
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
        }
    }
}

/// This route's map, for following it with no signal: offered, on its way, or
/// here. A stop of its own, so that nothing else is drawn again as it comes.
private struct RouteMapStop: View {
    let detail: PlannedRouteDetail
    @ObservedObject private var maps = OfflineMaps.shared

    var body: some View {
        let state = maps.state(for: detail.id), words = RouteLine.map(said(state))
        ReadPicture(symbol: here(state) ? "checkmark" : "arrow.down.circle", hue: .trips, title: words.title, detail: words.detail) {
            switch state {
            case .none, .failed:
                Button {
                    SRHaptic.tap()
                    maps.download(detail)
                } label: {
                    SRAnswer(title: "Download", icon: "arrow.down.circle")
                }
                .buttonStyle(SRPressStyle())
                .accessibilityLabel("Download the offline map")
                .accessibilityIdentifier("route-download")
            case .downloading(let share):
                ReadBar(share: share, colour: SR.Hue.trips.onPage)
            case .ready:
                Button {
                    SRHaptic.tap()
                    maps.delete(detail.id)
                } label: {
                    SRAnswer(title: "Remove", icon: "trash", ink: SR.error)
                }
                .buttonStyle(SRPressStyle())
                .accessibilityLabel("Remove the offline map")
                .accessibilityIdentifier("route-download-remove")
            }
        }
    }

    private func here(_ state: OfflineMaps.State) -> Bool {
        if case .ready = state { return true }
        return false
    }

    private func said(_ state: OfflineMaps.State) -> RouteLine.Map {
        switch state {
        case .none: return .none
        case .downloading(let share): return .coming(share)
        case .ready(let bytes): return .here(size: RouteSize.words(bytes))
        case .failed(let why): return .stopped(why)
        }
    }
}
