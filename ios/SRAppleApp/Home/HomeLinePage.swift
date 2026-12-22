import SwiftUI

// Home, drawn: one sentence about you, the family round the house, and one
// line that leaves the house and runs down through what needs you today.
//
// What it says is decided elsewhere, in pure code with tests of its own:
// `HomeLine` picks the words and the stops, `HomeOrbitLayout` finds room for
// the faces and names. These views gather the facts and draw. Nothing here is
// in a box: the line is what holds the page together, so it is one path from
// the house to the last stop, measured from where those things really landed
// (`HomeLineAnchors`) rather than from sums that a larger text size breaks.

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
    let open: (HomeStop) -> Void

    // Read through `HomeFacts`; observed here so the page redraws with them.
    @ObservedObject private var steps = FamilyStepsStore.shared
    @ObservedObject private var tasks = FamilyTasksStore.shared
    @ObservedObject private var forecast = FamilyForecastStore.shared
    @ObservedObject private var corrections = JourneyCorrections.shared
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var weather = TripWeatherStore.shared
    @ObservedObject private var daydream = DaydreamStore.shared
    @ObservedObject private var messages = FamilyMessagesStore.shared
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
        return VStack(alignment: .leading, spacing: 0) {
            HomeLead(sentence: sentence, urgent: urgent, open: openUrgent, dismiss: dismissUrgent)
                .padding(.horizontal, 24)
            if hasFamily {
                HomeOpenOrbit(store: family, now: now, live: live, open: openFamily)
                    .padding(.horizontal, HomeOpenOrbit.margin)
            }
            HomeStopList(stops: stops, settled: settled, faces: FamilyFaces(view: view), open: open)
                .padding(.top, hasFamily ? 0 : 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .backgroundPreferenceValue(HomeLineAnchors.self) { anchors in
            GeometryReader { geo in
                HomeThread(points: anchors.map { .init(at: geo[$0.anchor], later: $0.later, house: $0.house) },
                           alarmed: urgent != nil)
            }
        }
    }
}

// MARK: - The sentence

/// The top of Home, in words — or, while something is urgent, that and
/// nothing else. One height for three lines either way, so an ordinary day's
/// sentence arriving moves nothing under it.
private struct HomeLead: View {
    let sentence: HomeSentence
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
                words
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(sentence.spoken)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("home-sentence")
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today-hero")
    }

    @ViewBuilder
    private func actions(_ alert: SiteAlert) -> some View {
        Button { open(alert) } label: { pill("See the alert", ink: SR.paper, fill: SR.error) }
            .buttonStyle(SRPressStyle())
            // The title above is the same button, and says more.
            .accessibilityHidden(true)
        Button { dismiss(alert) } label: { pill("Dismiss", ink: SR.ink, fill: SR.surface) }
            .buttonStyle(SRPressStyle())
            .accessibilityLabel("Dismiss urgent alert")
            .accessibilityIdentifier("today-urgent-dismiss")
    }

    private func pill(_ title: String, ink: Color, fill: Color) -> some View {
        Text(title)
            .font(SR.Text.title(16))
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.horizontal, 20)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .contentShape(Capsule())
    }

    /// The runs as one text, so it wraps as a sentence.
    private var words: Text {
        sentence.runs.reduce(Text(verbatim: "")) { text, run in
            text + Text(verbatim: run.text)
                .font(SRType.rounded(25, run.weight == .plain ? .semibold : .heavy, .title2))
                .foregroundColor(colour(run.weight))
        }
    }

    private func colour(_ weight: HomeSentence.Weight) -> Color {
        switch weight {
        case .plain: return SR.inkSecondary
        case .strong: return SR.ink
        case .good: return SR.good
        case .bad: return SR.error
        }
    }
}

// MARK: - The family

/// The Orbit with no box round it: the house in the middle, everyone else at
/// their distance and direction (north up, as on the Family tab), each with
/// their name and where they are beside them. A tap anywhere opens Family.
private struct HomeOpenOrbit: View {
    @ObservedObject var store: FamilyStore
    let now: Date
    let live: Bool
    let open: () -> Void
    @Environment(\.colorScheme) private var scheme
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
                .accessibilityHidden(aside(model) == nil)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            SRHaptic.tap()
            open()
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
                                          end: CGPoint(x: HomeStopList.rail - Self.margin, y: size.height + 50))
        let people = model?.people ?? []
        let words = Dictionary(people.map { ($0.subject, where_($0)) }, uniquingKeysWith: { a, _ in a })
        let spots = Dictionary(HomeOrbitLayout.place(faces(model, words: words), in: frame).map { ($0.id, $0) },
                               uniquingKeysWith: { a, _ in a })
        let colours = SR.PersonHue.assign((store.view?.people ?? []).map(\.subject))
        ZStack {
            HomeOrbitRings(frame: frame, dark: scheme == .dark).equatable()
            tails(people, spots: spots, colours: colours, frame: frame)
            sun(model)
                .position(frame.centre)
            ForEach(people) { person in
                if let spot = spots[person.subject] {
                    if let label = spot.label {
                        name(person, place: words[person.subject] ?? "", trailing: spot.trailing)
                            .frame(width: label.width, height: label.height, alignment: spot.trailing ? .trailing : .leading)
                            .position(x: label.midX, y: label.midY)
                    }
                    // The battery only when it is about to matter.
                    OrbitPlanet(person: person, colour: colours[person.subject] ?? SR.accent, size: spot.size, live: live,
                                batteryUpTo: 20)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(model?.spoken(person) ?? person.name)
                        .accessibilityIdentifier("orbit-\(person.subject)")
                        .position(spot.centre)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-orbit")
    }

    private func sun(_ model: FamilyOrbitModel?) -> some View {
        ZStack {
            Circle()
                .fill(SR.Hue.family.gradient)
                .shadow(color: SR.Hue.family.glow.opacity(0.55), radius: 14)
            Image(systemName: model?.centredOnHome == false ? "location.fill" : "house.fill")
                .font(.system(size: sunSize * 0.38, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: sunSize, height: sunSize)
        // The line starts here.
        .anchorPreference(key: HomeLineAnchors.self, value: .center) { [.init(anchor: $0, later: false, house: true)] }
        .accessibilityHidden(true)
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

    /// "Out walking", "Home", "2 h ago", "School", "3.4 km".
    private func where_(_ person: FamilyOrbitModel.Person) -> String {
        if let moving = person.moving {
            return moving.mode == "walking" ? "Out walking" : moving.mode == "vehicle" ? "Travelling" : "On the move"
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

/// Three quiet rings. No distances on them: this picture is for who and
/// roughly how far, and the Family tab has the scale.
private struct HomeOrbitRings: View, Equatable {
    let frame: HomeOrbitLayout.Frame
    let dark: Bool

    var body: some View {
        Canvas { context, _ in
            for (index, share) in ([0.27, 0.63, 1] as [CGFloat]).enumerated() {
                let w = frame.radii.width * share, h = frame.radii.height * share
                let ring = Path(ellipseIn: CGRect(x: frame.centre.x - w, y: frame.centre.y - h, width: w * 2, height: h * 2))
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
    let settled: Bool
    let faces: FamilyFaces
    let open: (HomeStop) -> Void

    /// How far in from the edge the line runs.
    static let rail: CGFloat = 38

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
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-line")
    }
}

/// One stop: its mark on the line — a face when it is somebody's — what it
/// is, a word more, and when.
private struct HomeStopRow: View {
    let stop: HomeStop
    let faces: FamilyFaces
    let action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 60

    var body: some View {
        if let action {
            Button {
                SRHaptic.tap()
                action()
            } label: { row }
                // Not the press style: it shrinks the row, and the line is
                // drawn to where the row's mark is.
                .buttonStyle(.plain)
                .accessibilityLabel(stop.spoken)
                .accessibilityIdentifier("home-stop-\(stop.id)")
        } else {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stop.spoken)
                .accessibilityIdentifier("home-stop-\(stop.id)")
        }
    }

    private var row: some View {
        HStack(spacing: 13) {
            mark
                .frame(width: 30, height: 30)
                .anchorPreference(key: HomeLineAnchors.self, value: .center) { [.init(anchor: $0, later: stop.later, house: false)] }
            VStack(alignment: .leading, spacing: 1) {
                Text(stop.title)
                    .font(SRType.rounded(17, .bold, .headline))
                    .foregroundStyle(SR.ink)
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                if let detail = stop.detail {
                    Text(detail)
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
                // No room beside the title at the largest sizes: under it.
                if typeSize.isAccessibilitySize { when }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize { when.layoutPriority(1) }
        }
        .padding(.leading, HomeStopList.rail - 15)
        .padding(.trailing, 24)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var when: some View {
        if let trailing = stop.trailing {
            Text(trailing)
                .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                .foregroundStyle(stop.tone == .plain ? (stop.source == .trip ? hue.base : SR.ink) : tone)
                .lineLimit(1)
                .fixedSize()
        }
    }

    @ViewBuilder
    private var mark: some View {
        if let subject = stop.subject {
            FamilyFace(subject: subject, id: subject, name: subject, size: 28, faces: faces)
        } else if stop.later || stop.source == .calm {
            Circle()
                .fill(SR.paper)
                .overlay(Circle().strokeBorder(stop.tone == .plain ? hue.base : tone, lineWidth: 4))
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
        } else {
            Circle()
                .fill(stop.tone == .plain ? hue.base : tone)
                .overlay(Circle().stroke(SR.paper, lineWidth: 2.5))
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
        }
    }

    private var hue: SR.Hue { stop.source.map { HomeInsightRow.hue($0) } ?? .daydream }

    private var tone: Color {
        switch stop.tone {
        case .good: return SR.good
        case .warn: return SR.warn
        case .bad: return SR.error
        case .plain: return SR.ink
        }
    }
}

// MARK: - The line

/// Where the house and each stop's mark landed, top to bottom.
struct HomeLineAnchors: PreferenceKey {
    struct Point {
        let anchor: Anchor<CGPoint>
        let later: Bool
        let house: Bool
    }

    static let defaultValue: [Point] = []

    static func reduce(value: inout [Point], nextValue: () -> [Point]) { value += nextValue() }
}

/// The line itself: out of the house, over to the edge, and down through
/// every stop; dotted on the way to anything that is not today. Behind
/// everything, still, and one drawing.
private struct HomeThread: View {
    struct Point: Equatable {
        let at: CGPoint
        let later: Bool
        let house: Bool
    }

    let points: [Point]
    let alarmed: Bool

    var body: some View {
        let stops = points.filter { !$0.house }
        let house = points.first(where: \.house)?.at
        Canvas { context, _ in
            guard let first = stops.first, let last = stops.last else { return }
            var path = Path()
            if let house {
                let (a, b) = HomeOrbitLayout.bend(from: house, to: first.at)
                path.move(to: house)
                path.addCurve(to: first.at, control1: a, control2: b)
            } else {
                path.move(to: first.at)
            }
            var dots = Path()
            for (from, to) in zip(stops, stops.dropFirst()) {
                if to.later {
                    dots.move(to: CGPoint(x: from.at.x, y: from.at.y + 20))
                    dots.addLine(to: CGPoint(x: to.at.x, y: to.at.y - 14))
                } else {
                    path.addLine(to: to.at)
                }
            }
            let top = house ?? first.at
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [alarmed ? SR.error : SR.Hue.family.base, SR.accent, SR.Hue.trips.base]),
                startPoint: top, endPoint: CGPoint(x: top.x, y: max(last.at.y, top.y + 200))
            )
            context.stroke(path, with: shading, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            context.stroke(dots, with: .color(SR.Hue.trips.base), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 9]))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
