import Foundation
import UserNotifications

/// Knows when someone is at a place on the plan, tells them what is next in
/// time to leave for it, and bends when they would rather stay.
///
/// `TripOffPlan` calls `look` on everything that wakes it — an arrival, a fix,
/// its ten-minute timer — and this keeps ONE notification pending for the
/// day, for the moment it will be wanted, so it comes on time whether or not
/// the app is awake then. The deciding is `TripNextStep` and `TripNextIdeas`.
///
/// Staying longer (a button on the notification, or the Day screen) does its
/// work without another word: the rest of the day moves if every stop still
/// fits, something else worth doing is worked out for when the stay ends, and
/// the next thing said is at the end of it. A stay never runs into a booking.
/// Nothing that costs a stop happens without a press.
@MainActor
final class TripNextReminders: ObservableObject {
    static let shared = TripNextReminders()

    /// Staying longer at a stop, and then what to do after.
    struct Stay: Codable, Equatable {
        var tripId: String
        var date: String
        var stopId: String
        var nextId: String
        /// Local minutes.
        var until: Double
        /// The day was moved to match, with every stop kept.
        var moved: Bool
        /// The plan's next step still works from `until`.
        var fits: Bool
        var idea: TripNextIdeas.Idea?
        /// The time is up: the idea may be shown.
        var over = false
    }

    private struct Pending: Codable, Equatable {
        var key: String
        var fireMin: Double
        var fireAt: Date
        var title: String
        var body: String
        var category: String
    }

    private struct Kept: Codable {
        var stay: Stay?
        var pending: Pending?
        /// What has been said, "<trip>|<date>|<stop>><next>", and for when.
        var told: [String: Double] = [:]
        /// Late arrivals already given their full visit, and ideas turned
        /// down or used; each "<trip>|<date>|…".
        var settled: [String] = []
        var refused: [String] = []
    }

    private struct KeptPlaces: Codable {
        var fetchedAt: Date
        var places: [PackPlace]
    }

    /// Everything worked out about where someone is, from one place.
    struct Moment {
        var bundle: TripBundle
        var day: PlannedDay
        var clock: TripClock
        var nowMin: Double
        var marks: [String: TripStopMark]
        var step: TripNextStep.Step
        var context: TripReplan.Context
        var canEdit: Bool
    }

    @Published private(set) var stay: Stay?
    /// A walk to the next stop asked for from a notification, for the Day
    /// screen to open and clear.
    @Published var walk: PlannedRouteDetail?

    private var kept: Kept
    private var fixes: [(date: Date, at: TripLatLng)] = []
    private var places: [String: KeptPlaces] = [:]
    private var fetching: Set<String> = []

    private static let file = "next-step.json"
    private static func placesFile(_ id: String) -> String { "pack-\(id).json" }
    nonisolated static func notificationId(_ tripId: String, _ date: String) -> String { "trip-next-\(tripId)|\(date)" }

    private init() {
        kept = SRDemo.isOn ? Kept() : (TripFiles.read(Kept.self, Self.file) ?? Kept())
        stay = kept.stay
    }

    // MARK: Looking

    /// Called while a trip day runs and is not paused. `fixes` is what the
    /// day's location session has seen lately, oldest first.
    func look(tripId: String, date: String, fixes: [(date: Date, at: TripLatLng)], now: Date = Date()) {
        guard !SRDemo.isOn else { return }
        self.fixes = fixes
        if let stay, stay.tripId != tripId || stay.date != date { set(nil) }
        if noticeArrival(tripId: tripId, date: date, now: now) { return }
        guard let m = moment(tripId, date, now: now) else {
            // On the way, or nothing left to go to.
            if stay != nil { set(nil) }
            withdraw(tripId, date)
            return
        }
        if let stay, stay.stopId != m.step.stopId { set(nil) }
        if stay == nil, giveFullVisit(m, tripId: tripId, now: now) { return }

        let base = "\(tripId)|\(date)|\(m.step.stopId)>\(m.step.nextId)"
        guard let current = stay else {
            say(key: base, at: m.step.remindMin, words: TripNextStep.reminder(m.step), category: TripStepPress.nextCategory,
                lateAfter: m.step.leaveMin + TripNextStep.tooLateMin, m: m, tripId: tripId, now: now)
            return
        }
        let words = TripNextStep.after(leaving(m.step, at: max(current.until, m.nowMin)), fits: current.fits, idea: current.idea)
        let category = current.idea == nil ? TripStepPress.nextCategory
            : current.fits ? TripStepPress.ideaCategory : TripStepPress.changedCategory
        say(key: "\(base)|\(Int(current.until))", at: current.until, words: words, category: category,
            lateAfter: current.until + TripNextStep.tooLateMin, m: m, tripId: tripId, now: now)
        if m.nowMin >= current.until, !current.over {
            var over = current
            over.over = true
            set(over)
        }
    }

    /// The day is over, or its prompts were stopped.
    func stop() {
        if stay != nil { set(nil) }
        guard let pending = kept.pending else { return }
        let parts = pending.key.split(separator: "|", maxSplits: 2).map(String.init)
        if parts.count == 3 { withdraw(parts[0], parts[1]) }
    }

    /// A deleted trip leaves nothing behind.
    func forget(_ tripId: String) {
        if stay?.tripId == tripId { set(nil) }
        if kept.pending?.key.hasPrefix("\(tripId)|") == true { stop() }
        let prefix = "\(tripId)|"
        kept.told = kept.told.filter { !$0.key.hasPrefix(prefix) }
        kept.settled.removeAll { $0.hasPrefix(prefix) }
        kept.refused.removeAll { $0.hasPrefix(prefix) }
        save()
        places[tripId] = nil
        TripFiles.remove(Self.placesFile(tripId))
    }

    /// Where someone is and what is next, or nil without evidence of either.
    func moment(_ tripId: String, _ date: String, now: Date = Date()) -> Moment? {
        let store = TripStore.shared
        guard let bundle = store.bundles[tripId], let day = store.day(tripId, date), let clock = store.clock(tripId),
              clock.localDate(now) == date else { return nil }
        let nowMin = clock.minutes(now), marks = store.marks(tripId)
        guard let step = TripNextStep.step(day: day, marks: marks, seen: seen(date, clock).last, nowMin: nowMin, clock: clock) else { return nil }
        return Moment(bundle: bundle, day: day, clock: clock, nowMin: nowMin, marks: marks, step: step,
                      context: TripReplanning.context(bundle, date: date), canEdit: bundle.can.canEdit)
    }

    private func seen(_ date: String, _ clock: TripClock) -> [TripNextStep.Seen] {
        fixes.filter { clock.localDate($0.date) == date }.map { TripNextStep.Seen(at: $0.at, minute: clock.minutes($0.date)) }
    }

    /// A stay the plan was not moved for: what the Lock Screen, the widget
    /// and Home count down to, and why nobody is told they are late.
    func held(_ tripId: String, _ date: String) -> Stay? {
        stay.flatMap { $0.tripId == tripId && $0.date == date && !$0.over && !$0.moved ? $0 : nil }
    }

    /// Someone standing at a stop that no geofence said they had reached.
    /// True when it was recorded: recording looks again.
    private func noticeArrival(tripId: String, date: String, now: Date) -> Bool {
        let store = TripStore.shared
        guard let day = store.day(tripId, date), let clock = store.clock(tripId) else { return false }
        let marks = store.marks(tripId), lately = seen(date, clock)
        let progress = store.progressToTell(tripId, date, now: now)
        guard let i = TripNextStep.standing(day: day, marks: marks, fixes: lately, nowMin: clock.minutes(now),
                                            earlyLimitMin: TripArrivals.earlyLimitMin, ahead: progress?.retimeFrom) else { return false }
        // Still marked at the stop before, which has plainly been left.
        if let last = lately.last,
           let open = day.stops.last(where: { marks[$0.id]?.arrivedAt != nil && marks[$0.id]?.done != true }), let spot = open.location {
            // Two stops can be a street apart: out of the first, and nearer this one.
            let off = TripReplan.haversineM(spot, last.at)
            guard off > TripKeepUp.atStopM, let to = day.stops[i].location, TripReplan.haversineM(to, last.at) < off else { return false }
            store.record(.left, tripId: tripId, stop: open, at: now, detail: ["detected": .bool(true)])
        }
        guard store.marks(tripId)[day.stops[i].id]?.arrivedAt == nil else { return true }
        store.record(.arrived, tripId: tripId, stop: day.stops[i], at: now, detail: ["detected": .bool(true)])
        TripArrivals.shared.refresh(now: now)
        return true
    }

    /// Got here late: the visit keeps its planned length when the rest of
    /// the day still fits, so nobody is told to leave after ten minutes.
    private func giveFullVisit(_ m: Moment, tripId: String, now: Date) -> Bool {
        let stop = m.day.stops[m.step.here]
        let key = "\(tripId)|\(m.day.date)|\(stop.id)"
        guard m.canEdit, stop.kind == .wish, !kept.settled.contains(key),
              let arrivedAt = m.marks[stop.id]?.arrivedAt, m.clock.localDate(arrivedAt) == m.day.date else { return false }
        let arrived = m.clock.minutes(arrivedAt)
        let full = arrived + stop.departMin - stop.arriveMin - stop.waitSec / 60
        guard arrived - stop.arriveMin >= TripKeepUp.slackMin else { return false }
        kept.settled = recent(kept.settled + [key], date: m.day.date)
        save()
        let last = TripNextStep.lastLeave(day: m.day, here: m.step.here, context: m.context)?.minute ?? .infinity
        let until = min(full, last).rounded(.down)
        guard until > max(stop.departMin + 5, m.nowMin),
              case .fits(var option) = TripNextStep.staying(day: m.day, step: m.step, until: until, marks: m.marks, context: m.context)
        else { return false }
        let line = TripKeepUp.retimedLine(option)
        option.label = "A full visit at \(stop.title)"
        TripStore.shared.apply(option, tripId: tripId)
        TripOffPlan.shared.retimed = line
        return true
    }

    // MARK: Saying

    private func say(key: String, at fireMin: Double, words: TripNextStep.Words, category: String, lateAfter: Double,
                     m: Moment, tripId: String, now: Date) {
        // The one that was pending has gone off since.
        if let pending = kept.pending, pending.fireAt <= now {
            kept.told[pending.key] = pending.fireMin
            kept.pending = nil
            save()
        }
        // Once, unless leaving time has since moved a good way on.
        let said = kept.told[key].map { fireMin < $0 + 30 } ?? false
        if said || m.nowMin > lateAfter {
            // Nothing to say about this, so nothing older may go off either.
            if let pending = kept.pending, pending.key != key { drop(pending, tripId, m.day.date) }
            return
        }
        guard let fireAt = m.clock.date(m.day.date, minutes: fireMin) else { return }
        let next = Pending(key: key, fireMin: fireMin, fireAt: fireAt, title: words.title, body: words.body, category: category)
        guard next != kept.pending else { return }
        let id = Self.notificationId(tripId, m.day.date)
        let isNow = fireAt.timeIntervalSince(now) < 1
        if isNow {
            kept.told[key] = fireMin
            kept.told = kept.told.filter { $0.key.contains("|\(m.day.date)|") }
            kept.pending = nil
        } else {
            kept.pending = next
        }
        save()
        // The trip reminders switch is this one's too.
        guard TripReminders.enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = words.title
        content.body = words.body
        content.sound = .default
        content.threadIdentifier = "trip"
        content.categoryIdentifier = category
        content.userInfo = ["category": TripLink.category, "tripId": tripId, "date": m.day.date, "stopId": m.step.stopId]
        content.interruptionLevel = m.step.slotMin == nil ? .active : .timeSensitive
        let trigger = isNow ? nil : UNTimeIntervalNotificationTrigger(timeInterval: fireAt.timeIntervalSince(now), repeats: false)
        // The same id: the newest replaces what was pending, or shown.
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
    }

    /// Answered: what is on the lock screen about it goes.
    private func clearShown(_ tripId: String, _ date: String) {
        guard !SRDemo.isOn else { return }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationId(tripId, date)])
    }

    private func drop(_ pending: Pending, _ tripId: String, _ date: String) {
        kept.pending = nil
        save()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationId(tripId, date)])
    }

    private func withdraw(_ tripId: String, _ date: String) {
        guard kept.pending != nil || kept.told.keys.contains(where: { $0.hasPrefix("\(tripId)|\(date)|") }) else { return }
        if kept.pending != nil {
            kept.pending = nil
            save()
        }
        let ids = [Self.notificationId(tripId, date)]
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    // MARK: Staying longer

    /// Stay `minutes` more, or as long as the day allows (nil). Returns what
    /// to say about it, and whether there was time to give.
    @discardableResult
    func stayLonger(_ minutes: Double?, tripId: String, date: String, now: Date = Date()) -> (line: String, staying: Bool)? {
        guard let m = moment(tripId, date, now: now) else { return nil }
        let last = TripNextStep.lastLeave(day: m.day, here: m.step.here, context: m.context)
        guard let until = TripNextStep.until(minutes: minutes, step: m.step, day: m.day, nowMin: m.nowMin, last: last) else {
            return last.map { (TripNextStep.mustGoLine($0), false) }
        }
        clearShown(tripId, date)
        // Staying on past an idea is an answer to it: the next is another.
        if let passed = stay, passed.over, let idea = passed.idea { refuse(idea, tripId: tripId, date: date) }
        var next = Stay(tripId: tripId, date: date, stopId: m.step.stopId, nextId: m.step.nextId, until: until.minute, moved: false, fits: true)
        var otherwise: TripNextIdeas.Idea?
        var move: ReplanOption?
        switch TripNextStep.staying(day: m.day, step: m.step, until: until.minute, marks: m.marks, context: m.context) {
        case .fits(let option):
            if m.canEdit && !SRDemo.isOn {
                next.moved = true
                move = option
            }
        case .costs(let option):
            next.fits = false
            otherwise = option.flatMap { TripNextIdeas.carryOn($0, bundle: m.bundle, step: m.step) }
        }
        set(next)
        // Set first: applying looks again, and must find someone staying.
        if var move {
            move.label = "Staying longer at \(m.step.stopTitle)"
            TripStore.shared.apply(move, tripId: tripId)
        }
        if m.canEdit { think(otherwise: otherwise, now: now) }
        again(tripId, date, now: now)
        return (TripNextStep.stayingLine(until), true)
    }

    /// Something for when the stay ends. Quiet: kept until then.
    private func think(otherwise: TripNextIdeas.Idea?, now: Date) {
        guard var current = stay, !current.over, let m = moment(current.tripId, current.date, now: now),
              m.step.stopId == current.stopId else { return }
        let idea = TripNextIdeas.best(input(m, leaving: current.until)) ?? otherwise
        guard idea != current.idea, idea != nil else { return }
        current.idea = idea
        set(current)
    }

    /// With the places looked up for the trip fetched, if they were not here.
    func thinkFurther(now: Date = Date()) async {
        guard let current = stay, !current.over, let bundle = TripStore.shared.bundles[current.tripId], bundle.can.canEdit else { return }
        let had = keptPlaces(current.tripId) != nil
        await refreshPlaces(current.tripId)
        guard !had, keptPlaces(current.tripId) != nil, stay == current else { return }
        think(otherwise: current.idea, now: now)
        again(current.tripId, current.date, now: Date())
    }

    /// Ready after all: the plan comes back to now.
    func moveOn(tripId: String, date: String, now: Date = Date()) {
        guard let current = stay else { return }
        clearShown(tripId, date)
        let m = moment(tripId, date, now: now)
        set(nil)
        if let m {
            told(m, tripId: tripId)
            if current.moved, case .fits(var option) = TripNextStep.staying(
                day: shortened(m.day, m.step, to: m.nowMin), step: m.step, until: js.round(m.nowMin), marks: m.marks, context: m.context) {
                option.label = "Leaving \(m.step.stopTitle) now"
                TripStore.shared.apply(option, tripId: tripId)
            }
        }
        again(tripId, date, now: now)
    }

    /// Take the idea: worked out again from now, since it is later than it
    /// was offered for. Nil when it is in the plan; otherwise why not.
    func use(tripId: String, date: String, now: Date = Date()) -> String? {
        guard var current = stay, current.tripId == tripId, current.date == date, let idea = current.idea,
              let m = moment(tripId, date, now: now), m.step.stopId == current.stopId, m.canEdit else {
            return "That idea has gone. The plan is as it was."
        }
        clearShown(tripId, date)
        var fresh: TripNextIdeas.Idea?
        if idea.source == .carryOn {
            switch TripNextStep.staying(day: m.day, step: m.step, until: js.round(m.nowMin), marks: m.marks, context: m.context) {
            case .fits(let option): fresh = TripNextIdeas.carryOn(option, bundle: m.bundle, step: m.step)
            case .costs(let option): fresh = option.flatMap { TripNextIdeas.carryOn($0, bundle: m.bundle, step: m.step) }
            }
        } else {
            var from = m
            from.day = shortened(m.day, m.step, to: m.nowMin)
            fresh = TripNextIdeas.again(idea, input(from, leaving: js.round(m.nowMin)))
        }
        refuse(idea, tripId: tripId, date: date)
        guard let fresh else {
            current.idea = nil
            set(current)
            return "\(idea.title) no longer fits. The plan is as it was."
        }
        if let wish = fresh.wish { TripStore.shared.addStop(wish, placeId: fresh.placeId, tripId: tripId, at: now) }
        set(nil)
        // On their way there: no reminder to leave for it.
        if let today = fresh.option.days.first(where: { $0.date == date }), let i = today.index(of: m.step.stopId), i + 1 < today.stops.count {
            kept.told["\(tripId)|\(date)|\(m.step.stopId)>\(today.stops[i + 1].id)"] = today.stops[i].departMin
            save()
        }
        TripStore.shared.apply(fresh.option, tripId: tripId)
        TripLive.shared.refresh(now: now)
        return nil
    }

    /// No thanks: the plan's own next step stands.
    func turnDown() {
        guard var current = stay, let idea = current.idea else { return }
        refuse(idea, tripId: current.tripId, date: current.date)
        current.idea = nil
        set(current)
    }

    /// The way to the next stop: a walk in the app, anything else in Maps.
    func go(tripId: String, date: String, now: Date = Date()) {
        guard let m = moment(tripId, date, now: now) else { return }
        told(m, tripId: tripId)
        let from = m.day.stops[m.step.here], to = m.day.stops[m.step.next]
        if m.step.next == m.step.here + 1, let leg = m.day.leg(before: m.step.next), TripDirections.followsInApp(leg),
           let route = TripDirections.route(for: leg, from: from, to: to, tripId: tripId, date: date) {
            walk = route
        } else {
            TripDirections.openInMaps(to, mode: m.step.mode)
        }
    }

    // MARK: A press on the notification

    /// Everything but "Directions", which needs the app in front. Silence is
    /// what success sounds like; only what did not happen is said.
    func handle(_ press: TripStepPress) async {
        let now = Date()
        guard moment(press.tripId, press.date, now: now)?.step.stopId == press.stopId else { return }
        switch press.kind {
        case .go:
            return
        case .stay(let minutes):
            guard let answer = stayLonger(minutes, tripId: press.tripId, date: press.date, now: now) else { return }
            if answer.staying { await thinkFurther(now: now) } else { tell(answer.line, press) }
        case .use:
            if let why = use(tripId: press.tripId, date: press.date, now: now) { tell(why, press) }
        }
        await TripEventQueue.shared.flush()
    }

    private func tell(_ line: String, _ press: TripStepPress) {
        let content = UNMutableNotificationContent()
        content.title = line
        content.sound = .default
        content.threadIdentifier = "trip"
        content.userInfo = ["category": TripLink.category, "tripId": press.tripId, "date": press.date]
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: Self.notificationId(press.tripId, press.date), content: content, trigger: nil)
        ) { _ in }
    }

    // MARK: The places looked up for the trip

    /// Kept on the phone so an idea needs no signal. Read again twice a day.
    func refreshPlaces(_ tripId: String) async {
        guard !SRDemo.isOn, TripNetwork.shared.online, !fetching.contains(tripId) else { return }
        if let have = keptPlaces(tripId), Date().timeIntervalSince(have.fetchedAt) < 12 * 3600 { return }
        fetching.insert(tripId)
        defer { fetching.remove(tripId) }
        guard let reply = try? await TripsAPI.pack(trip: tripId) else { return }
        let fresh = KeptPlaces(fetchedAt: Date(), places: reply.places)
        places[tripId] = fresh
        TripFiles.write(fresh, Self.placesFile(tripId))
    }

    private func keptPlaces(_ tripId: String) -> KeptPlaces? {
        if let hit = places[tripId] { return hit }
        guard !SRDemo.isOn, let saved = TripFiles.read(KeptPlaces.self, Self.placesFile(tripId)) else { return nil }
        places[tripId] = saved
        return saved
    }

    // MARK: Bits

    private func input(_ m: Moment, leaving: Double) -> TripNextIdeas.Input {
        let id = m.bundle.trip.id, date = m.day.date, prefix = "\(id)|\(date)|"
        let weather = TripWeatherStore.shared.day(id, date)
        // A place already added on this phone is on the plan, whatever the kept list says.
        let used = Set(m.bundle.wishes.compactMap { $0.place?.location })
        return TripNextIdeas.Input(
            bundle: m.bundle, dayFor: { $0 == date ? m.day : TripStore.shared.day(id, $0) }, day: m.day, step: m.step, marks: m.marks,
            leaveMin: leaving, places: (keptPlaces(id)?.places ?? []).filter { !used.contains($0.place.location) },
            refused: Set(kept.refused.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }),
            wet: weather.flatMap { TripWeatherWords.rain($0, fromMin: leaving, toMin: leaving + 90) } != nil
        )
    }

    /// The step as it is when left at `minute` rather than when planned.
    private func leaving(_ step: TripNextStep.Step, at minute: Double) -> TripNextStep.Step {
        var s = step
        s.leaveMin = max(s.leaveMin, minute)
        s.arriveMin = max(s.arriveMin, minute + s.legMin)
        return s
    }

    /// The day with this stop's stay ending now, so the solver sets off now.
    private func shortened(_ day: PlannedDay, _ step: TripNextStep.Step, to minute: Double) -> PlannedDay {
        var d = day
        d.stops[step.here].departMin = min(d.stops[step.here].departMin, js.round(minute))
        return d
    }

    private func told(_ m: Moment, tripId: String) {
        kept.told["\(tripId)|\(m.day.date)|\(m.step.stopId)>\(m.step.nextId)"] = max(m.nowMin, m.step.remindMin)
        save()
    }

    private func refuse(_ idea: TripNextIdeas.Idea, tripId: String, date: String) {
        kept.refused = recent(kept.refused + ["\(tripId)|\(date)|\(idea.id)"], date: date)
        save()
    }

    /// Only the day's own: yesterday's are not needed again.
    private func recent(_ keys: [String], date: String) -> [String] { keys.filter { $0.contains("|\(date)|") } }

    private func again(_ tripId: String, _ date: String, now: Date) {
        TripLive.shared.refresh(now: now)
        if TripOffPlan.shared.isPaused(tripId, date) { return }
        look(tripId: tripId, date: date, fixes: fixes, now: now)
    }

    private func set(_ next: Stay?) {
        stay = next
        kept.stay = next
        save()
    }

    private func save() { TripFiles.write(kept, Self.file) }
}
