import SwiftUI

// The Family tab, drawn: the line leaves the Orbit's outer ring and runs down
// through what looks off, where everyone is, what happens next, and the day so
// far. `FamilyLine` decides what is said.

// MARK: - From the household

extension FamilyLine {
    /// The site's groups as stops, and whoever has no place last.
    static func places(_ view: HouseholdView) -> [Place] {
        let groups = view.places().map { Place(name: $0.name, kind: kind($0), people: $0.people.map(person)) }
        let absent = view.absent
        guard !absent.isEmpty else { return groups }
        let name = absent.allSatisfy { !$0.sharing } ? "Not sharing" : "Not seen"
        return groups + [Place(name: name, kind: .absent, people: absent.map(person))]
    }

    private static func kind(_ group: FamilyPlace) -> Place.Kind {
        if group.isHome { return .home }
        if group.people.allSatisfy(lost) { return .last }
        if group.name == "Out" { return .out }
        // "At" is the site's word for one of its saved places; any other name
        // is a spot nearby, or how far from home they are.
        return group.people.contains { $0.line.hasPrefix("At ") || $0.line.hasPrefix("Last at ") } ? .at : .near
    }

    /// The site says "unknown" after half an hour, and a phone lying still
    /// sends nothing for longer than that. Two hours is where the Orbit stops
    /// believing it, so it is where this does.
    private static func lost(_ p: FamilyPerson) -> Bool {
        let seen = p.freshness()
        return p.status == "unknown" && (seen == .stale || seen == .unknown)
    }

    private static func person(_ p: FamilyPerson) -> Person {
        Person(subject: p.subject, name: HomeFacts.first(p.name), me: p.isSelf, moving: p.moving?.verb, seen: seen(p.seenLine),
               battery: p.batteryPct, lost: lost(p))
    }
}

// MARK: - What looks off

/// What looks different from someone's own routine right now, as the first
/// stops on the line. Read, not alarmed: every item needs a dependable routine
/// AND a fresh reading that contradicts it, so a dead phone or a thin history
/// is silence. Each opens whoever it is about.
struct FamilyWatchStops: View {
    let items: [FamilyForecast.WatchItem]
    @EnvironmentObject private var router: Router

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                Button {
                    SRHaptic.tap()
                    router.push(FamilyPersonRoute(subject: item.subject), on: .family)
                } label: {
                    SRStopRow(stop: SRStop(
                        mark: .symbol(ForecastWords.symbol(item), item.severity == "alert" ? .alerts : .steps),
                        title: item.title, detail: item.detail, figure: item.kind == "overdue" ? "Late" : nil,
                        figureColour: item.severity == "alert" ? SR.error : SR.warn, titleLines: 2, detailLines: 4
                    ))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("family-watch-\(item.subject)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-watch")
    }
}

// MARK: - Where everyone is

/// A stop for each place, with whoever is there overlapping at the end of it.
///
/// Somebody on their own opens their page. A group opens its people under it,
/// on the line, to pick from, and folds away again after three seconds
/// untouched. Anybody not seen lately is the last stop.
struct FamilyPlaceStops: View {
    let view: HouseholdView
    /// How long an opened group waits for a choice.
    static let linger: Duration = .seconds(3)

    @State private var open: String?
    @State private var fold: Task<Void, Never>?
    @ObservedObject private var namer = PlaceNamer.shared
    @EnvironmentObject private var router: Router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let faces = FamilyFaces(view: view)
        VStack(spacing: 0) {
            ForEach(FamilyLine.places(view)) { place in
                VStack(spacing: 0) {
                    stop(place, faces: faces)
                    if open == place.id {
                        ForEach(place.people, id: \.subject) { row($0, faces: faces) }
                            .transition(.opacity)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("family-place-\(place.id)")
            }
        }
        .onDisappear { collapse() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-people")
    }

    // MARK: A place

    private func stop(_ place: FamilyLine.Place, faces: FamilyFaces) -> some View {
        let one = place.people.count == 1 ? place.people.first : nil
        return Button {
            if let one {
                show(one.subject)
            } else {
                SRHaptic.select()
                toggle(place.id)
            }
        } label: {
            SRLineRow(mark: .symbol(symbol(place), hue(place))) {
                HStack(spacing: 13) {
                    SRStopWords(title: place.name, detail: FamilyLine.detail(place), detailLines: 2)
                    Spacer(minLength: 0)
                    // At the largest sizes the names have the row.
                    if !typeSize.isAccessibilitySize { FamilyFaceStack(people: place.people, faces: faces) }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(place.name): \(FamilyLine.detail(place))")
        .accessibilityHint(one != nil ? "Shows their day and week" : open == place.id ? "Closes the choice below" : "Shows them below to choose one")
        .accessibilityIdentifier(one.map { "family-person-\($0.subject)" } ?? "family-pile-\(place.id)")
    }

    private func symbol(_ place: FamilyLine.Place) -> String {
        if place.moving { return "arrow.triangle.turn.up.right.diamond.fill" }
        switch place.kind {
        case .home: return "house.fill"
        case .at, .near, .out: return "mappin"
        case .last: return "clock.fill"
        case .absent: return "eye.slash.fill"
        }
    }

    private func hue(_ place: FamilyLine.Place) -> SR.Hue {
        if place.moving { return .steps }
        switch place.kind {
        case .home: return .family
        case .at, .near, .out: return .trips
        case .last, .absent: return .news
        }
    }

    // MARK: Whoever is there

    private func row(_ one: FamilyLine.Person, faces: FamilyFaces) -> some View {
        let person = view.people.first { $0.subject == one.subject }
        return Button { show(one.subject) } label: {
            SRLineRow(mark: .face(id: one.subject, subject: one.subject, name: one.name, faces: faces)) {
                HStack(spacing: 13) {
                    SRStopWords(title: one.called, detail: person.map { FamilyWords.line($0, places: namer) }, detailLines: 2)
                    Spacer(minLength: 0)
                    if let pct = one.battery { FamilyBattery(pct: pct) }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows their day and week")
        .accessibilityIdentifier("family-person-\(one.subject)")
    }

    private func show(_ subject: String) {
        SRHaptic.tap()
        router.push(FamilyPersonRoute(subject: subject), on: .family)
    }

    // MARK: Open and fold

    private func toggle(_ id: String) {
        if open == id { collapse(); return }
        withAnimation(.snappy) { open = id }
        fold?.cancel()
        // VoiceOver needs longer than three seconds to reach a row; with it
        // on, the choice stays until it is closed.
        guard !UIAccessibility.isVoiceOverRunning else { return }
        fold = Task { @MainActor in
            try? await Task.sleep(for: Self.linger)
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { open = nil }
        }
    }

    private func collapse() {
        fold?.cancel()
        fold = nil
        withAnimation(.snappy) { open = nil }
    }
}

/// Everybody in one place, a third over one another.
struct FamilyFaceStack: View {
    let people: [FamilyLine.Person]
    let faces: FamilyFaces
    var size: CGFloat = 36
    /// More than this are a number.
    private static let most = 5

    var body: some View {
        HStack(spacing: -size * 0.33) {
            ForEach(Array(people.prefix(Self.most).enumerated()), id: \.element.subject) { index, person in
                FamilyFace(subject: person.subject, id: person.subject, name: person.name, size: size, faces: faces)
                    // Greyed as the Orbit greys them, with the page's colour
                    // over the face: a clear one would show the next through it.
                    .saturation(person.lost ? 0.4 : 1)
                    .overlay { if person.lost { Circle().fill(SR.paper.opacity(0.45)) } }
                    // The first on top, the rest dealt under it.
                    .zIndex(Double(Self.most - index))
            }
            if people.count > Self.most {
                Text("+\(people.count - Self.most)")
                    .font(SR.Text.label(13))
                    .foregroundStyle(SR.inkMuted)
                    .padding(.leading, size * 0.33 + 5)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - What happens next

/// The next two days of the diary and everybody's next likely move, in the
/// order they happen. The diary is the owner's phone only; the moves say how
/// many trips each guess stands on.
///
/// Both can be overruled. A tap on the diary points it at the right place
/// (re-timed by Apple Maps) or says the journey is not being made; a long
/// press on a move says the guess is wrong, so it learns. See
/// `JourneyCorrections` and `FamilyForecastStore.correct`.
struct FamilyNextStops: View {
    let forecast: FamilyForecast
    let me: String?
    let faces: FamilyFaces
    @ObservedObject private var corrections = JourneyCorrections.shared
    @ObservedObject private var store = FamilyForecastStore.shared
    @EnvironmentObject private var router: Router
    @State private var choosing: FamilyForecast.UpcomingItem?
    @State private var correcting: FamilyForecast.UpcomingItem?
    /// Diary entries drawn at once.
    static let most = 5

    /// Anything at all to say. A diary that is empty, or could not be read, is
    /// nothing.
    static func hasContent(_ forecast: FamilyForecast) -> Bool {
        !forecast.next.isEmpty || !diary(forecast).isEmpty
    }

    private static func diary(_ forecast: FamilyForecast) -> [FamilyForecast.UpcomingItem] {
        guard let upcoming = forecast.upcoming, upcoming.available else { return [] }
        return upcoming.items
    }

    private enum Entry: Identifiable {
        case diary(FamilyForecast.UpcomingItem)
        case move(FamilyForecast.NextMove)

        var id: String {
            switch self {
            case .diary(let item): return "diary-\(item.id)"
            case .move(let move): return "move-\(move.correctionKey)"
            }
        }

        /// When somebody has to do something about it.
        var at: Date {
            switch self {
            case .diary(let item): return parseTimestamp(item.leaveBy ?? item.start) ?? .distantFuture
            case .move(let move): return parseTimestamp(move.kind == "arriving" ? move.arriveFrom : move.leaveAt) ?? .distantFuture
            }
        }
    }

    var body: some View {
        let kept = corrections.apply(forecast.upcoming).map { $0.available ? $0.items : [] } ?? []
        let dismissed = Self.diary(forecast).filter { corrections.isDismissed($0.id) }
        let entries = (kept.prefix(Self.most).map(Entry.diary) + forecast.next.map(Entry.move)).sorted { $0.at < $1.at }
        VStack(spacing: 0) {
            SRLineHeading(text: "What’s next")
            ForEach(entries) { entry in
                switch entry {
                case .diary(let item): diary(item)
                case .move(let move): self.move(move)
                }
            }
            if !dismissed.isEmpty { restore(dismissed) }
            if let thanks = store.thanks {
                SRLineRow(mark: nil) {
                    Text(thanks).font(SR.Text.secondary(13)).foregroundStyle(SR.inkMuted)
                }
                .transition(.opacity)
            }
        }
        .animation(.snappy, value: store.thanks)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-upcoming")
        .confirmationDialog(
            choosing.map { "\($0.title) · \($0.place)" } ?? "",
            isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }),
            titleVisibility: .visible,
            presenting: choosing
        ) { item in
            Button("Change destination…") { correcting = item }
            if corrections.all[item.id]?.destination != nil {
                Button("Put back as planned") { corrections.restore(item.id) }
            }
            Button("Not going — dismiss this journey", role: .destructive) {
                SRHaptic.ok()
                withAnimation(.snappy) { corrections.dismiss(item.id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Corrections stay on this iPhone and move its leave-by reminder.")
        }
        .sheet(item: $correcting) { item in
            JourneyDestinationSheet(item: item)
        }
    }

    // MARK: The diary

    private func diary(_ item: FamilyForecast.UpcomingItem) -> some View {
        Button {
            SRHaptic.tap()
            choosing = item
        } label: {
            SRLineRow(mark: mark(item.subjects), later: later(item)) {
                HStack(spacing: 13) {
                    VStack(alignment: .leading, spacing: 1) {
                        SRStopWords(title: item.title, detail: FamilyLine.diary(who: item.subjects.map(name), place: item.place, starts: starts(item)),
                                    titleLines: 2, detailLines: 2)
                        Group {
                            if let travel = ForecastWords.travelLine(item, names: forecast.names) {
                                Text(travel).foregroundStyle(SR.inkMuted)
                            }
                            if let issue = item.issue {
                                Text(issue.text).foregroundStyle(SR.accent)
                            }
                        }
                        .font(SR.Text.mono())
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if let leave = item.leaveBy.flatMap(parseTimestamp) {
                        LeaveCountdown(leaveBy: leave, size: 18).fixedSize()
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Change the destination or dismiss this journey")
        .accessibilityIdentifier("family-upcoming-\(item.id)")
    }

    private func later(_ item: FamilyForecast.UpcomingItem) -> Bool {
        parseTimestamp(item.start).map { !Calendar.current.isDateInToday($0) } ?? false
    }

    /// "16:45", or "Wed 16:45" when that is not today.
    private func starts(_ item: FamilyForecast.UpcomingItem) -> String {
        let clock = ForecastWords.clock(item.start) ?? ""
        guard later(item), let day = parseTimestamp(item.start) else { return clock }
        return "\(day.formatted(.dateTime.weekday(.abbreviated))) \(clock)"
    }

    private func restore(_ dismissed: [FamilyForecast.UpcomingItem]) -> some View {
        Button {
            SRHaptic.tap()
            for item in dismissed { corrections.restore(item.id) }
        } label: {
            SRLineRow(mark: nil) {
                Label("\(dismissed.count) dismissed, put back", systemImage: "arrow.uturn.backward")
                    .font(SR.Text.mono(13))
                    .foregroundStyle(SR.inkMuted)
                    .frame(minHeight: SR.tapTarget)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("family-upcoming-restore")
    }

    // MARK: A move

    private func move(_ move: FamilyForecast.NextMove) -> some View {
        let name = name(move.subject)
        let due = move.kind != "arriving" && (parseTimestamp(move.leaveAt).map { $0 < Date() } ?? false)
        let words = FamilyLine.words(.init(
            name: name, me: move.subject == me, to: move.to, arriving: move.kind == "arriving",
            leave: ForecastWords.clock(move.leaveAt) ?? "", from: ForecastWords.clock(move.arriveFrom) ?? "",
            until: ForecastWords.clock(move.arriveTo) ?? "", due: due, stands: ForecastWords.ofDays(move.days, move.of, move.dayType)
        ))
        return Button {
            SRHaptic.tap()
            router.push(FamilyMoveHistoryRef(subject: move.subject), on: router.tab)
        } label: {
            SRStopRow(stop: SRStop(mark: mark([move.subject]), title: words.title, detail: words.detail, figure: words.figure,
                                   figureColour: words.tone.colour, titleLines: 2, detailLines: 2))
        }
        .buttonStyle(.plain)
        .forecastCorrection(move, name: name)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows their past moves")
        .accessibilityIdentifier("family-next-\(move.subject)")
    }

    // MARK: Who

    private func name(_ subject: String) -> String {
        HomeFacts.first(forecast.names[subject] ?? subject.capitalized)
    }

    /// One person's is their face; the family's is a calendar.
    private func mark(_ subjects: [String]) -> SRStopMark {
        guard subjects.count == 1, let one = subjects.first else { return .symbol("calendar", .trips) }
        return .face(id: one, subject: one, name: name(one), faces: faces)
    }
}
