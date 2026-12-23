import CoreLocation
import MapKit
import SwiftUI

// Planning a route. What is wanted is the sentence at the top, which changes as
// it is filled in; the page's line leaves the map; and each thing that can be
// asked for is a stop with its control on it. Then up to three come back, and
// the one picked says what it would be for you before it is kept.

/// `POST api/native/health/routes/plan`, once Plan is pressed and not before.
struct PlanRouteScreen: View {
    @EnvironmentObject private var router: Router
    @StateObject private var planner = RoutePlanner()
    @StateObject private var past = ReadStore<ActivitiesPage>(ReadPath.past)
    @State private var placing = Pin.start
    @State private var name = ""
    /// The map is open full screen, where it can be moved about.
    @State private var roaming = false
    /// Coming back to this page asks nothing again: the distance would go back
    /// to the suggested one.
    @State private var opened = false
    /// The one picked, once it is among your own.
    @State private var saved: RouteRef?
    @FocusState private var typing: Field?

    /// What a tap on the map places.
    enum Pin { case start, finish }
    private enum Field { case words, name }

    private let hue = SR.Hue.trips

    var body: some View {
        let beside = RouteBeside(past.value)
        ReadPage(title: planner.plan == nil ? "Plan a route" : "Pick one", ramp: [hue.onPage], identifier: "plan") {
            head(beside.log).srPoster(0)
            if let plan = planner.plan {
                options(plan, beside.log).srPoster(1, room: 10, foot: 8)
                if let one = planner.chosenCandidate {
                    keep(one).srPoster(2, foot: 8)
                    more(one, beside).srPoster(3, foot: 8)
                }
            } else {
                place.srPoster(1, room: 10, foot: 8)
                form(beside.log).srPoster(2, foot: 8)
                go.srPoster(3, room: 10, foot: 8)
            }
        }
        // What came back is another page, and starts at its own top.
        .id(planner.plan == nil)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            if planner.plan != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Change") { planner.clearPlan() }
                }
            }
        }
        .sheet(isPresented: $roaming) { wide }
        .alert("Route planner", isPresented: Binding(
            get: { planner.error != nil },
            set: { if !$0 { planner.error = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(planner.error ?? "")
        }
        .onChange(of: planner.shape) { _, shape in placing = shape == .toPlace && planner.finish == nil ? .finish : .start }
        .task {
            guard !opened else { return }
            async let others: Void = past.load()
            await planner.locate()
            await planner.suggest()
            await others
            // Left half way through, it has not been asked.
            if !Task.isCancelled { opened = true }
        }
        .readThen($saved) { ref in
            router.pop(on: .health)
            router.push(ref, on: .health)
        }
    }

    // MARK: What is wanted

    private var ask: RouteLine.Ask {
        RouteLine.Ask(sport: planner.sport.rawValue, loop: planner.shape == .loop, km: planner.distanceKm,
                      ground: RouteLine.Ground(rawValue: planner.climb.rawValue),
                      from: planner.start == nil ? nil : planner.startLabel,
                      to: planner.finish == nil ? nil : (planner.finishLabel ?? "the pin"),
                      finding: planner.busy == .locating)
    }

    private func sentence(_ log: RouteLine.Log) -> LineSentence {
        guard let plan = planner.plan else { return RouteLine.asking(ask, log) }
        return RouteLine.planned(plan.candidates.map { $0.distanceM }, loop: planner.shape == .loop)
    }

    private func head(_ log: RouteLine.Log) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if planner.plan == nil {
                SRChipStrip(chips: RouteSport.chips, selected: planner.sport.rawValue, identifier: "plan-sport") { chip in
                    if let sport = RouteSport(rawValue: chip.id) { pick(sport) }
                }
            }
            ReadTop(sentence: sentence(log), identifier: "plan-sentence")
            VStack(alignment: .leading, spacing: 0) {
                PlanMap(planner: planner, placing: placing)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityIdentifier("plan-map")
                    .overlay(alignment: .topTrailing) { widen }
                    .srLineStart(.bottom)
                    .srLampHere()
                Color.clear.frame(height: ReadDraw.sweep)
            }
            .padding(.horizontal, SRLine.trailing)
        }
    }

    private func pick(_ sport: RouteSport) {
        guard sport != planner.sport else { return }
        planner.sport = sport
        Task { await planner.suggest() }
    }

    // MARK: The map, full screen

    private var widen: some View {
        Button {
            SRHaptic.tap()
            roaming = true
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(SR.ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(SR.paper))
                .padding(8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open the map full screen")
        .accessibilityIdentifier("plan-map-open")
    }

    private var wide: some View {
        NavigationStack {
            PlanMap(planner: planner, placing: placing, roams: true)
                .ignoresSafeArea(edges: .bottom)
                .safeAreaInset(edge: .top, spacing: 0) {
                    if planner.plan == nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(RouteLine.pins(ask, finish: placing == .finish).heldTogether)
                                .font(SR.Text.secondary(14))
                                .foregroundStyle(SR.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if !ask.loop { ends }
                        }
                        .padding(.horizontal, SRLine.trailing)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SR.paper)
                    }
                }
                .navigationTitle(planner.plan == nil ? "Where from" : ask.loop ? "The way round" : "The way there")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { roaming = false }
                            .accessibilityIdentifier("plan-map-done")
                    }
                }
        }
    }

    private var ends: some View {
        Picker("A tap on the map places", selection: $placing) {
            Text("Start").tag(Pin.start)
            Text("Finish").tag(Pin.finish)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("plan-placing")
    }

    // MARK: Where, and in your own words

    private var place: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadPicture(symbol: "mappin.and.ellipse", hue: hue, title: ask.loop ? "Where from" : "Where from, and where to",
                        detail: RouteLine.pins(ask, finish: placing == .finish)) {
                if !ask.loop { ends }
            }
            words
        }
    }

    private var words: some View {
        let blank = planner.request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let reading = planner.busy == .reading, off = blank || planner.busy != nil
        return ReadPicture(symbol: "text.cursor", hue: hue, title: "In your own words",
                           detail: "This only fills in what is below. Nothing is planned until you press Plan") {
            TextField("8 km hilly loop from the station", text: $planner.request, axis: .vertical)
                .lineLimit(1...3)
                .submitLabel(.go)
                .onSubmit(read)
                .focused($typing, equals: .words)
                .modifier(RouteField(lit: typing == .words))
                .accessibilityLabel("The route in your own words")
                .accessibilityIdentifier("plan-request")
            Button(action: read) {
                SRAnswer(title: "Read it", icon: "text.bubble", busy: reading)
            }
            .buttonStyle(SRPressStyle())
            .disabled(off)
            .opacity(off && !reading ? 0.45 : 1)
            .accessibilityIdentifier("plan-read")
            ForEach(planner.reading, id: \.self) { line in
                Text(RouteLine.theirs(line).heldTogether)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func read() {
        typing = nil
        Task { await planner.interpret() }
    }

    // MARK: Or a thing at a time

    private func form(_ log: RouteLine.Log) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "Or a thing at a time")
            shape
            if ask.loop { distance(log) }
            hills(log)
            SRLineRow(mark: .symbol("arrow.uturn.backward", hue), tint: hue.onPage) {
                Toggle(isOn: $planner.allowOutAndBack) {
                    SRStopWords(title: "Out and back", detail: "Let it come back the way it went where that is the better way",
                                titleLines: 2, detailLines: 12)
                }
                .tint(SR.accent)
                .accessibilityIdentifier("plan-back")
            }
        }
    }

    private var shape: some View {
        ReadPicture(symbol: ask.loop ? "arrow.triangle.2.circlepath" : "arrow.left.arrow.right", hue: hue, title: "What shape",
                    detail: ask.loop ? "Round and back to where it starts" : "From one place to another, and as long as the ground between them") {
            Picker("Shape", selection: $planner.shape) {
                ForEach(RoutePlanner.Shape.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("plan-shape")
        }
    }

    private func distance(_ log: RouteLine.Log) -> some View {
        let far = RouteLine.short(planner.distanceKm)
        return ReadPicture(symbol: "ruler.fill", hue: hue, title: "How far",
                           detail: RouteLine.asked(ask, log, words: planner.suggestion, suggested: planner.suggestedKm), figure: far) {
            Stepper("How far", value: $planner.distanceKm, in: 0.5...100, step: planner.distanceKm < 10 ? 0.5 : 1)
                .labelsHidden()
                .accessibilityLabel("How far")
                .accessibilityValue(far)
                .accessibilityIdentifier("plan-distance")
        }
    }

    private func hills(_ log: RouteLine.Log) -> some View {
        ReadPicture(symbol: "mountain.2.fill", hue: .wildmind, title: "How hilly",
                    detail: RouteLine.hills(planner.climb.gainPerKm, planner.sport.rawValue, log)) {
            Picker("Climb", selection: $planner.climb) {
                ForEach(RoutePlanner.Climb.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("plan-climb")
            if planner.climb != .any {
                Toggle(isOn: $planner.steady) {
                    Text("Spread the climbing evenly")
                        .font(SR.Text.secondary(15))
                        .foregroundStyle(SR.ink)
                }
                .tint(SR.accent)
                .accessibilityIdentifier("plan-steady")
            }
        }
    }

    // MARK: Plan it

    private var go: some View {
        let planning = planner.busy == .planning, words = RouteLine.ready(ask, planning: planning)
        return ReadPicture(symbol: "flag.fill", hue: hue, title: words.title, detail: words.detail) {
            Button(action: plan) {
                SRAnswer(title: "Plan", icon: "point.topleft.down.to.point.bottomright.curvepath", ink: SR.paper, fill: SR.accent, busy: planning)
            }
            .buttonStyle(SRPressStyle())
            .disabled(!planner.canPlan)
            .opacity(planner.canPlan || planning ? 1 : 0.45)
            .accessibilityIdentifier("plan-go")
        }
    }

    private func plan() {
        SRHaptic.tap()
        typing = nil
        Task { await planner.planRoute() }
    }

    // MARK: What came back

    private func options(_ plan: RoutePlan, _ log: RouteLine.Log) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(plan.candidates) { option($0, log) }
            // What it says of one place to another is about a loop.
            if ask.loop, let why = plan.rationale.first { ReadSays(text: RouteLine.theirs(why), identifier: "plan-why") }
            SRLineRow(mark: nil) {
                Button {
                    SRHaptic.tap()
                    planner.clearPlan()
                } label: {
                    SRAnswer(title: "Change what I asked for", icon: "slider.horizontal.3")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("plan-change")
                Spacer(minLength: 0)
            }
        }
    }

    /// The one picked is ticked, and is the one drawn in the accent on the map.
    private func option(_ one: RouteCandidate, _ log: RouteLine.Log) -> some View {
        let picked = one.rank == planner.chosenCandidate?.rank, title = "Option \(one.rank)", figure = RouteLine.far(one.distanceM)
        let detail = RouteLine.option(measured(one), log, score: one.score, notes: one.notes)
        return Button {
            SRHaptic.tap()
            planner.chosen = one.rank
        } label: {
            SRStopRow(stop: SRStop(mark: picked ? .symbol("checkmark", hue) : .ring(hue.onPage), title: title, detail: detail, figure: figure,
                                   detailLines: 12, tint: hue.onPage))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReadWords.spoken(title, figure, detail))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("plan-candidate-\(one.rank)")
    }

    private func measured(_ one: RouteCandidate) -> RouteLine.Route {
        RouteLine.Route(sport: planner.sport.rawValue, metres: one.distanceM, climb: one.ascentM, seconds: one.durationS > 0 ? one.durationS : nil)
    }

    private func keep(_ one: RouteCandidate) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "Keep it")
            ReadPicture(symbol: "square.and.arrow.down", hue: hue, title: "Option \(one.rank)", detail: "Under a name of its own, if you give it one") {
                TextField(planner.defaultName(for: one), text: $name)
                    .submitLabel(.done)
                    .focused($typing, equals: .name)
                    .modifier(RouteField(lit: typing == .name))
                    .accessibilityLabel("Name")
                    .accessibilityIdentifier("plan-name")
                Button(action: save) {
                    SRAnswer(title: "Save this route", icon: "checkmark", ink: SR.paper, fill: SR.accent, busy: planner.busy == .saving)
                }
                .buttonStyle(SRPressStyle())
                .disabled(planner.busy != nil)
                .accessibilityIdentifier("plan-save")
            }
        }
    }

    private func save() {
        SRHaptic.tap()
        typing = nil
        Task { saved = await planner.save(name: name) }
    }

    /// The ground on the one picked, and what it would be for you.
    private func more(_ one: RouteCandidate, _ beside: RouteBeside) -> some View {
        let way = RouteWay(route: one.route, metres: one.distanceM)
        return VStack(alignment: .leading, spacing: 0) {
            if way.trace.drawable {
                SRLineHeading(text: "More about option \(one.rank)")
                // Another one is another picture, and nothing on it is touched.
                RouteGround(way: way).id(one.rank)
                if let hardest = way.hardest { RouteSaid(stop: hardest, hue: .wildmind, symbol: "mountain.2.fill") }
            }
            RouteForYou(route: measured(one), beside: beside, from: planner.start, loops: way.loops)
        }
    }
}

/// Somewhere to type, on the line.
private struct RouteField: ViewModifier {
    let lit: Bool

    func body(content: Content) -> some View {
        content
            .font(SR.Text.body())
            .foregroundStyle(SR.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: SR.tapTarget + 4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SR.surface))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(lit ? SR.accent : SR.line, lineWidth: 1))
    }
}

// MARK: - The map

/// Where it starts and finishes, and once planned every one that came back: the
/// one picked in the accent, the others quiet beneath it.
///
/// On the page it zooms and takes a tap, and leaves a drag to the page, which
/// would stop scrolling under it. `roams` is the same map full screen, where it
/// can be moved about.
struct PlanMap: View {
    @ObservedObject var planner: RoutePlanner
    let placing: PlanRouteScreen.Pin
    var roams = false
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: roams ? MapInteractionModes.all : .zoom) {
                if let plan = planner.plan {
                    ForEach(plan.candidates.filter { $0.rank != planner.chosenCandidate?.rank }) { one in
                        MapPolyline(coordinates: one.coordinates)
                            .stroke(SR.inkMuted.opacity(0.55), lineWidth: 3)
                    }
                    if let one = planner.chosenCandidate {
                        MapPolyline(coordinates: one.coordinates)
                            .stroke(SR.accent, lineWidth: 4)
                    }
                }
                if let start = planner.start {
                    Annotation("Start", coordinate: start, anchor: .center) { PlanPin(fill: SR.good) }
                        .annotationTitles(.hidden)
                }
                if planner.shape == .toPlace, let finish = planner.finish {
                    Annotation("Finish", coordinate: finish, anchor: .center) { PlanPin(fill: SR.ink) }
                        .annotationTitles(.hidden)
                }
            }
            .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
            .onTapGesture { point in
                // Pins move only while the form is open; a plan on screen is
                // being compared, and a stray tap must not invalidate it.
                guard planner.plan == nil, let at = proxy.convert(point, from: .local) else { return }
                SRHaptic.tap()
                if placing == .finish && planner.shape == .toPlace {
                    planner.finish = at
                    planner.finishLabel = "the pin"
                } else {
                    planner.start = at
                    planner.startLabel = "the pin"
                }
            }
        }
        .onAppear(perform: aim)
        .onChange(of: planner.plan?.candidates.count) { _, _ in aim() }
        .onChange(of: planner.shape) { _, _ in aim() }
        .onChange(of: planner.start?.latitude) { _, _ in
            // On the page a tap is also how it is moved along. Full screen it
            // stays where a finger has put it.
            if !roams || !camera.positionedByUser { aim() }
        }
        .onChange(of: planner.finish?.latitude) { _, _ in
            if planner.finishLabel != "the pin" { aim() }
        }
    }

    /// Everything there is to see; or, for a start on its own, the streets
    /// round it, since one pin alone would be framed down to the rooftops.
    private func aim() {
        if planner.plan == nil, planner.shape == .loop || planner.finish == nil, let start = planner.start {
            camera = .region(MKCoordinateRegion(center: start, latitudinalMeters: 3000, longitudinalMeters: 3000))
        } else {
            camera = .automatic
        }
    }
}

private struct PlanPin: View {
    let fill: Color

    var body: some View {
        Circle()
            .fill(fill)
            .frame(width: 16, height: 16)
            .overlay(Circle().stroke(SR.paper, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
    }
}
