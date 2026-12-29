import Foundation

/// At a place on the plan: what comes next, when to say so, and what staying
/// longer does to the day. John, 2026-12-28: "recognise when I'm at a place on
/// the plan, and then remind me / direct me to the next step. I want the plan
/// to be flexible though."
///
/// Two rules run through it. A stay is never longer than the next booking
/// allows (`lastLeave`): asking for an hour with a timed ticket in fifty
/// minutes gets the forty that are there, and says why. And the day moves
/// without asking only while every stop still fits (`staying`), as
/// `TripKeepUp` does; anything that would cost a stop is offered, not done.
///
/// Foundation only, beside the solver port it leans on. `TripNextReminders`
/// feeds it and does the telling.
enum TripNextStep {
    /// The reminder comes this long before leaving; longer for a timed slot.
    static let leadMin = 5.0
    static let bookedLeadMin = 10.0
    /// Kept in hand before a timed slot.
    static let slotMarginMin = 10.0
    /// Still at the stop: within this of it. GPS indoors wanders.
    static let nearM = 200.0
    /// Gone from the stop, whatever the geofence said.
    static let awayM = 300.0
    /// Near enough, for this long, is being there rather than passing.
    static let standingM = 120.0
    static let standingMin = 5.0
    /// Reminders not said by this long after leaving time are not said: by
    /// then it is the off-plan prompt's business.
    static let tooLateMin = 20.0
    /// What the notification's buttons offer, and the longer list in the app.
    static let buttons: [Double] = [15, 30, 60]
    static let choices: [Double] = [15, 30, 45, 60, 90, 120]

    /// Where the phone last was, and how long ago.
    struct Seen: Equatable {
        var at: TripLatLng
        var minute: Double
    }

    struct Step: Equatable {
        var here: Int
        var next: Int
        var stopId: String
        var stopTitle: String
        var nextId: String
        var nextTitle: String
        var nextIsStay: Bool
        var mode: TravelMode
        var legMin: Double
        /// When the plan leaves here, and gets there.
        var leaveMin: Double
        var arriveMin: Double
        /// The next stop's timed slot, if it has one.
        var slotMin: Double?

        var remindMin: Double { leaveMin - (slotMin == nil ? TripNextStep.leadMin : TripNextStep.bookedLeadMin) }
    }

    // MARK: Being there

    /// The stop the person is at and the one after it, on EVIDENCE: an
    /// arrival recorded and not left, or the morning's stay with the phone
    /// still at it. Nil when they are on the way, when the phone was just
    /// seen well away from the stop, or when nothing is left to go to.
    static func step(day: PlannedDay, marks: [String: TripStopMark], seen: Seen?, nowMin: Double, clock: TripClock) -> Step? {
        let stops = day.stops
        guard let here = whereabouts(day: day, marks: marks, seen: seen, nowMin: nowMin, clock: clock),
              let next = stops.indices.first(where: { j in
                  j > here && marks[stops[j].id]?.done != true && !samePlace(stops[here], stops[j])
              }) else { return nil }
        let from = stops[here], to = stops[next]
        let leg = next == here + 1 ? day.leg(before: next) : nil
        let guess = from.location.flatMap { a in to.location.map { TripReplan.estimateLeg(a, $0, .walk).seconds } } ?? 0
        return Step(
            here: here, next: next, stopId: from.id, stopTitle: from.title, nextId: to.id, nextTitle: to.title,
            nextIsStay: to.kind == .stay, mode: leg?.mode ?? .walk, legMin: js.ceil((leg?.durationSec ?? guess) / 60),
            leaveMin: from.departMin, arriveMin: to.arriveMin, slotMin: slot(to)
        )
    }

    static func whereabouts(day: PlannedDay, marks: [String: TripStopMark], seen: Seen?, nowMin: Double, clock: TripClock) -> Int? {
        let stops = day.stops
        func today(_ d: Date?) -> Bool { d.map { clock.localDate($0) == day.date } ?? false }
        let at = stops.indices.last { i in
            let m = marks[stops[i].id]
            return today(m?.arrivedAt) && m?.leftAt == nil && m?.skipped != true
        }
        if let at {
            // Left without the geofence noticing.
            if let seen, nowMin - seen.minute <= 20, let spot = stops[at].location,
               TripReplan.haversineM(spot, seen.at) > awayM { return nil }
            return at
        }
        // The morning: nothing records arriving at the stay you woke up in.
        guard let first = stops.first, first.kind == .stay, let stay = first.location,
              !stops.contains(where: { marks[$0.id]?.arrivedAt != nil || marks[$0.id]?.leftAt != nil }),
              let seen, nowMin - seen.minute <= 45, TripReplan.haversineM(stay, seen.at) <= nearM else { return nil }
        // Breakfast and checking out happen there too: leaving is what counts.
        var last = 0
        while last + 1 < stops.count, stops[last + 1].kind != .wish, stops[last + 1].kind != .transport,
              samePlace(first, stops[last + 1]) { last += 1 }
        return last
    }

    private static func samePlace(_ a: PlannedStop, _ b: PlannedStop) -> Bool {
        // A meal with no place yet is had wherever you are.
        guard let x = a.location, let y = b.location else { return false }
        return TripReplan.haversineM(x, y) < 30
    }

    /// A stop of today's the phone has been standing at for a few minutes
    /// with no arrival recorded: iOS says nothing about a region you were
    /// already inside when it began to be watched. `ahead` (the stop being
    /// made for) wins when two are close together.
    static func standing(day: PlannedDay, marks: [String: TripStopMark], fixes: [Seen], nowMin: Double,
                         earlyLimitMin: Double, ahead: Int?) -> Int? {
        guard let last = fixes.last, nowMin - last.minute <= 45 else { return nil }
        let there = day.stops.indices.filter { i in
            let stop = day.stops[i]
            guard stop.kind != .stay, let at = stop.location, marks[stop.id]?.arrivedAt == nil, marks[stop.id]?.done != true,
                  nowMin >= stop.arriveMin - earlyLimitMin, nowMin <= stop.departMin + 60 else { return false }
            let run = fixes.reversed().prefix { TripReplan.haversineM($0.at, at) <= standingM }
            guard let since = run.last?.minute else { return false }
            return nowMin - since >= standingMin
        }
        return there.first { $0 == ahead } ?? there.first
    }

    // MARK: How long there is

    struct LastLeave: Equatable {
        var minute: Double
        var slotMin: Double
        var title: String
    }

    static func slot(_ stop: PlannedStop) -> Double? {
        let held = (stop.locked && stop.kind != .stay) || (stop.kind == .transport && stop.id.hasSuffix(":depart"))
        return held ? stop.arriveMin + js.round(stop.waitSec / 60) : nil
    }

    /// The latest time to leave stop `here` and still make the next timed
    /// slot, going straight to it. Nil with none ahead.
    static func lastLeave(day: PlannedDay, here: Int, context: TripReplan.Context) -> LastLeave? {
        guard here < day.stops.count,
              let j = day.stops.indices.first(where: { $0 > here && slot(day.stops[$0]) != nil }),
              let at = slot(day.stops[j]) else { return nil }
        let travel = travelMin(day: day, from: here, to: j, context: context)
        return LastLeave(minute: at - travel - slotMarginMin, slotMin: at, title: day.stops[j].title)
    }

    static func travelMin(day: PlannedDay, from i: Int, to j: Int, context c: TripReplan.Context) -> Double {
        if j == i + 1, let leg = day.leg(before: j) { return js.ceil(leg.durationSec / 60) }
        let ctx = TripReplan.SolverContext(c.trip, c.stays, c.wishes, c.matrix, c.transport)
        let a = TripReplan.pointOfStop(day.stops[i], day.stayId), b = TripReplan.pointOfStop(day.stops[j], day.stayId)
        if let a, let b, ctx.index[a] != nil, ctx.index[b] != nil {
            return js.ceil(TripReplan.chooseLeg(ctx, a, b).durationSec / 60)
        }
        guard let x = day.stops[i].location else { return 0 }
        if let b, ctx.locations[b] != nil { return js.ceil(TripReplan.legFromPosition(ctx, x, b).durationSec / 60) }
        return day.stops[j].location.map { js.ceil(TripReplan.estimateLeg(x, $0, .walk).seconds / 60) } ?? 0
    }

    struct Until: Equatable {
        var minute: Double
        /// The slot that made it shorter than was asked.
        var heldBy: LastLeave?
    }

    /// When a stay of `minutes` more ends. Asked at the reminder it is that
    /// long from now; asked earlier, that much longer than the plan. `nil`
    /// minutes is "as long as we like": until the next slot needs you, or the
    /// day's end. Nil when a slot needs them to go now.
    static func until(minutes: Double?, step: Step, day: PlannedDay, nowMin: Double, last: LastLeave?) -> Until? {
        let start = nowMin >= step.remindMin - 1 ? nowMin : max(nowMin, step.leaveMin)
        let asked = minutes.map { start + $0 } ?? max(start, day.stops.last?.arriveMin ?? start)
        guard let last, last.minute < asked else { return Until(minute: js.round(asked), heldBy: nil) }
        // Floored: a minute late is what this is here to prevent.
        let minute = last.minute.rounded(.down)
        return minute >= nowMin + 2 ? Until(minute: minute, heldBy: last) : nil
    }

    // MARK: What staying does to the day

    enum Staying: Equatable {
        /// Every stop still fits, later.
        case fits(ReplanOption)
        /// It does not: the best way on, which gives something up.
        case costs(ReplanOption?)
    }

    static func staying(day: PlannedDay, step: Step, until: Double, marks: [String: TripStopMark], context: TripReplan.Context) -> Staying {
        let options = TripReplan.replanDay(TripReplan.Input(
            context: context, day: day, nowMin: until, position: nil, atStopId: step.stopId,
            doneStopIds: done(day: day, here: step.here, marks: marks)
        ))
        if let shift = options.first(where: { $0.kind == .shift }), keeps(shift.day, dropped: shift.dropped, of: day, after: step.here) {
            return .fits(shift)
        }
        return .costs(options.first { sound($0.day, of: day) })
    }

    /// Behind you: marked done, or before the stop you are at.
    static func done(day: PlannedDay, here: Int, marks: [String: TripStopMark]) -> [String] {
        day.stops.indices.filter { $0 != here && ($0 < here || marks[day.stops[$0].id]?.done == true) }.map { day.stops[$0].id }
    }

    /// The same visits, meals and journeys to come, in the same order, with
    /// nothing newly wrong. Free time at the stay may come and go.
    static func keeps(_ new: PlannedDay, dropped: [String], of old: PlannedDay, after here: Int) -> Bool {
        guard dropped.isEmpty, sound(new, of: old) else { return false }
        let ahead = toCome(old, after: old.stops[here].id)
        return toCome(new, after: old.stops[here].id) == ahead
    }

    static func toCome(_ day: PlannedDay, after id: String) -> [String] {
        let from = day.index(of: id).map { $0 + 1 } ?? 0
        return day.stops.dropFirst(from).filter { $0.kind != .stay }.map(\.id)
    }

    /// No warning the day did not already have, on the day or on a stop, and
    /// every timed slot kept to the minute.
    static func sound(_ new: PlannedDay, of old: PlannedDay) -> Bool {
        let known = Set(old.warnings)
        guard new.warnings.allSatisfy(known.contains) else { return false }
        let before = Dictionary(old.stops.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return new.stops.allSatisfy { stop in
            let was = before[stop.id]
            // A stop new to the day may say its hours are not on record; the idea says so too.
            guard stop.warnings.allSatisfy({ w in was?.warnings.contains(w) ?? w.hasPrefix("Opening hours unknown") }) else { return false }
            guard let was, let slot = slot(was) else { return true }
            // Reached in time: early is a wait, not a miss.
            return stop.arriveMin <= slot + 0.5
        }
    }

    // MARK: Words

    struct Words: Equatable {
        var title: String
        var body: String
    }

    static func reminder(_ s: Step) -> Words {
        var body = "Leave \(s.stopTitle) by \(TripFormat.time(s.leaveMin)). \(way(s)), there for \(TripFormat.time(s.arriveMin))."
        if let slot = s.slotMin { body += " It's booked for \(TripFormat.time(slot))." }
        return Words(title: s.nextIsStay ? "Next: back to \(s.nextTitle)" : "Next: \(s.nextTitle)", body: body)
    }

    /// "12 min walk", "25 min by transit".
    static func way(_ s: Step) -> String { "\(TripFormat.duration(minutes: max(1, s.legMin))) \(TripFormat.mode(s.mode))" }

    /// When the stay is over. `fits`: the plan's next step still works from now.
    static func after(_ s: Step, fits: Bool, idea: TripNextIdeas.Idea?) -> Words {
        if fits {
            let next = s.nextIsStay ? "Back to \(s.nextTitle)" : s.nextTitle
            let go = "\(way(s)), there for \(TripFormat.time(s.arriveMin))."
            guard let idea else { return Words(title: "Time for \(s.nextIsStay ? "the way back" : s.nextTitle)?", body: go) }
            return Words(title: "Ready to move on?", body: "\(next): \(go) Or \(idea.title): \(idea.line)")
        }
        guard let idea else {
            return Words(title: "What next?", body: "\(s.nextTitle) no longer fits today. Open the day for ways to carry on.")
        }
        return Words(title: idea.source == .carryOn ? idea.title : "\(idea.title) next?",
                     body: "\(s.nextTitle) no longer fits as planned. \(idea.line)")
    }

    /// Said once, when a stay is asked for.
    static func stayingLine(_ until: Until) -> String {
        guard let held = until.heldBy else { return "Staying until \(TripFormat.time(until.minute))" }
        return "Staying until \(TripFormat.time(until.minute)), to make \(held.title) at \(TripFormat.time(held.slotMin))"
    }

    static func mustGoLine(_ last: LastLeave) -> String {
        "Time to go: \(last.title) is at \(TripFormat.time(last.slotMin))"
    }
}

/// A button on a next-step notification, which is also what an Apple Watch
/// shows. The lengths are the buttons: dismissing the reminder and saying for
/// how long is one press.
struct TripStepPress: Equatable {
    enum Kind: Equatable {
        /// The way there: the one press that needs the phone in the hand.
        case go
        case stay(minutes: Double)
        /// Take the idea offered.
        case use
    }

    let tripId: String
    let date: String
    /// The stop it was said at. Pressed after leaving there, it means nothing.
    let stopId: String
    let kind: Kind

    /// What is next, on time.
    static let nextCategory = "sr.trip.next"
    /// A stay is over: the plan's next step, or an idea.
    static let ideaCategory = "sr.trip.next.idea"
    /// A stay is over and the plan's next step no longer fits: the idea.
    static let changedCategory = "sr.trip.next.changed"

    static let go = "sr.trip.go"
    static let use = "sr.trip.use"
    static let stayPrefix = "sr.trip.stay."

    static func stay(_ minutes: Double) -> String { stayPrefix + String(Int(minutes)) }

    static func isPress(_ action: String) -> Bool { action == go || action == use || action.hasPrefix(stayPrefix) }

    init(tripId: String, date: String, stopId: String, kind: Kind) {
        self.tripId = tripId
        self.date = date
        self.stopId = stopId
        self.kind = kind
    }

    init?(action: String, userInfo: [AnyHashable: Any]) {
        guard let trip = userInfo["tripId"] as? String, !trip.isEmpty,
              let date = userInfo["date"] as? String, !date.isEmpty,
              let stop = userInfo["stopId"] as? String, !stop.isEmpty else { return nil }
        let kind: Kind
        if action == Self.go {
            kind = .go
        } else if action == Self.use {
            kind = .use
        } else if action.hasPrefix(Self.stayPrefix), let minutes = Double(action.dropFirst(Self.stayPrefix.count)), minutes > 0 {
            kind = .stay(minutes: minutes)
        } else {
            return nil
        }
        self.init(tripId: trip, date: date, stopId: stop, kind: kind)
    }
}
