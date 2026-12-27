import SwiftUI
import MapKit
import Combine

/// Family: where everyone is, and — a tap away — how their day has gone.
///
/// One line, like Home (John, 2026-12-22: "i want the same design system
/// approach to flow through"): a sentence saying who is where, the Orbit, and
/// the line leaving its outer ring for what looks off, a stop for each place
/// with its people, what happens next, and everyone's day so far. `FamilyLine`
/// decides the words and `FamilyLineViews` draws the stops.
///
/// The map is pinned above the page rather than scrolled with it: a map you
/// can pan inside a scroll view steals the scroll (see `RouteMap`), and here
/// the map is the point, so it keeps its gestures and the page scrolls beneath
/// it. The Orbit has none to keep and scrolls with the line. Today's lines
/// start OFF here, every time — the pins are the question on this page — and
/// the map's corner switches them on for the visit.
///
/// Everything about a person — the day's figures, the week behind it, their
/// own route — is on their page, one tap in.
///
/// Everything on screen is what the site decided this person may see — a card
/// with no day is somebody else's day, not a failure to load one.
struct FamilyScreen: View {
    @ObservedObject var store: FamilyStore
    /// Held, not observed: only "paired" is drawn from it, mirrored below,
    /// and observing it redrew this tab on every upload.
    let companion: Companion
    @State private var companionPaired: Bool?
    @EnvironmentObject private var router: Router
    /// The travel desk's forecast: next moves and what looks off. Optional —
    /// a phone without the site credential sees the positions alone.
    @ObservedObject private var forecast = FamilyForecastStore.shared
    /// Route walks being shared live that this phone may follow.
    @ObservedObject private var walks = LiveWalksStore.shared
    /// Routes the owner sent this phone to walk.
    @ObservedObject private var gifts = RouteGiftsStore.shared
    /// The family alarm: raise one, and the pull floor for receiving one.
    @ObservedObject private var alarm = FamilyAlarmStore.shared
    /// The map, full screen.
    @State private var mapExpanded = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera: MapCameraPosition = .automatic
    /// Where the map was last moved to by hand; nil while it is framed on the
    /// family. The full-screen map opens there.
    @State private var looking: MKCoordinateRegion?
    /// Today's lines on the map. Off on arrival, not remembered.
    @State private var showTracks = false
    /// The top of the page: the Orbit (how far, which way) or the map
    /// (exactly where). Remembered: it is a way of looking, not a visit.
    @AppStorage("family-top") private var top: FamilyTop = .orbit
    /// The place chosen on the strip, by its id; nil is everyone. A visit,
    /// not remembered: the tab opens on the family.
    @State private var focusPlace: String?
    /// A planet's size, as the Orbit scales it.
    @ScaledMetric(relativeTo: .body) private var planet: CGFloat = 34

    enum FamilyTop: String { case orbit, map }

    var body: some View {
        Group {
            if let view = store.view {
                content(view)
            } else if store.loaded {
                empty
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .srGround(.warm, page: .family)
        .onReceive(companion.$paired.removeDuplicates()) { companionPaired = $0 }
        .navigationTitle("Family")
        .navigationBarTitleDisplayMode(.inline)
        .srTabBar()
        // The page's own two: the alarm and today's lines. Steps, Tasks,
        // Backlog and msg family are on Home's tiles and in the hub — not
        // repeated here (John, 2026-10-21). The alarm opens a sheet that has
        // to be HELD, so sitting beside the tracks glyph costs nothing.
        .toolbar {
            if alarm.available {
                ToolbarItem(placement: .topBarTrailing) { FamilyAlarmButton() }
            }
            ToolbarItem(placement: .topBarTrailing) { FamilyTracksButton(on: $showTracks) }
        }
        .navigationDestination(for: FamilyPersonRoute.self) { route in
            FamilyPersonScreen(store: store, subject: route.subject)
        }
        .navigationDestination(for: LiveWalkRef.self) { LiveRouteScreen(ref: $0) }
        // Not in the background: with Always location the process can live
        // all day, and this loop read the alarm, the household and the walks
        // every fifteen seconds with nobody looking. Alarms are pushed, and a
        // background poll could not ring at full volume anyway. Restarted,
        // with a fresh read, when the app comes back.
        .task(id: scenePhase != .background) {
            guard scenePhase != .background else { return }
            await store.load()
            await forecast.load()
            await walks.load()
            await gifts.load()
            await alarm.poll()
            while !Task.isCancelled {
                try? await Task.sleep(for: store.nextRefresh)
                guard !Task.isCancelled else { break }
                await alarm.poll()
                await store.load()
                await walks.load()
                // At most once a minute: the store keeps its own clock.
                await forecast.load()
            }
        }
        .overlay(alignment: .bottom) {
            if let message = store.message { SRBanner(text: message, tone: SR.error) }
        }
    }

    private func content(_ view: HouseholdView) -> some View {
        let colours = SR.PersonHue.assign(view.people.map(\.subject))
        let favourites = FamilyFavourites.make(view)
        let focus = favourites.first { $0.id == focusPlace }
        return VStack(spacing: 0) {
            // Where to look: everyone, or one place.
            SRChipStrip(
                chips: FamilyFavourites.chips(favourites, total: view.people.filter(\.placed).count),
                selected: focus?.id ?? FamilyFavourites.everyone,
                identifier: "family-places"
            ) { chip in
                if chip.id == FamilyFavourites.everyone {
                    focusPlace = nil
                } else {
                    focusPlace = chip.id
                    // A place is somewhere on a map; the Orbit has no streets.
                    top = .map
                }
            }
            Picker("View", selection: $top) {
                Text("Orbit").tag(FamilyTop.orbit)
                Text("Map").tag(FamilyTop.map)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, SR.gutter)
            .padding(.vertical, 8)
            .accessibilityIdentifier("family-top")
            let orbit = top == .orbit ? FamilyOrbitModel.make(view: view, watch: view.watch) : nil
            if orbit == nil { mapPanel(view, focus: focus?.coordinates) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        SRLead(sentence: FamilyLine.sentence(FamilyLine.places(view)), identifier: "family-sentence")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, SRLine.trailing)
                            .padding(.top, 12)
                            .padding(.bottom, 14)
                        if let orbit { orbitPanel(view, classic: orbit, colours: colours) }
                    }
                    .srPoster(0)
                    VStack(alignment: .leading, spacing: 0) { here(view) }
                        .srPoster(1, room: 14, foot: 6)
                    VStack(alignment: .leading, spacing: 0) { next(view) }
                        .srPoster(2, foot: hasNext ? 14 : 0)
                    VStack(alignment: .leading, spacing: 0) { dayAndNote(view, colours: colours) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .srPoster(3)
                }
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
                .srLine([SR.Hue.family.onPage, SR.accent, SR.Hue.trips.onPage])
            }
            .srRefreshable { await store.load(); await walks.load(); await gifts.load(); await forecast.load(force: true) }
        }
    }

    /// The Orbit, with the line leaving its outer ring. Here it turns with the
    /// phone (Home's never does): see `FamilyFacingOrbit`.
    private func orbitPanel(_ view: HouseholdView, classic: FamilyOrbitModel, colours: [String: Color]) -> some View {
        FamilyFacingOrbit(view: view, classic: classic, colours: colours, live: scenePhase == .active) { subject in
            router.push(FamilyPersonRoute(subject: subject), on: .family)
        }
        .frame(height: 300)
        .srLampHere()
        .padding(.horizontal, SR.gutter)
        .overlay(alignment: .bottom) {
            // Where that ring is: `FamilyOrbitView` keeps it this far in.
            Color.clear.frame(width: 1, height: 1)
                .srLineStart()
                .padding(.bottom, planet * 0.6)
                .allowsHitTesting(false)
        }
        .padding(.bottom, 26)
    }

    /// What needs a look, who is out on a route, and where everyone is.
    @ViewBuilder
    private func here(_ view: HouseholdView) -> some View {
        // The owner's own reminder that the family sees a held place.
        LocationHoldStop()
        if let items = forecast.forecast?.watch, !items.isEmpty { FamilyWatchStops(items: items) }
        LiveWalkStops(walks: walks.walks)
        FamilyPlaceStops(view: view)
    }

    /// What happens next, and the routes given to you.
    @ViewBuilder
    private func next(_ view: HouseholdView) -> some View {
        if let f = forecast.forecast, FamilyNextStops.hasContent(f) {
            FamilyNextStops(forecast: f, me: view.people.first(where: \.isSelf)?.subject, faces: FamilyFaces(view: view))
        }
        if !gifts.gifts.isEmpty { RouteGiftStops(store: gifts) }
    }

    private var hasNext: Bool {
        forecast.forecast.map { FamilyNextStops.hasContent($0) } == true || !gifts.gifts.isEmpty
    }

    /// Each person's day as a line (how far from home, when), and what this
    /// page may see.
    @ViewBuilder
    private func dayAndNote(_ view: HouseholdView, colours: [String: Color]) -> some View {
        if let day = FamilyDayModel.make(view: view, watch: view.watch) {
            SRLineHeading(text: "Everyone’s day, by how far from home")
            SRLineRow(mark: nil) {
                FamilyDayLanes(model: day, colours: colours, faces: FamilyFaces(view: view)) { subject in
                    router.push(FamilyPersonRoute(subject: subject), on: .family)
                }
            }
        }
        footer(view)
    }

    /// The map, as it was before the Orbit: pinned, pannable, expandable.
    private func mapPanel(_ view: HouseholdView, focus: [CLLocationCoordinate2D]?) -> some View {
        // Read here, not in the cover: one that only the cover reads can be
        // out of date in it.
        let from = looking
        return FamilyMapCanvas(people: view.people, interactive: true, showTrails: showTracks, focus: focus,
                               moved: { looking = $0 },
                               openPerson: { router.push(FamilyPersonRoute(subject: $0), on: .family) }, camera: $camera)
            // Two thirds of what it was: the people and their moves
            // below are the page now, the map is where.
            .frame(height: 260)
            .overlay(alignment: .bottomTrailing) {
                FamilyMapExpandButton(expanded: false) { mapExpanded = true }.padding(10)
            }
            .overlay(alignment: .topTrailing) {
                FamilyMapLookButton()
                    .frame(width: 40, height: 40)
                    .srGlass(.paper, in: Circle(), interactive: true)
                    .padding(10)
            }
            // A container, or its id replaces the two buttons' own.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("family-map")
            .fullScreenCover(isPresented: $mapExpanded) {
                FamilyFullMap(people: view.people, focus: focus, from: from, showTracks: $showTracks, openPerson: { subject in
                    mapExpanded = false
                    router.push(FamilyPersonRoute(subject: subject), on: .family)
                }) {
                    mapExpanded = false
                }
            }
    }

    private func footer(_ view: HouseholdView) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let freshness = store.freshness {
                Text(freshness).font(SR.Text.mono()).foregroundStyle(SR.inkMuted)
            }
            Text(view.viewer == "owner"
                 ? "You see everyone's day. Family see where everyone is and their own day."
                 : "You see where everyone is. Only your own day and route are shown to you.")
                .font(SR.Text.mono())
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, SRLine.words)
        .padding(.trailing, SRLine.trailing)
        .padding(.top, 16)
    }

    @ViewBuilder
    private var empty: some View {
        if !(companionPaired ?? companion.paired) {
            SREmpty(
                title: "Not paired yet",
                icon: "person.2",
                message: "Pair this iPhone with the family companion to see where everyone is.",
                actionLabel: "Pair",
                action: { router.openSettings(.connections) }
            )
            .frame(maxHeight: .infinity)
        } else {
            SREmpty(
                title: "Nothing to show yet",
                icon: "map",
                message: "The site sends your family view every couple of minutes once you are in the Family Circle. Ask the owner if it never arrives."
            )
            .frame(maxHeight: .infinity)
        }
    }
}

/// Which person's page is open. A value, so the tab's path can hold it.
struct FamilyPersonRoute: Hashable {
    let subject: String
}

/// The map's "tracks" switch, and the key it is kept under.
enum FamilyTracks {
    static let key = "family-show-tracks"
}

/// Today's lines on or off: one glyph in the bar, petrol when on.
struct FamilyTracksButton: View {
    @Binding var on: Bool

    var body: some View {
        Button {
            SRHaptic.select()
            withAnimation(.snappy) { on.toggle() }
        } label: {
            Image(systemName: on ? "point.topleft.down.to.point.bottomright.curvepath.fill" : "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(on ? SR.accentInk : SR.inkMuted)
        }
        .accessibilityLabel("Show today's tracks")
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("family-tracks-toggle")
    }
}

/// The map's corner button: full screen, or back.
struct FamilyMapExpandButton: View {
    let expanded: Bool
    let action: () -> Void

    var body: some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            Image(systemName: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(SR.ink)
                .frame(width: 40, height: 40)
                .srGlass(.paper, in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(expanded ? "Close the full-screen map" : "Show the map full screen")
        .accessibilityIdentifier(expanded ? "family-map-collapse" : "family-map-expand")
    }
}

/// The family map, full screen: it opens on what the small one was showing,
/// with the same tracks switch.
struct FamilyFullMap: View {
    let people: [FamilyPerson]
    var focus: [CLLocationCoordinate2D]? = nil
    /// Where the small map had been moved to by hand, if it had.
    var from: MKCoordinateRegion? = nil
    @Binding var showTracks: Bool
    let openPerson: (String) -> Void
    let close: () -> Void
    /// Its own: a map cannot follow another's once a finger has moved it.
    @State private var camera: MapCameraPosition = .automatic
    /// Its own copy of the switch. A full-screen cover is presented outside
    /// the tab's hierarchy and does not reliably redraw when the tab's state
    /// changes, so the tracks button here flipped the tab's flag and the map
    /// never heard. Seeded from the tab, and handed back as it changes.
    @State private var tracks = false

    var body: some View {
        ZStack {
            FamilyMapCanvas(people: people, interactive: true, showTrails: tracks, focus: focus, opening: from,
                            openPerson: openPerson, camera: $camera)
                .ignoresSafeArea()
            // The buttons INSIDE the safe area: laid over a map that ignores
            // it, the top corner sat under the status bar and took no taps.
            VStack {
                HStack(spacing: 10) {
                    Spacer()
                    FamilyMapLookButton()
                        .frame(width: 44, height: 44)
                        .srGlass(.paper, in: Circle(), interactive: true)
                    FamilyTracksButton(on: $tracks)
                        .frame(width: 44, height: 44)
                        .srGlass(.paper, in: Circle(), interactive: true)
                }
                Spacer()
                HStack {
                    Spacer()
                    FamilyMapExpandButton(expanded: true, action: close)
                }
            }
            .padding(16)
        }
        .onAppear { tracks = showTracks }
        .onChange(of: tracks) { _, on in showTracks = on }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-map-full")
    }
}

/// What looks different from someone's own routine right now, on their own
/// page — a missed departure, a long journey, a phone gone quiet away from
/// home. The Family tab's line has the same as stops (`FamilyWatchStops`).
struct FamilyWatchCard: View {
    let items: [FamilyForecast.WatchItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SRSectionLabel(text: "What looks off").padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Rectangle().fill(SR.divider).frame(height: 1).padding(.leading, 44) }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: ForecastWords.symbol(item))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(item.severity == "alert" ? SR.error : SR.warn)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).font(SR.Text.title()).foregroundStyle(SR.ink)
                            Text(item.detail)
                                .font(SR.Text.secondary())
                                .foregroundStyle(SR.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, SR.cardPadding)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .srGlassCard(.paper)
        }
        .accessibilityIdentifier("family-watch")
    }
}

/// The words a card and a page share.
enum FamilyWords {
    /// "Walking near Station Road, Darlington" while moving; the site's own
    /// line otherwise.
    @MainActor
    static func line(_ person: FamilyPerson, places: PlaceNamer) -> String {
        guard let moving = person.moving else { return person.line }
        let verb = moving.verb.prefix(1).uppercased() + moving.verb.dropFirst()
        if let position = person.position, let name = places.name(lat: position.lat, lon: position.lon) {
            return "\(verb) near \(name)"
        }
        return "\(verb) · \(person.line)"
    }
}

/// A battery reading: the glyph and the number, red when low.
struct FamilyBattery: View {
    let pct: Int

    var body: some View {
        let low = BatteryReading.isLow(pct)
        HStack(spacing: 4) {
            Image(systemName: BatteryReading.symbol(pct))
                .font(.system(size: 15, weight: .semibold))
            Text("\(pct)%").font(SR.monoMedium(13))
        }
        .foregroundStyle(low ? SR.error : SR.inkSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(pct) percent\(low ? ", low" : "")")
    }
}
