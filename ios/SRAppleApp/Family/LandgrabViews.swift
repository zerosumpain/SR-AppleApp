import SwiftUI
import MapKit

// Landgrab, on the line: under the step board, and its map.
//
// Two views of one ledger, switched at the top of the section and the map
// (`LandgrabMode`, remembered on the phone):
//
// - Family (the default): everything the family has explored, all time, as
//   one: the total, the day's new ground, everyone's part, the places it
//   spans, and a solid map with the newest ground lit up.
// - This week: the game. This week's ground, won and lost, by person; "See
//   what changed" pushes the map of the hexes that changed owner and the
//   outings that took them.
//
// The family view needs the site's explored answer; without it (an older
// site, Health down) the section is the weekly game alone. Rules are in
// `LandgrabModels.swift` and words in `LandgrabLine.swift`; this file draws.
//
// Somebody on the line is their face, as they are everywhere else. A map is
// filled in Landgrab's own colours, whatever the look, so its key is as well.

/// Pushes the map for one week.
struct LandgrabMapRef: Hashable {
    /// The Monday, "2026-09-28".
    let week: String
}

private extension Landgrab {
    /// Ground is somewhere been, so it is drawn as Trips and a route are.
    static let hue = SR.Hue.trips
}

// MARK: - The section on the steps page

/// Landgrab under the step board: the family's ground (the default) or this
/// week's game. Draws nothing at all until there is something to show:
/// never a spinner, never an error on the steps page.
struct LandgrabSection: View {
    @ObservedObject private var store = LandgrabStore.shared
    @AppStorage(LandgrabMode.key) private var modeRaw = LandgrabMode.family.rawValue

    var body: some View {
        let explored = store.explored.flatMap { Landgrab.showsExplored($0) ? $0 : nil }
        let board = store.board.flatMap { Landgrab.shows($0) ? $0 : nil }
        let week = board.flatMap(Landgrab.currentWeek)
        if explored != nil || week != nil {
            let mode = LandgrabMode.effective(modeRaw, hasFamily: explored != nil, hasWeek: week != nil)
            let when = mode == .family ? explored.flatMap(Landgrab.sinceLabel) : week.flatMap { Landgrab.weekRange(start: $0.start, end: $0.end) }
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: ["Landgrab", when].compactMap { $0 }.joined(separator: ", "))
                if explored != nil, week != nil {
                    SRLineRow(mark: nil) { LandgrabModePicker(mode: mode) { modeRaw = $0.rawValue } }
                        .padding(.vertical, 4)
                }
                if mode == .family, let explored {
                    LandgrabFamilyStops(explored: explored, mapWeek: week?.start ?? explored.weekStart)
                } else if let board, let week {
                    LandgrabWeekStops(board: board, week: week)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("landgrab-section")
        }
    }
}

/// Family or This week, as a segmented control.
struct LandgrabModePicker: View {
    let mode: LandgrabMode
    let choose: (LandgrabMode) -> Void

    var body: some View {
        Picker("Landgrab", selection: Binding(get: { mode }, set: { next in
            guard next != mode else { return }
            SRHaptic.select()
            choose(next)
        })) {
            ForEach(LandgrabMode.allCases, id: \.self) { item in
                Text(item.label).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("landgrab-mode")
    }
}

/// The family's ground under the step board: the total and what is new,
/// everyone's part, the places, and the way to the map.
private struct LandgrabFamilyStops: View {
    let explored: LandgrabExplored
    /// The week the map shows if it is switched to the game there.
    let mapWeek: String
    @ObservedObject private var names = LandgrabPlaceNames.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SRStopRow(stop: SRStop(mark: .symbol("hexagon.fill", Landgrab.hue), title: Landgrab.exploredLead(explored), detail: Landgrab.news(explored),
                                   figure: Landgrab.area(explored.total.km2), titleLines: 2, detailLines: 2, tint: Landgrab.hue.onPage))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Landgrab.spokenHeadline(explored))
                .accessibilityIdentifier("landgrab-family-total")
            LandgrabParts(explored: explored)
            if let line = placesLine {
                SRStopRow(stop: SRStop(mark: .symbol("mappin.and.ellipse", Landgrab.hue), title: line, titleLines: 3, tint: Landgrab.hue.onPage))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("landgrab-places-line")
            }
            LandgrabMapDoor(week: mapWeek, title: "See the map", detail: "Everywhere explored, with the newest ground lit up")
                .accessibilityIdentifier("landgrab-see-map")
        }
        .onAppear { names.ask(explored.places) }
    }

    /// "Darlington, Rome and 3 more places": the three biggest by name.
    private var placesLine: String? {
        let shown = explored.places.prefix(3)
        let named = shown.map { names.name($0) ?? Landgrab.placeFallback($0) }
        return Landgrab.placesLine(named, others: explored.places.count - shown.count + explored.otherPlaces)
    }
}

/// Everyone's part of the family's ground, biggest first.
private struct LandgrabParts: View {
    let explored: LandgrabExplored

    var body: some View {
        let faces = FamilyFaces()
        ForEach(Landgrab.rankedParts(explored.people)) { person in
            let share = Landgrab.share(person, of: explored.total)
            ReadShareRow(mark: .face(id: person.id, subject: faces.subject(named: person.name), name: person.name, faces: faces),
                         title: person.me ? "You" : person.name, detail: Landgrab.area(person.km2), figure: Landgrab.percent(share),
                         share: share, hue: Landgrab.hue, quiet: !person.me)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Landgrab.spokenPart(person, of: explored))
                .accessibilityIdentifier("landgrab-part-\(person.id)")
        }
    }
}

/// This week's ground, won and lost, by person: the figure is what they are up.
private struct LandgrabWeekStops: View {
    let board: LandgrabBoard
    let week: LandgrabWeek

    var body: some View {
        let people = Landgrab.ranked(week.people), faces = FamilyFaces()
        VStack(alignment: .leading, spacing: 0) {
            ForEach(people) { person in
                let tied = Landgrab.tied(person, in: people)
                ReadShareRow(mark: .face(id: person.id, subject: faces.subject(named: person.name), name: person.name, faces: faces),
                             title: person.me ? "You" : person.name, detail: Landgrab.standing(person, tied: tied), figure: Landgrab.signed(person.net),
                             share: Landgrab.share(person, in: people), hue: Landgrab.hue, quiet: !person.me)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Landgrab.spoken(person, tied: tied))
                    .accessibilityIdentifier("landgrab-row-\(person.id)")
            }
            if let line = Landgrab.lastWeekLine(board) {
                SRStopRow(stop: SRStop(mark: .symbol("flag.checkered", Landgrab.hue), title: line, titleLines: 3, tint: Landgrab.hue.onPage))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("landgrab-last-week")
            }
            LandgrabMapDoor(week: week.start, title: "See what changed", detail: "The ground that changed hands, and the outings that took it")
                .accessibilityIdentifier("landgrab-see-changes")
        }
    }
}

/// The way to the map. A link and not a button, so it opens on whichever stack
/// the steps page is on.
private struct LandgrabMapDoor: View {
    let week: String
    let title: String
    let detail: String

    var body: some View {
        NavigationLink(value: LandgrabMapRef(week: week)) {
            SRStopRow(stop: SRStop(mark: .symbol("map.fill", Landgrab.hue), title: title, detail: detail, detailLines: 2, tint: Landgrab.hue.onPage))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - The map

/// Landgrab's map, in the mode the section was in. Family: everywhere the
/// family has explored, solid, with the newest ground lit up
/// (`LandgrabFamilyPage`). This week: the hexes that changed hands, filled in
/// the winner's colour, and the outings that took them down the line under it.
/// Tapping an outing lights its hexes, draws its trace and fits the camera to
/// it, back up at the map.
struct LandgrabMapScreen: View {
    @ObservedObject private var boardStore = LandgrabStore.shared
    @StateObject private var store = LandgrabChangesStore()
    @AppStorage(LandgrabMode.key) private var modeRaw = LandgrabMode.family.rawValue
    @State private var week: String
    @State private var selected: String?
    @State private var selectedHexes: Set<Int> = []
    @State private var camera: MapCameraPosition = .automatic

    init(week: String) {
        _week = State(initialValue: week)
    }

    private var board: LandgrabBoard? { boardStore.board }

    /// The family's ground, when the site sent some and it is ready to draw.
    private var family: (explored: LandgrabExplored, layer: LandgrabExploredLayer)? {
        guard let explored = boardStore.explored, Landgrab.showsExplored(explored),
              let layer = boardStore.exploredLayer else { return nil }
        return (explored, layer)
    }

    private var mode: LandgrabMode {
        LandgrabMode.effective(modeRaw, hasFamily: family != nil, hasWeek: true)
    }

    var body: some View {
        ScrollViewReader { page in
            ReadPage(title: "Landgrab", ramp: [Landgrab.hue.onPage], identifier: "landgrab-map-screen", refresh: { await pull() }) {
                if mode == .family, let family {
                    LandgrabFamilyPage(explored: family.explored, layer: family.layer, toMap: { toMap(page) }) { modes }
                } else {
                    top.srPoster(0, foot: 8)
                    changed(page).srPoster(1, foot: 8)
                }
            }
        }
        // The week's changes are read only when the week is on screen.
        .task(id: "\(mode.rawValue)|\(week)") {
            guard mode == .week else { return }
            clearSelection()
            await store.load(week: week)
            fitWeek(animated: false)
        }
    }

    private func pull() async {
        if mode == .family {
            await boardStore.load()
        } else {
            await store.load(week: week, force: true)
        }
    }

    private func again() {
        Task { await store.load(week: week, force: true) }
    }

    /// A row that moves the map takes the page back to it.
    private func toMap(_ page: ScrollViewProxy) {
        withAnimation(.easeInOut(duration: 0.4)) { page.scrollTo(LandgrabMapFrame.top, anchor: .top) }
    }

    @ViewBuilder
    private var modes: some View {
        if family != nil {
            LandgrabModePicker(mode: mode) { modeRaw = $0.rawValue }
                .padding(.horizontal, SRLine.trailing)
                .padding(.bottom, 8)
        }
    }

    // MARK: The week

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            sentence
            modes
            SRChipStrip(chips: weeks, selected: week, identifier: "landgrab-week-picker") { week = $0.id }
                .padding(.bottom, 8)
            if let shown = store.shown {
                map(shown)
            } else if store.message != nil {
                Button("Try again", action: again)
                    .srButton()
                    .padding(.horizontal, SRLine.trailing)
                    .accessibilityIdentifier("read-retry")
            } else {
                RoundedRectangle(cornerRadius: LandgrabMapFrame.corner, style: .continuous)
                    .fill(SR.line)
                    .frame(height: LandgrabMapFrame.tall)
                    .padding(.horizontal, SRLine.trailing)
                    .accessibilityHidden(true)
            }
        }
        .id(LandgrabMapFrame.top)
    }

    @ViewBuilder
    private var sentence: some View {
        if let shown = store.shown {
            ReadTop(sentence: Landgrab.lead(shown.changes, weekLabel: label(week)) { name(for: $0, in: shown.changes) }, identifier: "landgrab-week-total")
        } else if let message = store.message {
            ReadTop(sentence: LineSentence(runs: [.init("The map didn\u{2019}t come.", .bad), .init(" \(message)")]), identifier: "read-refused")
        } else {
            ReadTop(sentence: LineSentence(runs: [.init("120 hexes changed hands this week, and Sam won the most.")]), identifier: "read-waiting")
                .redacted(reason: .placeholder)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading")
        }
    }

    /// The weeks the board has, newest first; the asked-for week even when
    /// the board has not loaded.
    private var weeks: [SRChip] {
        let listed = (board?.weeks ?? []).map { SRChip(id: $0.start, title: label($0.start)) }
        return listed.contains { $0.id == week } ? listed : [SRChip(id: week, title: label(week))] + listed
    }

    private func label(_ start: String) -> String {
        let current = board?.weeks.first { $0.start == start }?.current ?? false
        return Landgrab.weekLabel(start: start, current: current)
    }

    // MARK: Map

    private func map(_ shown: LandgrabChangesStore.Week) -> some View {
        let layer = shown.layer
        let trace: [CLLocationCoordinate2D] = selected.flatMap { layer.traces[$0] } ?? []
        let lineColour = traceColour(in: shown.changes)
        return VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Map(position: $camera, interactionModes: [.pan, .zoom]) {
                    ForEach(layer.hexes) { hex in
                        MapPolygon(coordinates: hex.coordinates)
                            .foregroundStyle(hex.colour.opacity(fillOpacity(hex.id)))
                            // A pale rim on every hex: captured ground has to
                            // stand off the map, light or dark, at a glance.
                            .stroke(Color.white.opacity(strokeOpacity(hex.id)), lineWidth: strokeWidth(hex.id))
                    }
                    if trace.count > 1 {
                        // A pale casing under the line, so it reads over any
                        // fill and on the dark map as well as the light one.
                        MapPolyline(coordinates: trace)
                            .stroke(Color.white.opacity(0.9), lineWidth: 6)
                        MapPolyline(coordinates: trace)
                            .stroke(lineColour, lineWidth: 3)
                    }
                }
                .modifier(LandgrabMapFrame(leaves: !shown.ordered.isEmpty))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Landgrab.mapSummary(shown.changes, weekLabel: label(week)) { name(for: $0, in: shown.changes) })
                .accessibilityIdentifier("landgrab-map")

                if selected != nil { showAll(layer) }
            }
            .padding(.horizontal, SRLine.trailing)
            key(shown.changes)
            if shown.changes.truncated { ReadSays(text: "A big week, so only the largest changes are on the map.", identifier: "landgrab-truncated") }
        }
    }

    private func showAll(_ layer: LandgrabMapLayer) -> some View {
        Button {
            SRHaptic.tap()
            clearSelection()
            fitWeek(animated: true)
        } label: {
            Label(layer.homeRegion == nil ? "Show all" : "Home area",
                  systemImage: layer.homeRegion == nil ? "arrow.up.left.and.arrow.down.right" : "house")
                .font(SR.Text.label(13))
        }
        .srButton(.regular)
        .padding(10)
        .accessibilityHint("Shows the home area\u{2019}s changes on the map")
        .accessibilityIdentifier("landgrab-show-all")
    }

    /// The selected outing's winner's colour, for its trace.
    private func traceColour(in changes: LandgrabChanges) -> Color {
        guard let id = selected,
              let change = changes.changes.first(where: { $0.id == id }),
              let person = change.personId else { return SR.accent }
        return colour(for: person, in: changes)
    }

    private func fillOpacity(_ id: Int) -> Double {
        guard selected != nil else { return 0.8 }
        return selectedHexes.contains(id) ? 0.95 : 0.3
    }

    private func strokeOpacity(_ id: Int) -> Double {
        guard selected != nil else { return 0.85 }
        return selectedHexes.contains(id) ? 1 : 0.3
    }

    private func strokeWidth(_ id: Int) -> CGFloat {
        guard selected != nil else { return 1.5 }
        return selectedHexes.contains(id) ? 2.5 : 1
    }

    /// Who won ground on the map, by colour.
    @ViewBuilder
    private func key(_ changes: LandgrabChanges) -> some View {
        let won = Dictionary(grouping: changes.hexes.compactMap(\.owner), by: { $0 }).mapValues(\.count)
        let people = changes.people.filter { won[$0.id] != nil }.sorted { (won[$0.id] ?? 0) > (won[$1.id] ?? 0) }
        if !people.isEmpty {
            LandgrabMapKey(entries: people.map { person -> LandgrabMapKey.Entry in
                let who = name(for: person.id, in: changes), count = won[person.id] ?? 0
                return .init(id: person.id, colour: LandgrabPaint(person.colour, id: person.id).fill, text: "\(who) \(Landgrab.figure(count))",
                             spoken: "\(who), \(Landgrab.hexes(count)) won")
            })
        }
    }

    // MARK: Changes

    @ViewBuilder
    private func changed(_ page: ScrollViewProxy) -> some View {
        if let shown = store.shown {
            VStack(alignment: .leading, spacing: 0) {
                if shown.ordered.isEmpty {
                    ReadSays(text: "It moves when somebody walks, runs or rides somewhere new.", identifier: "landgrab-quiet")
                        .padding(.top, 10)
                } else {
                    let faces = FamilyFaces()
                    SRLineHeading(text: ["What changed", Landgrab.weekRange(start: week, end: "")].compactMap { $0 }.joined(separator: ", "))
                    ForEach(shown.ordered) { change($0, in: shown, faces, page) }
                }
            }
        }
    }

    private func change(_ change: LandgrabChange, in shown: LandgrabChangesStore.Week, _ faces: FamilyFaces, _ page: ScrollViewProxy) -> some View {
        let changes = shown.changes, lit = selected == change.id
        let person = change.personId.flatMap { id in changes.people.first { $0.id == id } }
        let title = Landgrab.activityLabel(change, name: person?.name, me: change.personId.map(isMine) ?? false)
        let namer: (String?) -> String = { name(for: $0, in: changes) }
        let mark: SRStopMark = person.map { SRStopMark.face(id: $0.id, subject: faces.subject(named: $0.name), name: $0.name, faces: faces) }
            ?? SRStopMark.symbol("square.dashed", Landgrab.hue)
        return Button {
            SRHaptic.tap()
            select(change, in: shown.layer)
            toMap(page)
        } label: {
            SRStopRow(stop: SRStop(mark: mark, title: title, badge: lit ? "checkmark.circle.fill" : nil, detail: Landgrab.outing(change, name: namer),
                                   figure: Landgrab.hexes(change.won), titleLines: 2, detailLines: 3, tint: Landgrab.hue.onPage))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Landgrab.spokenChange(change, label: title, name: namer))
        .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(lit ? "Shows the whole map again" : "Shows it on the map")
        .accessibilityIdentifier("landgrab-change-\(change.id)")
    }

    // MARK: Selection and camera

    private func select(_ change: LandgrabChange, in layer: LandgrabMapLayer) {
        if selected == change.id {
            clearSelection()
            fitWeek(animated: true)
            return
        }
        selected = change.id
        selectedHexes = layer.hexesByChange[change.id] ?? []
        if let region = layer.changeRegions[change.id] {
            withAnimation(.easeInOut(duration: 0.6)) { camera = .region(region) }
        }
    }

    private func clearSelection() {
        selected = nil
        selectedHexes = []
    }

    /// Home ground when the site sent a focus, else the whole week.
    private func fitWeek(animated: Bool) {
        guard let layer = store.shown?.layer, let region = layer.homeRegion ?? layer.weekRegion else { return }
        if animated {
            withAnimation(.easeInOut(duration: 0.6)) { camera = .region(region) }
        } else {
            camera = .region(region)
        }
    }

    // MARK: People

    private func isMine(_ id: String) -> Bool {
        if let person = board?.weeks.lazy.flatMap(\.people).first(where: { $0.id == id }) { return person.me }
        return store.shown?.changes.people.first { $0.id == id }?.me ?? false
    }

    /// "you", the person's name, or "someone"; nil (unclaimed) → "nobody".
    private func name(for id: String?, in changes: LandgrabChanges) -> String {
        guard let id else { return "nobody" }
        if isMine(id) { return "you" }
        if let name = changes.people.first(where: { $0.id == id })?.name, !name.isEmpty { return name }
        if let name = board?.weeks.lazy.flatMap(\.people).first(where: { $0.id == id })?.name, !name.isEmpty { return name }
        return "someone"
    }

    private func colour(for id: String, in changes: LandgrabChanges) -> Color {
        LandgrabPaint(changes.people.first { $0.id == id }?.colour, id: id).fill
    }
}

/// How a map stands at the head of its page: inside the margins, with the
/// page's line coming out from under it.
private struct LandgrabMapFrame: ViewModifier {
    static let tall: CGFloat = 320
    static let corner: CGFloat = 16
    /// What a row that moves the map scrolls back to.
    static let top = "landgrab-top"

    /// Whether there is anything under it for the line to go to.
    let leaves: Bool

    func body(content: Content) -> some View {
        content
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .frame(height: Self.tall)
            .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                if leaves { ReadLeave().padding(.leading, SRLine.rail - SRLine.trailing) }
            }
    }
}

/// What a map's colours are, beside the line as it leaves it.
private struct LandgrabMapKey: View {
    struct Entry: Identifiable {
        let id: String
        let colour: Color
        let text: String
        var spoken: String?
    }

    let entries: [Entry]

    var body: some View {
        SRLineRow(mark: nil) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(entries) { entry in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(entry.colour)
                                // A rim, so a dark colour on a dark page still has an edge.
                                .overlay(Circle().stroke(SR.line, lineWidth: 1))
                                .frame(width: 12, height: 12)
                                .accessibilityHidden(true)
                            Text(entry.text)
                                .font(SR.Text.label(13))
                                .foregroundStyle(SR.inkSecondary)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(entry.spoken ?? entry.text)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - The family map

/// Everywhere the family has explored, on the map screen: the total, a solid
/// map with the newest day's ground lit up over the rest, a chip for each
/// place to fly to, then everyone's part and the places down the line.
private struct LandgrabFamilyPage<Modes: View>: View {
    let explored: LandgrabExplored
    let layer: LandgrabExploredLayer
    /// Takes the page back up to the map.
    let toMap: () -> Void
    let modes: Modes
    @ObservedObject private var names = LandgrabPlaceNames.shared
    @State private var camera: MapCameraPosition
    /// The chip the camera was last sent to: "fresh", "all" or a place id.
    @State private var focused: String?

    init(explored: LandgrabExplored, layer: LandgrabExploredLayer, toMap: @escaping () -> Void, @ViewBuilder modes: () -> Modes) {
        self.explored = explored
        self.layer = layer
        self.toMap = toMap
        self.modes = modes()
        _camera = State(initialValue: layer.opening.map { MapCameraPosition.region($0) } ?? .automatic)
        let home = explored.places.first(where: \.home)?.id
        _focused = State(initialValue: layer.freshRegion != nil ? "fresh" : home)
    }

    private var exploredColour: Color { Color(landgrab: LandgrabColour.explored) }
    private var freshColour: Color { Color(landgrab: LandgrabColour.fresh) }

    var body: some View {
        top
            .srPoster(0, foot: 8)
            .onAppear { names.ask(explored.places) }
        parts.srPoster(1, foot: 8)
        places.srPoster(2, foot: explored.places.isEmpty ? 0 : 8)
    }

    // MARK: Map

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: Landgrab.lead(explored), identifier: "landgrab-family-lead")
            modes
            SRChipStrip(chips: chips, selected: focused, identifier: "landgrab-chip") { fly(to: $0.id) }
                .padding(.bottom, 8)
            map
            LandgrabMapKey(entries: key)
                .padding(.top, 6)
            if explored.shape.truncated {
                ReadSays(text: "So much ground that the smallest of it is left off the map. The figures count all of it.", identifier: "landgrab-truncated")
            }
        }
        .id(LandgrabMapFrame.top)
    }

    private var map: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(layer.areas) { area in
                MapPolygon(area.polygon)
                    .foregroundStyle(exploredColour.opacity(0.5))
                    .stroke(exploredColour, lineWidth: 1)
            }
            // The newest ground over the rest, with a pale rim so it reads
            // on the teal and on the bare map alike.
            ForEach(layer.fresh) { area in
                MapPolygon(area.polygon)
                    .foregroundStyle(freshColour.opacity(0.85))
                    .stroke(Color.white.opacity(0.9), lineWidth: 1.5)
            }
        }
        .modifier(LandgrabMapFrame(leaves: !explored.people.isEmpty || !explored.places.isEmpty))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Landgrab.familyMapSummary(explored))
        .accessibilityIdentifier("landgrab-family-map")
        .padding(.horizontal, SRLine.trailing)
    }

    /// Where a chip or a place's row sends the map.
    private func region(_ id: String) -> MKCoordinateRegion? {
        switch id {
        case "fresh": return layer.freshRegion
        case "all": return layer.everything
        default: return layer.placeRegions[id]
        }
    }

    private func fly(to id: String) {
        guard let region = region(id) else { return }
        focused = id
        withAnimation(.easeInOut(duration: 0.6)) { camera = .region(region) }
    }

    /// One chip per place to fly to, the newest ground first.
    private var chips: [SRChip] {
        var chips: [SRChip] = []
        if let fresh = explored.fresh, layer.freshRegion != nil {
            chips.append(SRChip(id: "fresh", title: "\(Landgrab.freshLabel(fresh, today: explored.today)), \(Landgrab.area(fresh.figure.km2))", icon: "sparkles"))
        }
        chips += explored.places.filter { layer.placeRegions[$0.id] != nil }
            .map { SRChip(id: $0.id, title: placeName($0), icon: $0.home ? "house.fill" : "mappin") }
        if layer.everything != nil, explored.places.count > 1 || explored.otherPlaces > 0 {
            chips.append(SRChip(id: "all", title: "Everywhere", icon: "globe.europe.africa.fill"))
        }
        return chips
    }

    /// What the two colours mean.
    private var key: [LandgrabMapKey.Entry] {
        var key = [LandgrabMapKey.Entry(id: "explored", colour: exploredColour.opacity(0.5), text: "Explored")]
        if let fresh = explored.fresh, !fresh.shape.areas.isEmpty {
            let when = Landgrab.freshLabel(fresh, today: explored.today)
            let day = ["Today", "Yesterday"].contains(when) ? when.lowercased() : "on \(when)"
            key.append(.init(id: "fresh", colour: freshColour, text: "New \(day)"))
        }
        return key
    }

    // MARK: People and places

    @ViewBuilder
    private var parts: some View {
        if !explored.people.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "Everyone\u{2019}s part")
                LandgrabParts(explored: explored)
                ReadSays(text: "Parts overlap, since a walk together counts for everyone on it.", identifier: "landgrab-overlap")
            }
        }
    }

    @ViewBuilder
    private var places: some View {
        if !explored.places.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "Where")
                ForEach(Array(explored.places.enumerated()), id: \.element.id) { index, item in place(item, index: index) }
                if explored.otherPlaces > 0 {
                    ReadSays(text: explored.otherPlaces == 1 ? "And 1 smaller spot on the way." : "And \(explored.otherPlaces) smaller spots on the way.",
                             identifier: "landgrab-other-places")
                }
            }
        }
    }

    private func place(_ place: LandgrabPlace, index: Int) -> some View {
        let name = placeName(place), detail = Landgrab.placeDetail(place, today: explored.today)
        return Button {
            SRHaptic.tap()
            fly(to: place.id)
            toMap()
        } label: {
            SRStopRow(stop: SRStop(mark: .symbol(place.home ? "house.fill" : "mappin", Landgrab.hue), title: name, detail: detail,
                                   figure: Landgrab.area(place.km2), titleLines: 2, detailLines: 2, tint: Landgrab.hue.onPage))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, Landgrab.spokenArea(place.km2), detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows it on the map")
        .accessibilityIdentifier("landgrab-place-\(index)")
    }

    private func placeName(_ place: LandgrabPlace) -> String {
        names.name(place) ?? Landgrab.placeFallback(place)
    }
}
