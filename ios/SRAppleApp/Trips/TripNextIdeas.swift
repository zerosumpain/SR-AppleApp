import Foundation

/// Something else worth doing once a longer stay ends, and only if the day
/// still fits round it. Worked out on the phone, so it needs no signal at the
/// moment it is wanted: from the trip's own research (the places looked up
/// for it and not used) and from later days' stops that are close by.
///
/// An idea is never a guess at whether it fits. Each one is put into the day
/// at the time the stay ends and solved by the same solver as the plan; one
/// that costs a stop, moves a booking, is shut or runs the day late is not
/// offered. The one thing an idea may take the place of is the very next
/// stop, when that is not a must or booked, and it says so.
///
/// Foundation only.
enum TripNextIdeas {
    /// On foot from here, no further than this.
    static let walkMin = 15.0
    /// How many are tried in the solver.
    static let tries = 8

    enum Source: String, Codable, Hashable {
        /// A place from the trip's research.
        case research
        /// A stop of a later day, done now.
        case laterDay
        /// The plan itself, with what no longer fits left out.
        case carryOn
    }

    struct Idea: Codable, Hashable, Identifiable {
        var id: String
        var source: Source
        var title: String
        /// "4 min walk, about 40 min. A cloister few people find."
        var line: String
        var option: TripReplanOption
        /// A place not on the trip yet: the wish it becomes, and its research id.
        var wish: TripWish? = nil
        var placeId: String? = nil
    }

    struct Input {
        var bundle: TripBundle
        /// The day as shown (the phone's version if it has one), by date.
        var dayFor: (String) -> PlannedDay?
        var day: PlannedDay
        var step: TripNextStep.Step
        var marks: [String: TripStopMark]
        /// When they set off.
        var leaveMin: Double
        var places: [PackPlace]
        /// Ideas already turned down or used, by id.
        var refused: Set<String> = []
        /// Rain likely in the hours after `leaveMin`.
        var wet = false
        var newId: () -> String = { UUID().uuidString.lowercased() }
    }

    private struct Candidate {
        var id: String
        var wish: TripWish
        var walkMin: Double
        var score: Double
        var from: String?
        var place: PackPlace?
    }

    static func best(_ input: Input) -> Idea? {
        let ranked = Array(candidates(input).prefix(tries))
        // One that costs nothing first; then one in the next stop's place.
        for c in ranked { if let idea = solve(c, input, without: nil) { return idea } }
        if let next = giveWay(input) {
            for c in ranked { if let idea = solve(c, input, without: next) { return idea } }
        }
        return nil
    }

    /// The same idea worked out again, for when it is taken: later than it
    /// was offered, usually. Nil when it no longer fits.
    static func again(_ idea: Idea, _ input: Input) -> Idea? {
        var input = input
        input.refused = []
        if let made = idea.wish { input.newId = { made.id } }
        guard let c = candidates(input).first(where: { $0.id == idea.id }) else { return nil }
        return solve(c, input, without: nil) ?? giveWay(input).flatMap { solve(c, input, without: $0) }
    }

    /// The best re-plan when the plan no longer fits, as an idea.
    static func carryOn(_ option: ReplanOption, bundle: TripBundle, step: TripNextStep.Step) -> Idea? {
        guard let j = option.day.index(of: step.stopId), j + 1 < option.day.stops.count else { return nil }
        let to = option.day.stops[j + 1]
        let gone = option.dropped.map { id in bundle.wish(id)?.title ?? (id.contains(":lunch") ? "lunch" : id.contains(":dinner") ? "dinner" : "a stop") }
        let leg = option.day.leg(before: j + 1).map { TripFormat.leg($0) + ". " } ?? ""
        let after = option.day.stops.dropFirst(j + 2).contains { $0.id == step.nextId }
        let cost = gone.isEmpty ? (after ? "\(step.nextTitle) comes later, and everything still fits." : "The rest of the day still fits.") : "Leaves out \(TripReplan.joinNames(gone)); the rest still fits."
        return Idea(
            id: "carry:\(option.id)", source: .carryOn, title: "On to \(to.title)", line: leg + cost,
            option: TripReplanOption(id: option.id, label: "On to \(to.title)", kind: "carry-on", days: [option.day],
                                     dropped: option.dropped, moved: [], explanation: cost)
        )
    }

    // MARK: Choosing

    /// The next stop, when an idea may take its place.
    static func giveWay(_ input: Input) -> TripWish? {
        let stop = input.day.stops[input.step.next]
        guard stop.kind == .wish, TripNextStep.slot(stop) == nil, let wish = input.bundle.wish(stop.wishId),
              wish.priority == .nice, !wish.locked, wish.replacesMeal == nil, wish.fixedStartMin == nil,
              TripReplan.bookedSlot(wish.id, input.bundle.bookings) == nil else { return nil }
        return wish
    }

    private static func candidates(_ input: Input) -> [Candidate] {
        guard let here = input.day.stops[input.step.here].location else { return [] }
        let b = input.bundle
        let young = (b.knownProfile?.travellers ?? []).contains { ($0.age ?? 99) < 13 }
        let hereKind = input.places.first { $0.wishId != nil && $0.wishId == input.day.stops[input.step.here].wishId }?.kind
        let taken = input.day.stops.compactMap(\.location)
        let mealAhead = input.day.stops.dropFirst(input.step.here + 1).first { $0.kind == .meal || b.wish($0.wishId)?.replacesMeal != nil }?.arriveMin
        var out: [Candidate] = []

        for p in input.places where p.status == "candidate" && p.kind != "food" && p.bookingRequired != true {
            let id = "place:\(p.id)"
            let at = p.place.location
            let walk = js.ceil(TripReplan.estimateLeg(here, at, .walk).seconds / 60)
            guard !input.refused.contains(id), walk <= walkMin, !(young && p.kidFriendly == false),
                  !taken.contains(where: { TripReplan.haversineM($0, at) < 40 }) else { continue }
            let treat = p.kind == "cafe" || p.kind == "gelato"
            // Not a coffee on the way into lunch.
            if treat, let mealAhead, mealAhead - input.leaveMin < 75 { continue }
            var score = 60 - 2 * walk
            if p.lessVisited { score += 6 }
            if p.why != nil { score += 3 }
            if treat, input.leaveMin >= 15 * 60, input.leaveMin <= 17.5 * 60 { score += 8 }
            if p.kind == hereKind { score -= 15 }
            if input.wet { score += p.indoor == true ? 15 : (p.indoor == false ? -30 : -5) }
            let wish = TripWish(
                id: input.newId(), title: p.name, place: p.place, priority: .nice, durationSec: minutes(p) * 60,
                partOfDay: .any, fixedDate: input.day.date, fixedStartMin: nil, locked: false, suggested: false,
                skipped: false, facts: p.facts, note: nil, sortHint: 0
            )
            out.append(Candidate(id: id, wish: wish, walkMin: walk, score: score, from: nil, place: p))
        }

        let later = (b.plan?.plan.days ?? []).map(\.date).filter { $0 > input.day.date }.sorted().compactMap(input.dayFor)
        for c in TripReplan.pullForwardCandidates(b.wishes, b.bookings, today: input.day.date, laterDays: later, position: here) {
            let id = "later:\(c.wishId)"
            guard !input.refused.contains(id), let wish = b.wish(c.wishId), wish.replacesMeal == nil else { continue }
            let walk = js.ceil(c.walkSec / 60)
            // Already wanted, so ahead of an unknown place the same way off.
            var score = 66 - 2 * walk
            if input.wet { score += -5 }
            out.append(Candidate(id: id, wish: wish, walkMin: walk, score: score, from: c.from, place: nil))
        }
        return js.sorted(out) { a, c in js.cmp(c.score, a.score) ?? js.compare(a.id, c.id) }
    }

    static func minutes(_ p: PackPlace) -> Double {
        if let d = p.durationMin, d > 0 { return js.round(d) }
        if let s = p.facts?.typicalVisitSec, s > 0 { return js.round(s / 60) }
        switch p.kind {
        case "gelato": return 20
        case "viewpoint": return 25
        case "cafe": return 40
        case "museum": return 75
        default: return 45
        }
    }

    // MARK: Checking it fits

    private static func solve(_ c: Candidate, _ input: Input, without next: TripWish?) -> Idea? {
        let b = input.bundle, day = input.day, step = input.step
        var wishes = b.wishes
        let matrix = b.tripMatrix ?? b.matrices[day.date] ?? TravelMatrix(points: [], seconds: [:], metres: [:], estimated: [:])
        var context = TripReplan.Context(trip: b.trip, stays: b.stays, wishes: wishes, bookings: b.bookings, matrix: matrix, transport: b.segments)
        if c.place != nil {
            wishes.append(c.wish)
            context.wishes = wishes
        }
        context.matrix = reaching(c.wish, context)
        let pulled = TripReplan.pullForwardDay(TripReplan.Input(
            context: context, day: day, nowMin: input.leaveMin, position: nil, atStopId: step.stopId,
            doneStopIds: TripNextStep.done(day: day, here: step.here, marks: input.marks)
        ), wishIds: [c.wish.id], without: next.map { [$0.id] } ?? [])
        var new = pulled.day
        guard pulled.dropped.isEmpty, TripNextStep.sound(new, of: day),
              // It is what comes next, and there is no standing about for it.
              let i = new.index(of: step.stopId), i + 1 < new.stops.count, new.stops[i + 1].wishId == c.wish.id,
              new.stops[i + 1].waitSec <= 10 * 60 else { return nil }
        // Everything else still to come, still there (a meal may shift round it).
        let ideaStop = new.stops[i + 1].id
        let kept = Set(TripNextStep.toCome(new, after: step.stopId)).subtracting([ideaStop])
        var wanted = Set(TripNextStep.toCome(day, after: step.stopId))
        wanted.subtract(TripNextStep.done(day: day, here: step.here, marks: input.marks))
        if let next { wanted.remove(day.stops.first { $0.wishId == next.id }?.id ?? "") }
        guard kept == wanted else { return nil }
        // Legs to and from a place the site has not routed are estimates.
        if c.place != nil {
            for k in new.legs.indices where new.legs[k].fromStopId == ideaStop || new.legs[k].toStopId == ideaStop { new.legs[k].estimated = true }
        }

        var days = [new]
        var line = "\(TripFormat.duration(minutes: max(1, c.walkMin))) walk, about \(TripFormat.duration(minutes: TripReplan.visitMin(c.wish, nil)))."
        var moved: [TripReplanOption.Moved] = []
        if let from = c.from {
            guard var other = input.dayFor(from) else { return nil }
            let start = other.stops.first?.departMin ?? 0
            other.stops.removeAll { $0.wishId == c.wish.id }
            let first = TripReplan.retimeDay(other, fromIndex: 0, startMin: start, context: context)
            days.append(first)
            moved = [TripReplanOption.Moved(wishId: c.wish.id, from: from, to: day.date)]
            line += " It's on \(TripReplan.dayLabel(from))'s plan, so that day gets lighter."
        } else {
            if let why = sentence(c.place?.why) { line += " \(why)" }
            if TripReplan.windowsOn(c.wish.facts, day.date) == nil { line += " Opening hours aren't on record." }
        }
        let cost = next.map { "Instead of \($0.title); the rest of the day still fits." } ?? "Everything else today still fits."
        line += " \(cost)"
        return Idea(
            id: c.id, source: c.from == nil ? .research : .laterDay, title: c.wish.title, line: line,
            option: TripReplanOption(id: "next:\(c.id)", label: "\(c.wish.title) next", kind: c.from == nil ? "next-idea" : "pull-forward",
                                     days: days, dropped: next.map { [$0.id] } ?? [], moved: moved, explanation: line),
            wish: c.place == nil ? nil : c.wish, placeId: c.place?.id
        )
    }

    /// The first sentence of what the research says, if it is short enough to read at a glance.
    static func sentence(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let first = text.components(separatedBy: ". ")[0]
        guard first.count <= 110 else { return nil }
        return first.hasSuffix(".") || first.hasSuffix("!") || first.hasSuffix("?") ? first : first + "."
    }

    /// The matrix with a place it has never routed added, estimated in every
    /// mode the trip has: without it the solver would walk the whole way to
    /// the next stop, however far that is.
    static func reaching(_ wish: TripWish, _ c: TripReplan.Context) -> TravelMatrix {
        var m = c.matrix
        guard !m.points.contains(wish.id), let at = wish.place?.location else { return m }
        let locations = TripReplan.SolverContext(c.trip, c.stays, c.wishes, c.matrix, c.transport).locations
        let n = m.points.count
        for (key, rows) in m.seconds where rows.count == n {
            guard let mode = TravelMode(rawValue: key) else { continue }
            let legs = m.points.map { p in locations[p].map { TripReplan.estimateLeg($0, at, mode) } }
            var seconds = rows, metres = m.metres[key] ?? []
            for i in 0..<n { seconds[i].append(legs[i]?.seconds) }
            seconds.append(legs.map { $0?.seconds } + [0])
            m.seconds[key] = seconds
            if metres.count == n {
                for i in 0..<n { metres[i].append(legs[i]?.metres) }
                metres.append(legs.map { $0?.metres } + [0])
                m.metres[key] = metres
            }
        }
        m.points.append(wish.id)
        return m
    }
}
