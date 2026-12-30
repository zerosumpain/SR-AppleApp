import Foundation

// Home as one line through the day (John, 2026-12-22: "a much cleaner, pretty
// landing page with only key facts; less modular, more integrated").
//
// Two answers, both worked out from the facts the briefing already ranks
// (`HomeBriefing.Facts`): the sentence at the top, which is about you, and the
// few stops the line runs through, which are about the day. Everything a tile
// used to say that is neither is a tap away in the tray or More, not here.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`).

/// One stop on the line.
struct HomeStop: Equatable, Identifiable {
    enum When: Equatable {
        /// Waiting on you already: late, failing, somebody's turn.
        case now
        case at(Date)
        /// Days away: a trip.
        case later(days: Int)
    }

    /// "tasks", "moves-sam": what a redraw and the UI tests know it by.
    let id: String
    /// Where a tap goes. Nil is the morning report, which is no feature's.
    let source: HomeInsight.Source?
    let title: String
    var detail: String? = nil
    /// At the right: "16:32", "Late", "5 days".
    var trailing: String? = nil
    let when: When
    var tone: HomeInsight.Tone = .plain
    /// Whose stop it is: drawn as their face, in the colour the Orbit gives them.
    var subject: String? = nil
    /// Not today: the line runs to it dotted.
    var later = false
    /// Which stops make the cut. Never drawn.
    var weight: Double = 0

    /// "Leave for Swimming, 16:32. Robin starts at 16:45"
    var spoken: String {
        let lead = [title, trailing].compactMap { $0 }.joined(separator: ", ")
        return detail.map { "\(lead). \($0)" } ?? lead
    }
}

enum HomeLine {
    /// The household in the four numbers the sentence needs.
    struct Household: Equatable {
        /// Sharing, and placed.
        var sharing = 0
        var home = 0
        /// In the family, not sharing.
        var missing = 0
        /// First names of whoever is out, never you.
        var out: [String] = []
    }

    /// Under this a step count is a phone that has just been picked up.
    static let stepsWorthSaying = 500
    static let limit = 4
    /// Where the day the morning report was last opened is kept.
    static let reportKey = "home-report-read"

    // MARK: - The sentence

    /// `quiet`: nothing on the line today. `shows` is the reader's switches.
    static func sentence(_ f: HomeBriefing.Facts, name: String?, household: Household?, quiet: Bool,
                         shows: (HomeInsight.Source) -> Bool = { _ in true }) -> LineSentence {
        let hour = self.hour(f)
        let part = hour < 5 ? "Hello" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        let first = name?.split(separator: " ").first.map(String.init)
        let greeting = LineSentence.Run(first.map { "\(part), \($0)." } ?? "\(part).")
        let evening = hour >= 18 || hour < 5
        if evening, quiet, let settled = settled(f, household, shows: shows) {
            return LineSentence(runs: [greeting, .init(" ")] + settled)
        }
        let body = you(f, shows: shows) ?? whereabouts(household)
        return LineSentence(runs: body.map { [greeting, .init(" ")] + $0 } ?? [greeting])
    }

    /// The end of a quiet day. Only when everybody sharing is home, and it
    /// never speaks for somebody who is not sharing.
    private static func settled(_ f: HomeBriefing.Facts, _ household: Household?,
                                shows: (HomeInsight.Source) -> Bool) -> [LineSentence.Run]? {
        guard let h = household, h.sharing >= 2, h.home == h.sharing else { return nil }
        let who = LineSentence.Run(h.missing == 0 ? "Everyone is home" : "Everyone sharing is home", .strong)
        guard shows(.rings), ringsClosed(f.rings) else { return [who, .init(" and nothing needs you.")] }
        return [who, .init(", nothing needs you, and "), .init("your rings are closed", .good), .init(".")]
    }

    /// You, in one sentence: readiness, last night and today's steps, or as
    /// much of that as this phone knows.
    private static func you(_ f: HomeBriefing.Facts, shows: (HomeInsight.Source) -> Bool) -> [LineSentence.Run]? {
        let readiness = shows(.readiness) ? f.readiness : nil
        let night = shows(.sleep) ? f.vitals.first { $0.key == "sleep" && $0.value > 0 }?.shown : nil
        let mine = f.steps.first(where: \.me)?.steps ?? 0
        let steps: LineSentence.Run? = shows(.steps) && mine >= stepsWorthSaying
            ? .init("\(HomeBriefing.grouped(mine)) steps", .strong) : nil

        if let readiness {
            let score = Int(readiness.score.rounded())
            let label = readiness.label.lowercased()
            var runs: [LineSentence.Run] = label == "primed"
                ? [.init("You’re "), .init("primed at \(score)", .good)]
                : [.init("Readiness is "), .init("\(score)", score < 40 ? .bad : .strong)]
            if let night { runs += [.init(" after "), .init(night, .strong), .init(" asleep")] }
            if let steps { runs += [.init(", with "), steps, .init(" so far")] }
            return runs + [.init(".")]
        }
        if let night {
            guard let steps else { return [.init("You slept "), .init(night, .strong), .init(".")] }
            return [.init("You slept "), .init(night, .strong), .init(" and have walked "), steps, .init(" so far.")]
        }
        return moving(shows(.rings) ? f.rings : [], steps: shows(.steps) ? mine : 0)
    }

    /// From a phone with no site behind it: how far you have walked, and how
    /// the Move ring is getting on. Nil with neither. Health opens on it too.
    static func moving(_ rings: [HomeBriefing.Ring], steps: Int) -> [LineSentence.Run]? {
        let ring = moveRing(rings)
        guard steps >= stepsWorthSaying else {
            return ring.map { [LineSentence.Run($0[0].text.uppercasedFirst, $0[0].weight)] + $0.dropFirst() + [.init(".")] }
        }
        var runs: [LineSentence.Run] = [.init("You’ve walked "), .init("\(HomeBriefing.grouped(steps)) steps", .strong), .init(" so far")]
        if let ring { runs += [.init(" and ")] + ring }
        return runs + [.init(".")]
    }

    /// "your Move ring is 64% there".
    private static func moveRing(_ rings: [HomeBriefing.Ring]) -> [LineSentence.Run]? {
        guard let move = rings.first(where: { $0.key == "move" }), move.goal > 0 else { return nil }
        if ringsClosed(rings) { return [.init("your rings are "), .init("all closed", .good)] }
        if move.fraction >= 1 { return [.init("your Move ring is "), .init("closed", .good)] }
        return [.init("your Move ring is "), .init("\(Int((move.fraction * 100).rounded(.down)))% there", .strong)]
    }

    private static func ringsClosed(_ all: [HomeBriefing.Ring]) -> Bool {
        let rings = all.filter { $0.goal > 0 }
        return rings.contains { $0.key == "move" } && rings.allSatisfy { $0.fraction >= 1 }
    }

    /// Nothing known about you: the family, then.
    private static func whereabouts(_ household: Household?) -> [LineSentence.Run]? {
        guard let h = household, h.sharing > 0 else { return nil }
        switch h.out.count {
        case 0:
            guard h.home == h.sharing, h.sharing >= 2 else { return nil }
            return [.init(h.missing == 0 ? "Everyone is home" : "Everyone sharing is home", .strong), .init(".")]
        case 1: return [.init("\(h.out[0]) is out", .strong), .init(".")]
        default: return [.init("\(h.out.count) of the family are out", .strong), .init(".")]
        }
    }

    // MARK: - The stops

    /// What the line runs through: the few things that most need knowing, in
    /// the order they happen. `report`: the owner's morning report is out and
    /// unread. Empty when nothing needs you. PURE.
    static func stops(_ f: HomeBriefing.Facts, report: Bool = false, limit: Int = limit,
                      shows: (HomeInsight.Source) -> Bool = { _ in true }) -> [HomeStop] {
        let diary = shows(.diary) ? self.diary(f) : []
        let moves = shows(.moves) ? self.moves(f, beside: shows(.diary) ? f.diary : []) : []
        let single: [HomeStop?] = [
            report ? HomeStop(id: "report", source: nil, title: "Morning report", detail: "Your day, written up",
                              trailing: "Read", when: .now, weight: 90) : nil,
            watch(f), waiting(f), trip(f), tasks(f), mentions(f), games(f), flows(f), daydream(f), research(f),
        ]
        let all = single.compactMap { $0 }.filter { $0.source.map(shows) ?? true } + diary + moves
        // A stable order for equals, so a redraw never swaps two stops.
        let kept = all.sorted { ($0.weight, $1.id) > ($1.weight, $0.id) }.prefix(max(0, limit))
        return kept.sorted { a, b in
            let ka = order(a), kb = order(b)
            return ka != kb ? ka < kb : (a.weight, b.id) > (b.weight, a.id)
        }
    }

    /// Waiting now, then by the clock, then days away.
    private static func order(_ stop: HomeStop) -> Double {
        switch stop.when {
        case .now: return 0
        case .at(let date): return date.timeIntervalSince1970
        case .later(let days): return 1e11 + Double(days)
        }
    }

    /// Something off the family's usual pattern, when the desk calls it an
    /// alert. Its quieter `watch` (a phone gone quiet) is on the Orbit already.
    private static func watch(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard let item = f.watch.first(where: \.alert) else { return nil }
        return HomeStop(id: "watch", source: .watch, title: item.title, detail: HomeBriefing.firstSentence(item.detail),
                        when: .now, tone: .bad, weight: 96)
    }

    /// The rest of today's diary by when to leave, and the first of tomorrow's.
    private static func diary(_ f: HomeBriefing.Facts) -> [HomeStop] {
        let calendar = self.calendar(f)
        let ahead = f.diary.enumerated().filter { $0.element.start > f.now }.sorted { $0.element.start < $1.element.start }
        var out: [HomeStop] = []
        for (index, item) in ahead where calendar.isDate(item.start, inSameDayAs: f.now) {
            let starts = item.who.map { "\($0) starts at \(clock(item.start, f))" } ?? "Starts at \(clock(item.start, f))"
            guard let leave = item.leaveBy else {
                let minutes = item.start.timeIntervalSince(f.now) / 60
                out.append(HomeStop(id: "diary-\(index)", source: .diary, title: item.title, detail: item.place,
                                    trailing: clock(item.start, f), when: .at(item.start), subject: item.subject,
                                    weight: max(50, 74 - minutes / 15)))
                continue
            }
            let minutes = leave.timeIntervalSince(f.now) / 60
            let due = minutes <= 0
            out.append(HomeStop(id: "diary-\(index)", source: .diary, title: "Leave for \(item.title)", detail: starts,
                                trailing: due ? "Now" : clock(leave, f), when: due ? .now : .at(leave),
                                tone: minutes <= 15 ? .warn : .plain, subject: item.subject,
                                weight: due ? 97 : max(58, 92 - minutes / 4)))
        }
        if let (index, item) = ahead.first(where: { isTomorrow($0.element.start, f, calendar) }).map({ ($0.offset, $0.element) }) {
            let detail = ["Tomorrow", item.who, item.place].compactMap { $0 }.joined(separator: " · ")
            out.append(HomeStop(id: "diary-\(index)", source: .diary, title: item.title, detail: detail,
                                trailing: clock(item.start, f), when: .at(item.start), subject: item.subject, later: true,
                                weight: 42))
        }
        return out
    }

    /// Each person's next move in the next four hours. You know when you are
    /// on your way somewhere, so your own arrival is left out; and a move the
    /// diary already has (the same person, the same place or time) is said once.
    private static func moves(_ f: HomeBriefing.Facts, beside diary: [HomeBriefing.Diary]) -> [HomeStop] {
        var seen: Set<String> = []
        return f.moves
            .filter { $0.leaveAt > f.now.addingTimeInterval(-600) || $0.arriving }
            .filter { $0.leaveAt.timeIntervalSince(f.now) <= 4 * 3600 && !($0.isSelf && $0.arriving) }
            .sorted { $0.leaveAt < $1.leaveAt }
            .compactMap { move -> HomeStop? in
                let key = move.subject ?? move.name
                guard !diary.contains(where: { same($0, move) }), seen.insert(key).inserted else { return nil }
                let home = move.to.lowercased() == "home"
                let id = "moves-\(key)"
                if move.arriving {
                    let at = move.arriveFrom ?? move.leaveAt
                    return HomeStop(id: id, source: .moves, title: home ? "\(move.name) gets home" : "\(move.name) gets to \(move.to)",
                                    detail: "On the way now", trailing: clock(at, f), when: .at(max(at, f.now)),
                                    subject: move.subject, weight: 76)
                }
                let minutes = move.leaveAt.timeIntervalSince(f.now) / 60
                let title = move.isSelf ? (home ? "You head home" : "You leave for \(move.to)")
                    : (home ? "\(move.name) heads home" : "\(move.name) leaves for \(move.to)")
                if minutes <= 0 {
                    return HomeStop(id: id, source: .moves, title: title, detail: "Usually \(clock(move.leaveAt, f))",
                                    trailing: "Due", when: .now, tone: .warn, subject: move.subject, weight: 72)
                }
                let there = move.arriveFrom.map { (home ? "Back around " : "There around ") + clock($0, f) }
                return HomeStop(id: id, source: .moves, title: title, detail: there ?? "In \(HomeBriefing.duration(Int(minutes.rounded())))",
                                trailing: clock(move.leaveAt, f), when: .at(move.leaveAt), subject: move.subject,
                                weight: max(45, 82 - minutes / 4) - (move.isSelf ? 12 : 0))
            }
    }

    private static func same(_ item: HomeBriefing.Diary, _ move: HomeBriefing.Move) -> Bool {
        // An entry with nobody named on it is the owner's own.
        guard item.subject == nil ? move.isSelf : item.subject == move.subject else { return false }
        if let place = item.place, place.lowercased() == move.to.lowercased() { return true }
        return abs((item.leaveBy ?? item.start).timeIntervalSince(move.leaveAt)) <= 30 * 60
    }

    /// The trip on now, by its next stop — while one runs it IS the day, so it
    /// always makes the cut; or the next one, by the days to it.
    private static func trip(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard let trip = f.trip else { return nil }
        guard let days = trip.days else {
            let rain = f.tripWeather.flatMap { $0.tomorrow ? nil : $0.rain }
            let detail = rain ?? [HomeBriefing.progress(trip), trip.place].compactMap { $0 }.joined(separator: " · ")
            guard let stop = trip.nextStop else {
                let done = trip.stopsTotal != nil && trip.stopsDone == trip.stopsTotal
                return HomeStop(id: "trip", source: .trip, title: trip.place, detail: done ? "Every stop done today" : "Your trip today",
                                when: .now, tone: done ? .good : .plain, weight: 70)
            }
            guard let leave = trip.leaveInMinutes, leave <= 90 else {
                return HomeStop(id: "trip", source: .trip, title: "Next: \(stop)", detail: detail, when: .now, weight: 88)
            }
            return HomeStop(id: "trip", source: .trip, title: "Leave for \(stop)", detail: detail,
                            trailing: leave <= 0 ? "Now" : "\(leave) min",
                            when: leave <= 0 ? .now : .at(f.now.addingTimeInterval(Double(leave) * 60)),
                            tone: leave <= 0 ? .warn : .plain, weight: leave <= 0 ? 95 : 93 - Double(leave) / 6)
        }
        guard days >= 1, days <= 30 else { return nil }
        let asked = trip.questions > 0 ? "\(trip.questions) quick question\(trip.questions == 1 ? "" : "s") first" : nil
        let rain = f.tripWeather.flatMap { $0.tomorrow ? $0.rain : nil }
        return HomeStop(id: "trip", source: .trip, title: trip.place, detail: asked ?? rain ?? "Nothing left to answer",
                        trailing: days == 1 ? "Tomorrow" : "\(days) days", when: .later(days: days), later: true,
                        weight: 40 + (days <= 3 ? 20 : days <= 7 ? 10 : 0) + (asked == nil ? 0 : 15))
    }

    /// Late, waiting on you to confirm, or due today. A list with none of
    /// those is not news.
    private static func tasks(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard let t = f.tasks else { return nil }
        if t.overdue > 0 {
            let more = t.overdue - 1
            return HomeStop(id: "tasks", source: .tasks, title: t.overdueTitle ?? "Tasks to do",
                            detail: more > 0 ? "And \(more) more late" : t.overdueSince.map { "Was due \($0)" } ?? "Past its day", trailing: "Late",
                            when: .now, tone: .bad, weight: 86)
        }
        if t.parent, t.awaiting > 0 {
            return HomeStop(id: "tasks", source: .tasks, title: t.awaiting == 1 ? "A task to confirm" : "\(t.awaiting) tasks to confirm",
                            detail: "Done, and waiting for you", when: .now, weight: 62)
        }
        guard let title = t.nextTitle, t.nextDue?.lowercased().contains("today") == true else { return nil }
        return HomeStop(id: "tasks", source: .tasks, title: title, detail: "Due today", trailing: "Today", when: .now, weight: 56)
    }

    private static func mentions(_ f: HomeBriefing.Facts) -> HomeStop? {
        let recent = f.mentions.filter { f.now.timeIntervalSince($0.at) <= 12 * 3600 }.sorted { $0.at > $1.at }
        guard let newest = recent.first else { return nil }
        let title = recent.count == 1 ? "\(newest.from) mentioned you" : "\(recent.count) mentions of you"
        return HomeStop(id: "mentions", source: .mentions, title: title, detail: "In msg family",
                        trailing: ago(f.now.timeIntervalSince(newest.at)), when: .now, weight: 66)
    }

    /// Only when a run has something new since it was last read.
    private static func research(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard let new = f.research else { return nil }
        return HomeStop(id: "research", source: .research, title: new.title, detail: new.detail.isEmpty ? nil : new.detail,
                        when: .now, weight: 52)
    }

    /// Your move, else an invitation.
    private static func games(_ f: HomeBriefing.Facts) -> HomeStop? {
        if let turn = f.turns.first {
            return HomeStop(id: "games", source: .turn,
                            title: f.turns.count == 1 ? "Your move in \(turn.game)" : "\(f.turns.count) games wait on you",
                            detail: f.turns.count == 1 ? turn.with.map { "\($0) is waiting" } : f.turns.prefix(3).map(\.game).joined(separator: ", "),
                            when: .now, weight: 64)
        }
        guard let invite = f.invites.first else { return nil }
        return HomeStop(id: "games", source: .games, title: "\(invite.host) wants to play", detail: invite.game, when: .now, weight: 63)
    }

    /// Everything held up until he answers, as one stop: it opens the list.
    private static func waiting(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard let w = f.waiting else { return nil }
        return HomeStop(id: "waiting", source: .waiting, title: w.title, detail: w.detail, trailing: w.figure ?? (w.holding ? "Now" : nil),
                        when: .now, tone: w.holding ? .bad : .plain, weight: HomeBriefing.waitingWeight(w))
    }

    private static func flows(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard let first = f.failingFlows.first else { return nil }
        let n = f.failingFlows.count
        return HomeStop(id: "flows", source: .flows, title: n == 1 ? first : "\(n) flows failing",
                        detail: n == 1 ? "This flow is failing" : f.failingFlows.prefix(2).joined(separator: ", "),
                        trailing: n == 1 ? "Failing" : nil, when: .now, tone: .bad, weight: 60)
    }

    private static func daydream(_ f: HomeBriefing.Facts) -> HomeStop? {
        guard f.toDecide > 0 else { return nil }
        return HomeStop(id: "daydream", source: .daydream, title: "\(f.toDecide) to decide in Daydream", detail: f.decideTitle,
                        when: .now, weight: 44)
    }

    // MARK: - Words and clocks

    /// "Now", "12 min ago", "2 h ago", "3 days ago". Whole hours: it is a glance.
    static func ago(_ seconds: TimeInterval) -> String {
        let minutes = Int(max(0, seconds) / 60)
        if minutes < 1 { return "Now" }
        if minutes < 60 { return "\(minutes) min ago" }
        if minutes < 1440 { return "\(minutes / 60) h ago" }
        return minutes < 2880 ? "1 day ago" : "\(minutes / 1440) days ago"
    }

    /// The report is written at 7:00 and is the morning's: from then until
    /// noon, until it has been opened that day. `read` is the day it last was.
    static func reportWaiting(now: Date, zone: TimeZone = .current, read: String) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return (7..<12).contains(calendar.component(.hour, from: now)) && read != day(now, zone: zone)
    }

    /// "2026-12-22", in the phone's zone.
    static func day(_ date: Date, zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    private static func calendar(_ f: HomeBriefing.Facts) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = f.zone
        return calendar
    }

    static func hour(_ f: HomeBriefing.Facts) -> Int { calendar(f).component(.hour, from: f.now) }

    private static func isTomorrow(_ date: Date, _ f: HomeBriefing.Facts, _ calendar: Calendar) -> Bool {
        calendar.date(byAdding: .day, value: 1, to: f.now).map { calendar.isDate(date, inSameDayAs: $0) } ?? false
    }

    private static func clock(_ date: Date, _ f: HomeBriefing.Facts) -> String { HomeBriefing.clock(date, f.zone) }
}

extension String {
    var uppercasedFirst: String { prefix(1).uppercased() + dropFirst() }
}
