import Foundation

/// What the app knows right now, gathered from the stores Home already keeps
/// fresh into the plain `HomeBriefing.Facts` its rules read.
///
/// Whoever draws from it observes the stores; `gather` only reads them, and
/// asks the site for nothing.
@MainActor
enum HomeFacts {
    /// When the boards were last read, by whoever was in front: Chat opens on
    /// the same facts, and reads them again only when Home has not lately.
    private(set) static var read: Date?
    private static let boards = SharedRead()

    /// The boards the facts come from: what is waiting on the owner, what is
    /// failing, who is where in the steps, what is late, who said what, what
    /// is next.
    static func loadBoards() async {
        await boards.join {
            // Beside the others: it asks everything on the site that can stop.
            async let waiting: Void = WaitingStore.shared.load()
            async let research: Void = ResearchNewStore.shared.load(allowed: AccessStore.shared.research)
            if AccessStore.ownerSite { await FlowAttentionStore.shared.load() }
            if AccessStore.shared.familyBoards {
                await FamilyStepsStore.shared.load()
                await FamilyTasksStore.shared.load()
                await FamilyMessagesStore.shared.load()
                // Every read of it also reschedules this phone's leave-by reminders.
                await FamilyForecastStore.shared.load()
            }
            await waiting
            await research
            read = Date()
        }
    }

    /// The site's figures, news, workflows and Daydream are the owner's. The
    /// stores are kept from page to page, so while the owner is looking at the
    /// app as somebody else they still hold them, and must not be read.
    static func gather(now: Date, health: TodayHealth?, rings: ActivityRingsStore.Rings?, news: TodayNews?,
                       household: HouseholdView?, flows: FlowAttentionStore, games: GamesStore) -> HomeBriefing.Facts {
        var f = HomeBriefing.Facts(now: now)
        let owner = AccessStore.ownerSite
        let health = owner ? health : nil, news = owner ? news : nil
        f.known = known(flows)
        if let readiness = health?.readiness {
            f.readiness = .init(score: readiness.score, label: readiness.label, recommendation: readiness.recommendation)
        }
        // Steps is the race's, which is today's; the site's figure is yesterday's.
        f.vitals = (health?.figures ?? []).filter { $0.measured && $0.key != "steps" }.map {
            .init(key: $0.key, label: $0.label, value: $0.value, shown: $0.displayWithUnit,
                  delta: $0.delta, deltaDisplay: $0.deltaDisplay, improving: $0.improving)
        }
        f.rings = self.rings(rings)
        f.steps = steps()
        f.stepsYesterdayLeader = FamilyStepsStore.shared.shown?.yesterday?.leaderName
        if let board = FamilyTasksStore.shared.board {
            let summary = FamilyTasksSummary.make(board, now: now, limit: 50)
            let overdue = summary.next.filter(\.overdue)
            f.tasks = .init(toDo: summary.toDo, overdue: overdue.count, awaiting: summary.awaiting, parent: summary.parent,
                            owedPence: summary.owedPence, overdueTitle: overdue.first?.title,
                            nextTitle: summary.next.first?.title, nextDue: summary.next.first?.due,
                            // The list says "Overdue · Mon 21 Dec".
                            overdueSince: overdue.first?.due?.components(separatedBy: " · ").dropFirst().last)
        }
        if let desk = FamilyForecastStore.shared.forecast { add(desk, household: household, to: &f) }
        f.trip = trip(now: now)
        f.tripWeather = tripWeather(now: now)
        if AccessStore.shared.research, let line = ResearchWords.homeLine(ResearchNewStore.shared.new) {
            f.research = .init(title: line.title, detail: line.detail, runId: line.runId)
        }
        if owner {
            f.waiting = WaitingStore.shared.summary
            // One that failed, or that jkai has a question about, is among what
            // is waiting, so it is said once.
            f.failingFlows = f.waiting?.flows == true ? [] : flows.all.filter(FlowStats.isFailing).map(\.title)
            f.toDecide = DaydreamStore.shared.pipeline?.decide ?? 0
            f.decideTitle = DaydreamStore.shared.firstToDecide?.title
        }
        f.newsUnseen = news?.unseen ?? 0
        f.topStory = news?.stories.first?.title
        f.invites = games.invites.map { .init(host: $0.hostName, game: GameNames.title($0.game)) }
        // "Sam is waiting" names the room's host — unless the host is you.
        let myName = household?.people.first(where: \.isSelf)?.name
        f.turns = games.rooms.filter(\.myTurn).map { room in
            .init(game: GameNames.title(room.game),
                  with: room.hostName.isEmpty || room.hostName == myName ? nil : first(room.hostName))
        }
        f.mentions = mentions()
        let messages = FamilyMessagesStore.shared
        if let line = messages.latestLine, let at = messages.lastActivity {
            f.message = .init(line: line, at: at, mine: line.hasPrefix("You: "))
        }
        return f
    }

    /// Late tasks, the diary, the workflows and jkai have all answered, so
    /// nothing from them is news rather than a silence.
    private static func known(_ flows: FlowAttentionStore) -> Bool {
        AccessStore.shared.familyBoards && FamilyTasksStore.shared.board != nil && FamilyForecastStore.shared.forecast != nil
            && ((flows.loaded && WaitingStore.shared.held != nil) || !AccessStore.ownerSite)
    }

    /// The line's tail: `tail` is what Home fetched for it alone, and the rest
    /// is what the page already has. Today's own figures stand in, without
    /// their trends, until the longer answer lands.
    static func body(_ tail: HomeBody.Facts, health: TodayHealth?, facts: HomeBriefing.Facts) -> HomeBody.Facts {
        var f = tail
        let health = AccessStore.ownerSite ? health : nil
        let known = Set(tail.figures.map(\.key))
        f.figures += (health?.figures ?? []).filter { $0.measured && !known.contains($0.key) }.map(figure)
        f.rings = facts.rings
        f.steps = facts.steps
        return f
    }

    static func rings(_ rings: ActivityRingsStore.Rings?) -> [HomeBriefing.Ring] {
        (rings?.all ?? []).compactMap { $0 }.map {
            .init(key: $0.key, label: $0.label, value: $0.value, goal: $0.goal, unit: $0.unit)
        }
    }

    /// Today's race, by first name.
    static func steps() -> [HomeBriefing.Stepper] {
        (FamilyStepsStore.shared.shown?.people ?? []).map { .init(name: first($0.name), steps: $0.steps, me: $0.me) }
    }

    /// The site's longer answer, with the fortnight behind each figure, for
    /// the foot of Home and for Health.
    static func add(_ summary: HealthSummary, week: ActivitiesStore, to f: inout HomeBody.Facts) {
        // Steps is the race's, which is today's; the site's is yesterday's.
        f.figures = summary.figures.filter { $0.measured && $0.key != "steps" }.map(figure)
        f.week = summary.week.map { .init(activities: $0.activities, distanceKm: $0.distanceKm, minutes: $0.durationMinutes) }
        if week.state == .loaded { f.weekDays = ActivityWeekDay.lastSeven(week.rows).map(\.km) }
    }

    static func figure(_ f: HealthFigure) -> HomeBody.Figure {
        .init(key: f.key, value: f.value, shown: f.displayWithUnit, delta: f.delta, series: f.series ?? [])
    }

    /// The household in the numbers Home's sentence needs. Nil with nobody in it.
    static func household(_ view: HouseholdView?) -> HomeLine.Household? {
        guard let view, !view.people.isEmpty else { return nil }
        let sharing = view.people.filter { $0.status != "off" && $0.position != nil }
        return .init(sharing: sharing.count, home: sharing.filter { $0.status == "home" }.count,
                     missing: view.people.count - sharing.count,
                     out: sharing.filter { $0.status == "out" && !$0.isSelf }.map { first($0.name) })
    }

    nonisolated static func first(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    /// The travel desk: what is off its pattern, who moves next, the diary.
    private static func add(_ desk: FamilyForecast, household: HouseholdView?, to f: inout HomeBriefing.Facts) {
        let me = household?.people.first(where: \.isSelf)?.subject
        let names = desk.names
        f.watch = desk.watch.map { .init(title: $0.title, detail: $0.detail, alert: $0.severity == "alert") }
        f.moves = desk.next.compactMap { move -> HomeBriefing.Move? in
            guard let leave = parseTimestamp(move.leaveAt) else { return nil }
            return .init(name: names[move.subject].map(first) ?? "Someone", isSelf: move.subject == me, to: move.to, leaveAt: leave,
                         arriving: move.kind == "arriving", arriveFrom: parseTimestamp(move.arriveFrom), subject: move.subject)
        }
        // With this phone's own corrections: a journey waved off, or sent
        // somewhere else, must not come back here.
        guard let upcoming = JourneyCorrections.shared.apply(desk.upcoming), upcoming.available else { return }
        f.diary = upcoming.items.compactMap { item -> HomeBriefing.Diary? in
            guard let start = parseTimestamp(item.start) else { return nil }
            // One person, and not you: their name and their face.
            let who = item.subjects.count == 1 && item.subjects[0] != me ? item.subjects[0] : nil
            return .init(title: item.title, start: start, leaveBy: item.leaveBy.flatMap(parseTimestamp),
                         place: item.place.isEmpty ? nil : item.place, subject: who, who: who.flatMap { names[$0] }.map(first))
        }
    }

    /// Lines from somebody else since msg family was last open here that
    /// name you — the rule msg family's own "Mentions you" uses.
    private static func mentions() -> [HomeBriefing.Mention] {
        let messages = FamilyMessagesStore.shared
        guard let me = messages.myName else { return [] }
        let since = messages.readAt ?? .distantPast
        let lines: [(who: String, mine: Bool, body: String, at: String)] = (messages.feed?.messages ?? []).flatMap { message in
            [(who: message.fromName, mine: message.mine, body: message.body, at: message.at)]
                + message.replies.map { (who: $0.fromName, mine: $0.mine, body: $0.body, at: $0.at) }
        }
        return lines.compactMap { line -> HomeBriefing.Mention? in
            guard !line.mine, let at = parseTimestamp(line.at), at > since,
                  FamilyMessageTools.mentions(line.body, name: me) else { return nil }
            return .init(from: first(line.who), at: at)
        }
    }

    /// The weather where the trip is, on its day: today while it runs, or
    /// tomorrow on the eve of it — from the forecast the trip keeps.
    private static func tripWeather(now: Date) -> HomeBriefing.TripWeather? {
        let trips = TripStore.shared, weather = TripWeatherStore.shared
        if let running = trips.running(now: now),
           let day = weather.day(running.bundle.trip.id, running.date) {
            return .init(place: HomeTripWords.place(running.bundle.trip.destination), line: TripWeatherWords.line(day),
                         rain: TripWeatherWords.rain(day), tomorrow: false)
        }
        guard let next = trips.upcoming(now: now) else { return nil }
        let clock = TripClock(next.timeZone)
        guard clock.days(from: clock.localDate(now), to: next.startDate) == 1,
              let day = weather.day(next.id, next.startDate) else { return nil }
        return .init(place: HomeTripWords.place(next.destination), line: TripWeatherWords.line(day),
                     rain: TripWeatherWords.rain(day), tomorrow: true)
    }

    /// The running trip's next stop, or the next trip's countdown.
    private static func trip(now: Date) -> HomeBriefing.Trip? {
        let trips = TripStore.shared
        if let running = trips.running(now: now) {
            let id = running.bundle.trip.id
            let stops = trips.day(id, running.date)?.stops ?? []
            let progress = trips.progressToTell(id, running.date, now: now)
            let next = progress?.next.flatMap { stops.indices.contains($0) ? stops[$0] : nil }
            let clock = TripClock(running.bundle.trip.timeZone)
            let leave = progress?.leaveMin.map { Int(($0 - clock.minutes(now)).rounded()) }
            return .init(place: HomeTripWords.place(running.bundle.trip.destination), days: nil, questions: 0,
                         nextStop: next?.title, leaveInMinutes: leave,
                         stopsDone: progress.map { done in stops.filter { done.doneStopIds.contains($0.id) }.count },
                         stopsTotal: stops.isEmpty ? nil : stops.count)
        }
        guard let next = trips.upcoming(now: now) else { return nil }
        let clock = TripClock(next.timeZone)
        let days = clock.days(from: clock.localDate(now), to: next.startDate)
        return .init(place: HomeTripWords.place(next.destination), days: days,
                     questions: HomeTripWords.openQuestions(trips.bundles[next.id]).count, nextStop: nil, leaveInMinutes: nil)
    }
}
