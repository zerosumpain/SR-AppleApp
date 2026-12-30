import SwiftUI

// Home, drawn: one sentence about you, the family round the house, and one
// line that leaves the house, runs down through what needs you today, and on
// into your body.
//
// What it says is decided elsewhere, in pure code with tests of its own:
// `HomeLine` picks the words and the stops, `HomeBody` the ones under them,
// `HomeOrbitLayout` finds room for the faces and names. These views gather the
// facts and draw. Nothing here is in a box: the line is what holds the page
// together, so it is one path from the house to the last stop, measured from
// where those things really landed (`SRLineAnchors`) rather than from sums that
// a larger text size breaks.

// MARK: - The page

struct HomeLinePage: View {
    let health: TodayHealth?
    let rings: ActivityRingsStore.Rings?
    let news: TodayNews?
    @ObservedObject var family: FamilyStore
    @ObservedObject var flows: FlowAttentionStore
    /// Whether this person has a family to draw at all.
    let hasFamily: Bool
    /// The owner's morning report exists for this person.
    let hasReport: Bool
    /// The boards have answered once: only then is "nothing" the truth.
    let settled: Bool
    let live: Bool
    let shows: (HomeInsight.Source) -> Bool
    let urgent: SiteAlert?
    let openUrgent: (SiteAlert) -> Void
    let dismissUrgent: (SiteAlert) -> Void
    let openFamily: () -> Void
    let openPerson: (String) -> Void
    let open: (HomeStop) -> Void
    /// What the site and this phone know about your body, for the line's tail.
    let tail: HomeBody.Facts
    let openBody: (HomeBody.Stop) -> Void

    // Read through `HomeFacts`; observed here so the page redraws with them.
    @ObservedObject private var steps = FamilyStepsStore.shared
    @ObservedObject private var tasks = FamilyTasksStore.shared
    @ObservedObject private var forecast = FamilyForecastStore.shared
    @ObservedObject private var corrections = JourneyCorrections.shared
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var weather = TripWeatherStore.shared
    @ObservedObject private var daydream = DaydreamStore.shared
    @ObservedObject private var waiting = WaitingStore.shared
    @ObservedObject private var messages = FamilyMessagesStore.shared
    @ObservedObject private var research = ResearchNewStore.shared
    @EnvironmentObject private var games: GamesStore
    /// The day the morning report was last opened: it leaves the line then.
    @AppStorage(HomeLine.reportKey) private var reportRead = ""

    var body: some View {
        // Once a minute: "leave at 16:32" becomes "Now" on its own.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            page(now: context.date)
        }
    }

    private func page(now: Date) -> some View {
        let view = hasFamily ? family.view : nil
        let facts = HomeFacts.gather(now: now, health: health, rings: rings, news: news, household: view, flows: flows, games: games)
        let stops = HomeLine.stops(facts, report: hasReport && HomeLine.reportWaiting(now: now, read: reportRead), shows: shows)
        let sentence = HomeLine.sentence(facts, name: family.view?.people.first(where: \.isSelf)?.name,
                                         household: HomeFacts.household(view),
                                         quiet: settled && stops.allSatisfy(\.later), shows: shows)
        // Under the day, so it waits for the day: anything drawn before the
        // boards have answered would be pushed down as they do.
        let body = settled ? HomeBody.stops(HomeFacts.body(tail, health: health, facts: facts), shows: shows) : []
        let drawn = settled || !stops.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                SRSearchButton()
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                HomeLead(sentence: sentence, urgent: urgent, open: openUrgent, dismiss: dismissUrgent)
                    .padding(.horizontal, 24)
                if hasFamily {
                    HomeOpenOrbit(store: family, now: now, live: live, open: openFamily, openPerson: openPerson)
                        .padding(.horizontal, HomeOpenOrbit.margin)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .srPoster(0, foot: hasFamily ? 12 : 0)
            HomeStopList(stops: stops, door: waiting.door, settled: settled, faces: FamilyFaces(view: view), open: open)
                .padding(.top, hasFamily ? 0 : 20)
                .srPoster(1, room: drawn ? 8 : 0, foot: drawn ? 8 : 0)
            if !body.isEmpty {
                HomeBodyList(stops: body, open: openBody)
                    .srPoster(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .srLine([SR.Hue.family.onPage, SR.accent, SR.Hue.trips.onPage], urgent: urgent != nil)
    }
}

// MARK: - The sentence

/// The top of Home, in words — or, while something is urgent, that and
/// nothing else. One height for three lines either way, so an ordinary day's
/// sentence arriving moves nothing under it.
private struct HomeLead: View {
    let sentence: LineSentence
    let urgent: SiteAlert?
    let open: (SiteAlert) -> Void
    let dismiss: (SiteAlert) -> Void
    @ScaledMetric(relativeTo: .title2) private var height: CGFloat = 116

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let urgent {
                Button { open(urgent) } label: {
                    Text(urgent.title)
                        .font(SRType.rounded(25, .heavy, .title2))
                        .foregroundStyle(SR.error)
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Urgent: \(urgent.title)")
                .accessibilityHint("Opens the alert")
                .accessibilityIdentifier("today-urgent")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { actions(urgent) }
                    VStack(alignment: .leading, spacing: 10) { actions(urgent) }
                }
            } else {
                SRLead(sentence: sentence, identifier: "home-sentence")
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-hero")
    }

    @ViewBuilder
    private func actions(_ alert: SiteAlert) -> some View {
        Button { open(alert) } label: { SRAnswer(title: "See the alert", ink: SR.paper, fill: SR.error) }
            .buttonStyle(SRPressStyle())
            // The title above is the same button, and says more.
            .accessibilityHidden(true)
        Button { dismiss(alert) } label: { SRAnswer(title: "Dismiss") }
            .buttonStyle(SRPressStyle())
            .accessibilityLabel("Dismiss urgent alert")
            .accessibilityIdentifier("today-urgent-dismiss")
    }
}

// MARK: - The family

/// The Orbit with no box round it: the house in the middle, everyone else at
/// their distance and direction (north up, as on the Family tab), each with
/// their name and where they are beside them. A tap on somebody opens their
/// page (John, 2026-12-27), and a tap anywhere else opens Family.
private struct HomeOpenOrbit: View {
    @ObservedObject var store: FamilyStore
    let now: Date
    let live: Bool
    let open: () -> Void
    let openPerson: (String) -> Void
    @ObservedObject private var places = PlaceNamer.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .body) private var scaledFace: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var scaledName: CGFloat = 15

    static let margin: CGFloat = 12
    /// A picture grows only so far with the text size: VoiceOver and the
    /// Family tab carry it past there.
    private var face: CGFloat { min(scaledFace, 50) }
    private var nameSize: CGFloat { min(scaledName, 20) }
    private var sunSize: CGFloat { face * 1.15 }

    var body: some View {
        let model = store.view.flatMap { FamilyOrbitModel.make(view: $0, watch: $0.watch, now: now) }
        VStack(spacing: 0) {
            GeometryReader { geo in
                picture(model, size: geo.size)
            }
            // A share of the screen, so the whole page fits on it with a full
            // day's stops: less on a small phone, never more than it needs.
            .containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.37, 210), 280) }
            // A line kept whether or not it says anything: the stops below
            // must not move when somebody stops sharing.
            Text(aside(model) ?? " ")
                .font(.system(size: nameSize - 2))
                .foregroundStyle(SR.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // Clear of the line, which is on the left by now.
                .padding(.leading, 90)
                .padding(.trailing, 24 - Self.margin)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .allowsHitTesting(false)
                .accessibilityHidden(aside(model) == nil)
        }
        // Behind the faces, not round them, so a tap is a face's or this and
        // never argued over.
        .background {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    SRHaptic.tap()
                    open()
                }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityIdentifier("today-family")
    }

    /// Who the picture leaves out, or why there is nobody in it.
    private func aside(_ model: FamilyOrbitModel?) -> String? {
        guard let model else { return store.loaded ? "Nobody is sharing a place yet" : "Finding everyone…" }
        let names = model.missing.map(HomeFacts.first)
        switch names.count {
        case 0: return nil
        case 1: return "\(names[0]) isn’t sharing"
        case 2: return "\(names[0]) and \(names[1]) aren’t sharing"
        default: return "\(names.count) people aren’t sharing"
        }
    }

    @ViewBuilder
    private func picture(_ model: FamilyOrbitModel?, size: CGSize) -> some View {
        let frame = HomeOrbitLayout.Frame(size: size, face: face, sun: sunSize,
                                          end: CGPoint(x: SRLine.rail - Self.margin, y: size.height + 50))
        let people = model?.people ?? []
        let words = Dictionary(people.map { ($0.subject, where_($0)) }, uniquingKeysWith: { a, _ in a })
        let placed = HomeOrbitLayout.place(faces(model, words: words), in: frame)
        let spots = Dictionary(placed.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let colours = SR.PersonHue.assign((store.view?.people ?? []).map(\.subject))
        let far = model.map { FamilyOrbitMath.ringLabel($0.outer) }
        let scale = far.map { HomeOrbitLayout.scale(scaleSize($0), spots: placed, in: frame) }
        ZStack {
            HomeOrbitRings(frame: frame, dark: scheme == .dark, gap: scale, target: poster?.target ?? []).equatable()
            if let far, let scale { ringScale(far, at: scale) }
            tails(people, spots: spots, colours: colours, frame: frame)
            sun(model)
                .position(frame.centre)
            ForEach(people) { person in
                if let spot = spots[person.subject] {
                    if let label = spot.label {
                        name(person, place: words[person.subject] ?? "", trailing: spot.trailing)
                            .frame(width: label.width, height: label.height, alignment: spot.trailing ? .trailing : .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { show(person) }
                            .position(x: label.midX, y: label.midY)
                    }
                    // The battery only when it is about to matter.
                    Button { show(person) } label: {
                        OrbitPlanet(person: person, colour: colours[person.subject] ?? SR.accent, size: spot.size, live: live,
                                    batteryUpTo: 20)
                            // A finger's worth, however small the face is drawn.
                            .frame(minWidth: SR.tapTarget, minHeight: SR.tapTarget)
                            .contentShape(Circle())
                    }
                    .buttonStyle(SRPressStyle())
                    .accessibilityLabel(model?.spoken(person) ?? person.name)
                    .accessibilityHint("Opens their page")
                    .accessibilityIdentifier("orbit-\(person.subject)")
                    .position(spot.centre)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-orbit")
    }

    private func show(_ person: FamilyOrbitModel.Person) {
        SRHaptic.tap()
        openPerson(person.subject)
    }

    private func sun(_ model: FamilyOrbitModel?) -> some View {
        SRHouseMark(symbol: model?.centredOnHome == false ? "location.fill" : "house.fill", size: sunSize)
            // The line starts here, and the page's light is behind it.
            .srLineStart()
            .srLampHere()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// How far away the outer ring is (John, 2026-12-22: "show the distance of
    /// the furthest 'ring' away"), written on the ring as a map writes a
    /// contour's height.
    private func ringScale(_ far: String, at rect: CGRect) -> some View {
        Text(far)
            .font(.system(size: scaleType, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(SR.inkMuted)
            .lineLimit(1)
            .fixedSize()
            .position(x: rect.midX, y: rect.midY)
            .allowsHitTesting(false)
            .accessibilityLabel("The outer ring is \(far) away")
            .accessibilityIdentifier("orbit-scale")
    }

    private var scaleType: CGFloat { max(12, nameSize - 3) }

    private func scaleSize(_ far: String) -> CGSize {
        let font = UIFont.systemFont(ofSize: scaleType, weight: .bold)
        return CGSize(width: width(far, font) * 1.08 + 10, height: font.lineHeight)
    }

    private func name(_ person: FamilyOrbitModel.Person, place: String, trailing: Bool) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 0) {
            Text(title(person))
                .font(.system(size: nameSize, weight: .bold, design: .rounded))
                .foregroundStyle(SR.ink)
            Text(place)
                .font(.system(size: nameSize - 2))
                .foregroundStyle(SR.inkSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        // The face says all of this, and more, to VoiceOver.
        .accessibilityHidden(true)
    }

    private func title(_ person: FamilyOrbitModel.Person) -> String {
        person.isSelf ? "You" : HomeFacts.first(person.name)
    }

    /// "Station Road", "Home", "2 h ago", "School", "3.4 km". The icon on the
    /// face says how somebody is moving, so the words say where they have got
    /// to; how, only until the phone has a name for it.
    private func where_(_ person: FamilyOrbitModel.Person) -> String {
        if let moving = person.moving {
            if let at = store.view?.people.first(where: { $0.subject == person.subject })?.position,
               let name = places.name(lat: at.lat, lon: at.lon) {
                // The street without its town: there is room for one of them.
                return name.components(separatedBy: ", ").first ?? name
            }
            return moving.onTrain ? "On the train" : moving.mode == "walking" ? "Out walking"
                : moving.mode == "vehicle" ? "Travelling" : "On the move"
        }
        if person.atHome { return "Home" }
        if person.stale, let raw = store.view?.people.first(where: { $0.subject == person.subject })?.lastSeenAt,
           let seen = FamilyPerson.isoDate(raw) {
            return HomeLine.ago(now.timeIntervalSince(seen))
        }
        return person.place ?? FamilyOrbitMath.formatKm(person.km)
    }

    private func faces(_ model: FamilyOrbitModel?, words: [String: String]) -> [HomeOrbitLayout.Face] {
        guard let model else { return [] }
        let bold = UIFont.systemFont(ofSize: nameSize, weight: .bold), plain = UIFont.systemFont(ofSize: nameSize - 2)
        return model.people.map { person -> HomeOrbitLayout.Face in
            let r = FamilyOrbitMath.radius(km: person.km, maxKm: model.outer)
            let wide = max(width(title(person), bold), width(words[person.subject] ?? "", plain))
            return .init(id: person.subject, x: r * sin(person.bearing), y: -r * cos(person.bearing), atHome: person.atHome,
                         // Rounded is a little wider than what is measured; a
                         // long place name shrinks, then is cut.
                         label: CGSize(width: min(wide * 1.08 + 2, nameSize * 7.5), height: bold.lineHeight + plain.lineHeight))
        }
    }

    private func width(_ text: String, _ font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    /// The last twenty minutes behind anybody on the move, ending where they
    /// are drawn.
    private func tails(_ people: [FamilyOrbitModel.Person], spots: [String: HomeOrbitLayout.Spot], colours: [String: Color],
                       frame: HomeOrbitLayout.Frame) -> some View {
        Canvas { context, _ in
            for person in people where person.tail.count > 1 {
                guard let spot = spots[person.subject] else { continue }
                let colour = colours[person.subject] ?? SR.accent
                let points = person.tail.dropLast().map {
                    CGPoint(x: frame.centre.x + $0.x * frame.radii.width, y: frame.centre.y + $0.y * frame.radii.height)
                }
                guard let start = points.first else { continue }
                var path = Path()
                path.move(to: start)
                for point in points.dropFirst() { path.addLine(to: point) }
                path.addLine(to: spot.centre)
                context.stroke(path, with: .linearGradient(Gradient(colors: [colour.opacity(0), colour.opacity(0.85)]),
                                                           startPoint: start, endPoint: spot.centre),
                               style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Three quiet rings. Only the outer one says how far away it is: this picture
/// is for who and roughly how far, and the Family tab has every ring's.
private struct HomeOrbitRings: View, Equatable {
    let frame: HomeOrbitLayout.Frame
    let dark: Bool
    /// Where the outer ring's distance is written: the ring breaks for it.
    let gap: CGRect?
    /// On a poster, the ground inside each ring, outermost first.
    var target: [Color] = []

    private static let shares: [CGFloat] = [0.27, 0.63, 1]

    private func ring(_ share: CGFloat) -> Path {
        let w = frame.radii.width * share, h = frame.radii.height * share
        return Path(ellipseIn: CGRect(x: frame.centre.x - w, y: frame.centre.y - h, width: w * 2, height: h * 2))
    }

    var body: some View {
        Canvas { context, _ in
            for (share, tone) in zip(Self.shares.reversed(), target) {
                context.fill(ring(share), with: .color(tone))
            }
            for (index, share) in Self.shares.enumerated() {
                let ring = ring(share)
                var context = context
                if share == 1, let gap { context.clip(to: Path(gap), options: .inverse) }
                context.stroke(ring, with: .color(SR.ink.opacity(dark ? 0.18 : 0.13)),
                               style: StrokeStyle(lineWidth: 1, dash: index == 1 ? [3, 5] : []))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - The stops

private struct HomeStopList: View {
    let stops: [HomeStop]
    /// The way to Actions, under whatever the day has. Only the owner has one.
    let door: HomeStop?
    let settled: Bool
    let faces: FamilyFaces
    let open: (HomeStop) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(stops) { stop in
                HomeStopRow(stop: stop, faces: faces) { open(stop) }
            }
            // The end of a day with nothing on it. Said only once the boards
            // have answered: before that nobody knows.
            if stops.isEmpty && settled {
                HomeStopRow(stop: .init(id: "calm", source: .calm, title: "Nothing needs you", detail: "It will be here when something does",
                                        when: .now, tone: .good), faces: faces, action: nil)
            }
            if let door, settled || !stops.isEmpty {
                HomeStopRow(stop: door, faces: faces) { open(door) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-line")
    }
}

/// One stop: its mark on the line — a face when it is somebody's — what it
/// is, a word more, and when.
struct HomeStopRow: View {
    let stop: HomeStop
    let faces: FamilyFaces
    let action: (() -> Void)?

    var body: some View {
        if let action {
            Button {
                SRHaptic.tap()
                action()
            } label: { SRStopRow(stop: drawn) }
                // Not the press style: it shrinks the row, and the line is
                // drawn to where the row's mark is.
                .buttonStyle(.plain)
                .accessibilityLabel(stop.spoken)
                .accessibilityIdentifier("home-stop-\(stop.id)")
        } else {
            SRStopRow(stop: drawn)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stop.spoken)
                .accessibilityIdentifier("home-stop-\(stop.id)")
        }
    }

    private var drawn: SRStop {
        let hue = stop.source.map { HomeInsightRow.hue($0) } ?? .daydream
        let colour = stop.tone == .plain ? hue.onPage : stop.tone.colour
        let mark: SRStopMark
        if let subject = stop.subject {
            mark = .face(id: subject, subject: subject, name: subject, faces: faces)
        } else {
            mark = stop.later || stop.source == .calm ? .ring(colour) : .dot(colour)
        }
        return SRStop(mark: mark, title: stop.title, detail: stop.detail, figure: stop.trailing,
                      figureColour: stop.tone == .plain && stop.source != .trip ? SR.ink : colour, later: stop.later)
    }
}

extension HomeInsight.Tone {
    /// As ink on the page.
    var colour: Color {
        switch self {
        case .good: return SR.good
        case .warn: return SR.warn
        case .bad: return SR.error
        case .plain: return SR.ink
        }
    }
}

// MARK: - The tail

/// Where the line runs on to once today is done with: last night, today and
/// the week, in your own body. Each opens its page.
private struct HomeBodyList: View {
    let stops: [HomeBody.Stop]
    let open: (HomeBody.Stop) -> Void

    var body: some View {
        VStack(spacing: 0) {
            SRLineHeading(text: "Your body")
            ForEach(stops) { stop in
                Button {
                    SRHaptic.tap()
                    open(stop)
                } label: { SRStopRow(stop: stop.drawn) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(stop.spoken)
                    .accessibilityIdentifier("home-body-\(stop.id)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-body")
    }
}

extension HomeBody.Stop {
    /// As it is drawn wherever the line reaches your body: here, and all down
    /// the Health tab.
    var drawn: SRStop {
        // The rings are their own mark: under the figure they would be said twice.
        var mark = SRStopMark.symbol(symbol, hue), picture = trend
        if case .goals(let shares)? = trend {
            mark = .goals(shares)
            picture = nil
        }
        let colour = tone == .plain ? hue.onPage : tone.colour
        return SRStop(mark: mark, title: title, detail: detail, figure: figure,
                      figureColour: tone == .plain ? SR.ink : colour, trend: picture, trendColour: colour, tint: hue.onPage)
    }

    private var hue: SR.Hue {
        switch kind {
        case .sleep: return .daydream
        case .recovery, .hrv, .heart, .week: return .health
        case .rings: return .rings
        case .steps: return .steps
        }
    }

    private var symbol: String {
        switch kind {
        case .sleep: return "bed.double.fill"
        case .recovery: return "battery.75percent"
        case .hrv: return "waveform.path"
        case .heart: return "heart.fill"
        case .rings: return "flame.fill"
        case .steps: return "figure.walk"
        case .week: return "figure.run"
        }
    }
}
