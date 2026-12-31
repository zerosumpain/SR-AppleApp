import Foundation

// Chat, opening on your day (John, 2026-12-22: "an overhaul of the chat
// interface in a way that adds value").
//
// The page used to open on a button and four fixed questions, whatever the
// day. What it says now is worked out from what the app already knows
// (`HomeBriefing.Facts`, the threads, and an answer's own tools and desk
// page), so no question is offered that has nothing behind it:
//
// - the sentence: what jkai has for you, or what of today is pressing;
// - the asks: up to four questions about today, each with why it is there;
// - what an answer looked up, in words rather than tool names;
// - what to do with an answer: the page it used, or the next question.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`).

/// A question worth asking now.
struct ChatAsk: Equatable, Hashable, Identifiable {
    /// "task", "heart": what a redraw and the UI tests know it by.
    let id: String
    /// "Why is my heart rate up?"
    let label: String
    /// Why it is here: "Resting 58 bpm, 6 above your normal". Nil for the
    /// ones that are always worth asking.
    var why: String? = nil
    /// The whole question, as jkai is sent it.
    let prompt: String
    let icon: String
    /// What it is about: its colour. Nil is jkai's own.
    var source: HomeInsight.Source? = nil
}

/// Something to do with an answer.
struct ChatNext: Equatable, Identifiable {
    enum Act: Equatable {
        /// Sent as it reads.
        case send(String)
        /// Longer than its label: put in the box, to be read first.
        case compose(String)
        /// A page of the app.
        case page(ChatPage)
        /// A link the answer's desk page carried.
        case link(String)
        /// The answer's own desk page.
        case desk
    }

    let id: String
    let label: String
    let icon: String
    let act: Act
}

/// The app's pages an answer can have come from.
enum ChatPage: String, CaseIterable {
    case health, coach, goals, sleep, activities, family, tasks, trips, drive, flows, news

    var label: String {
        switch self {
        case .health: return "Open Health"
        case .coach: return "Open your coach"
        case .goals: return "Open your goals"
        case .sleep: return "Open Sleep"
        case .activities: return "Open activities"
        case .family: return "Open Family"
        case .tasks: return "Open Tasks"
        case .trips: return "Open Trips"
        case .drive: return "Open Drive"
        case .flows: return "Open Flows"
        case .news: return "Open News"
        }
    }

    var icon: String {
        switch self {
        case .health: return "heart.fill"
        case .coach: return "figure.strengthtraining.traditional"
        case .goals: return "target"
        case .sleep: return "bed.double.fill"
        case .activities: return "figure.run"
        case .family: return "person.2.fill"
        case .tasks: return "checklist"
        case .trips: return "suitcase.rolling.fill"
        case .drive: return "folder.fill"
        case .flows: return "point.3.connected.trianglepath.dotted"
        case .news: return "newspaper.fill"
        }
    }
}

enum ChatLine {
    static let askLimit = 4
    static let nextLimit = 3

    // MARK: - The sentence

    /// The threads with something to say for themselves, by title.
    struct Live: Equatable {
        var waiting: [String] = []
        var replies: [String] = []
        var running: [String] = []

        var isEmpty: Bool { waiting.isEmpty && replies.isEmpty && running.isEmpty }
    }

    /// What jkai has for you comes first. With nothing from jkai it is the
    /// day's most pressing two facts, and an offer.
    static func sentence(_ f: HomeBriefing.Facts, name: String?, live: Live) -> LineSentence {
        let hour = HomeLine.hour(f)
        let part = hour < 5 ? "Hello" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        let first = name?.split(separator: " ").first.map(String.init)
        var runs: [LineSentence.Run] = [.init(first.map { "\(part), \($0). " } ?? "\(part). ")]
        let clauses = live.isEmpty ? pressing(f) : jkais(live)
        guard !clauses.isEmpty else {
            return LineSentence(runs: runs + (f.known ? [.init("Nothing is pressing. ")] : []) + [.init("Ask me anything.", .strong)])
        }
        for (index, clause) in clauses.enumerated() {
            if index > 0 { runs.append(.init(index == clauses.count - 1 ? " and " : ", ")) }
            runs += clause
        }
        runs.append(.init(live.isEmpty ? ". Shall we sort it?" : "."))
        return LineSentence(runs: runs)
    }

    /// The first of them by name when it is only one, the rest as a count:
    /// they are all on the line just below.
    private static func jkais(_ live: Live) -> [[LineSentence.Run]] {
        var out: [[LineSentence.Run]] = []
        if live.waiting.count == 1 {
            out.append([.init(quoted(live.waiting[0]), .bad), .init(" is waiting on you")])
        } else if live.waiting.count > 1 {
            out.append([.init("\(live.waiting.count) threads", .bad), .init(" are waiting on you")])
        }
        if live.replies.count == 1 {
            out.append(out.isEmpty ? [.init("Your answer on "), .init(quoted(live.replies[0]), .strong), .init(" is ready")]
                                   : [.init("an answer", .strong), .init(" is ready")])
        } else if live.replies.count > 1 {
            out.append([.init("\(live.replies.count) answers", .strong), .init(" are ready")])
        }
        if live.running.count == 1 {
            out.append([.init("I’m working on "), .init(out.isEmpty ? quoted(live.running[0]) : "another", .strong)])
        } else if live.running.count > 1 {
            out.append([.init("I’m working on "), .init("\(live.running.count) threads", .strong)])
        }
        return out
    }

    /// The two that would not wait, in the order the asks take them.
    private static func pressing(_ f: HomeBriefing.Facts) -> [[LineSentence.Run]] {
        var out: [[LineSentence.Run]] = []
        if let tasks = f.tasks, tasks.overdue > 0 {
            if let title = tasks.overdueTitle, tasks.overdue == 1 {
                out.append([.init(quoted(title), .bad), .init(" is late")])
            } else {
                out.append([.init("\(tasks.overdue) tasks", .bad), .init(" are late")])
            }
        }
        if let next = diary(f) {
            out.append([.init(whose(next), .strong), .init(" is at "), .init(HomeBriefing.clock(next.start, f.zone), .strong)])
        }
        if let flow = f.failingFlows.first {
            out.append(f.failingFlows.count == 1
                ? [.init(quoted(flow), .bad), .init(" is failing")]
                : [.init("\(f.failingFlows.count) workflows", .bad), .init(" are failing")])
        }
        if let trip = f.trip, let days = trip.days, days <= 14 {
            out.append([.init(trip.place, .strong), .init(days <= 0 ? " is today" : days == 1 ? " is tomorrow" : " is \(days) days away")])
        }
        return Array(out.prefix(2))
    }

    // MARK: - The asks

    /// Up to `limit` questions about today, the most pressing first, made up
    /// to that with the ones that are always worth asking. PURE.
    static func asks(_ f: HomeBriefing.Facts, limit: Int = askLimit) -> [ChatAsk] {
        let today = [task(f), body(f), flow(f), next(f), trip(f), decide(f), due(f), training(f), news(f)].compactMap { $0 }
        return Array((today + always(f)).prefix(limit))
    }

    private static func task(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard let tasks = f.tasks, tasks.overdue > 0, let title = tasks.overdueTitle else { return nil }
        let since = tasks.overdueSince.map { " since \($0)" } ?? ""
        let others = tasks.overdue <= 1 ? "" : tasks.overdue == 2 ? " There is another late one after it."
            : " There are \(tasks.overdue - 1) more late ones after it."
        return ChatAsk(id: "task", label: "Sort \(quoted(title))", why: "Late\(since)",
                       prompt: "The family task \(quoted(title)) has been late\(since). Help me sort it: who could do it, and when does it fit today?\(others)",
                       icon: "checklist", source: .tasks)
    }

    /// One question about your body at most, about whatever is most off.
    private static func body(_ f: HomeBriefing.Facts) -> ChatAsk? {
        func vital(_ key: String) -> HomeBriefing.Vital? { f.vitals.first { $0.key == key && $0.value > 0 } }
        if let heart = vital("rhr"), let up = heart.delta, up >= 3 {
            let over = Int(up.rounded())
            return ChatAsk(id: "heart", label: "Why is my heart rate up?", why: "Resting \(heart.shown), \(over) above your normal",
                           prompt: "My resting heart rate is \(heart.shown) this morning, \(over) above my normal. Look at my sleep, training, recovery and anything else that would explain it, and tell me whether to do anything about it.",
                           icon: "heart.fill", source: .vitals)
        }
        if let night = vital("sleep"), night.value < 6 {
            return ChatAsk(id: "sleep", label: "Get me through a short night", why: "\(night.shown) asleep",
                           prompt: "I slept \(night.shown) last night. Look at what I have on today and help me get through it: what to move, when to rest, and how to get tonight right.",
                           icon: "bed.double.fill", source: .sleep)
        }
        if let recovery = vital("recovery"), recovery.value < 34 {
            return ChatAsk(id: "recovery", label: "How should I take today?", why: "Recovery is \(recovery.shown)",
                           prompt: "My recovery is \(recovery.shown) this morning. What is behind it, and how should I take today?",
                           icon: "battery.25percent", source: .readiness)
        }
        if let hrv = vital("hrv"), hrv.improving == false, let down = hrv.delta, down <= -10 {
            return ChatAsk(id: "hrv", label: "Why is my HRV down?", why: "\(hrv.shown) this morning",
                           prompt: "My HRV is \(hrv.shown) this morning, well down. What is likely behind it, and is it worth acting on?",
                           icon: "waveform.path.ecg", source: .vitals)
        }
        return nil
    }

    private static func flow(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard let title = f.failingFlows.first else { return nil }
        let count = f.failingFlows.count
        return ChatAsk(id: "flow", label: "Why is \(quoted(title)) failing?", why: count == 1 ? "Its last run failed" : "One of \(count) failing",
                       prompt: "My workflow \(quoted(title)) is failing. Look at its last runs, tell me why in plain words, and what you would change.",
                       icon: "point.3.connected.trianglepath.dotted", source: .flows)
    }

    /// Whatever the rest of the day has to fit round.
    private static func next(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard let next = diary(f) else { return nil }
        let at = HomeBriefing.clock(next.start, f.zone)
        let leave = next.leaveBy.flatMap { $0 > f.now ? HomeBriefing.clock($0, f.zone) : nil }
        let place = next.place.map { " at \($0)" } ?? ""
        return ChatAsk(id: "diary", label: "Plan around \(whose(next))", why: leave.map { "\(at), leave by \($0)" } ?? "At \(at)",
                       prompt: "\(whose(next).uppercasedFirst) is at \(at)\(place)\(leave.map { ", and we need to leave by \($0)" } ?? ""). Plan the rest of my day around it: what fits before, what fits after, and what can wait.",
                       icon: "calendar", source: .diary)
    }

    private static func trip(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard let trip = f.trip else { return nil }
        guard let days = trip.days else {
            let next = trip.nextStop.map { "Next is \($0)" }
            return ChatAsk(id: "trip", label: "What’s next in \(trip.place)?", why: next ?? "You’re there now",
                           prompt: "We are in \(trip.place) now.\(trip.nextStop.map { " The next stop is \($0)." } ?? "") What should we know before we set off, and is there anything worth changing about today?",
                           icon: "suitcase.rolling.fill", source: .trip)
        }
        let away = days <= 0 ? "today" : days == 1 ? "tomorrow" : "\(days) days to go"
        if trip.questions > 0, days <= 60 {
            let questions = "\(trip.questions) question\(trip.questions == 1 ? "" : "s")"
            return ChatAsk(id: "trip", label: "Decide what’s left for \(trip.place)", why: "\(questions), \(away)",
                           prompt: "Our \(trip.place) trip still has \(questions) open and it is \(away). Take me through them one at a time, with what you would pick and why.",
                           icon: "suitcase.rolling.fill", source: .trip)
        }
        guard days <= 5 else { return nil }
        return ChatAsk(id: "trip", label: "Are we ready for \(trip.place)?", why: away.uppercasedFirst,
                       prompt: "We go to \(trip.place) and it is \(away). What is not sorted yet, what will the weather do, and what should we pack?",
                       icon: "suitcase.rolling.fill", source: .trip)
    }

    private static func decide(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard f.toDecide > 0 else { return nil }
        let things = f.toDecide == 1 ? "one thing" : "\(f.toDecide) things"
        return ChatAsk(id: "decide", label: "Help me decide", why: f.decideTitle ?? "Daydream has \(things) for you",
                       prompt: "Daydream has \(things) for me to decide\(f.decideTitle.map { ", the newest being \(quoted($0))" } ?? ""). Talk me through it: what each choice would mean, and which you would pick.",
                       icon: "cloud.fill", source: .daydream)
    }

    /// Something due that is not late yet.
    private static func due(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard let tasks = f.tasks, tasks.overdue == 0, let title = tasks.nextTitle, let when = tasks.nextDue else { return nil }
        return ChatAsk(id: "task", label: "Get \(quoted(title)) done", why: when,
                       prompt: "The next family task is \(quoted(title)) (\(when)). When does it fit today, and who should do it?",
                       icon: "checklist", source: .tasks)
    }

    /// Worth asking while there is still a day to train in.
    private static func training(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard let readiness = f.readiness, HomeLine.hour(f) < 18 else { return nil }
        let score = Int(readiness.score.rounded())
        if score >= 67 {
            return ChatAsk(id: "train", label: "What should I train today?", why: "Readiness is \(score)",
                           prompt: "My readiness is \(score) today. Given my last few weeks of training and what is in my diary, what should I do today, and when?",
                           icon: "figure.run", source: .readiness)
        }
        guard score < 40 else { return nil }
        return ChatAsk(id: "train", label: "Should I take it easy today?", why: "Readiness is \(score)",
                       prompt: "My readiness is only \(score) today. Should I rest, and what would do me the most good?",
                       icon: "figure.cooldown", source: .readiness)
    }

    private static func news(_ f: HomeBriefing.Facts) -> ChatAsk? {
        guard f.newsUnseen > 0, let story = f.topStory else { return nil }
        return ChatAsk(id: "news", label: "Catch me up on the news", why: story,
                       prompt: "Catch me up on my news desk: the few stories that matter to me, starting with \(quoted(story)), in a couple of lines each.",
                       icon: "newspaper.fill", source: .news)
    }

    /// The ones the page always had (John, 2026-10-27: "Jkai should have quick
    /// help buttons"). In the evening they look at tomorrow.
    static func always(_ f: HomeBriefing.Facts) -> [ChatAsk] {
        let evening = HomeLine.hour(f) >= 18
        return [
            evening
                ? ChatAsk(id: "today", label: "What’s on tomorrow?", prompt: "What’s on tomorrow? Go through my calendar, anything due, and what the family has on.", icon: "calendar")
                : ChatAsk(id: "today", label: "What’s on today?", prompt: "What’s on today? Go through my calendar, anything due, and what the family has on.", icon: "calendar"),
            ChatAsk(id: "messages", label: "Summarise my messages",
                    prompt: "Summarise my recent messages — email, WhatsApp and msg family — and tell me what needs a reply.", icon: "envelope.fill"),
            evening
                ? ChatAsk(id: "plan", label: "Plan tomorrow", prompt: "Help me plan tomorrow: what is fixed, what is due, and a sensible order for everything else.", icon: "list.bullet.clipboard.fill")
                : ChatAsk(id: "plan", label: "Plan my day", prompt: "Help me plan the rest of my day: what is fixed, what is due, and a sensible order for everything else.", icon: "list.bullet.clipboard.fill"),
            ChatAsk(id: "house", label: "Check the house",
                    prompt: "Give me a quick status of my home — is everything secure, and is anything off or needing attention?", icon: "house.fill"),
        ]
    }

    // MARK: - The threads

    /// What a thread is doing, strongest first.
    enum State: Int, Equatable {
        case waiting, reply, running

        /// Where the time would be.
        var figure: String {
            switch self {
            case .waiting: return "Needs you"
            case .reply: return "New"
            case .running: return "Working"
            }
        }
    }

    /// Whether a thread is on today's line: it has something to say, or it
    /// moved today. The last few hours count too, so the line does not empty
    /// at midnight under somebody who is still up. PURE.
    static func onTheLine(_ moved: Date?, state: State?, now: Date, zone: TimeZone = .current) -> Bool {
        if state != nil { return true }
        guard let moved else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.isDate(moved, inSameDayAs: now) || now.timeIntervalSince(moved) < 6 * 3600
    }

    /// Down the line from now: whatever has something for you, then the rest
    /// of the day as it went, newest first. Order within each is kept. PURE.
    static func ordered<T>(_ threads: [T], state: (T) -> State?) -> [T] {
        threads.enumerated().sorted { a, b in
            let one = state(a.element)?.rawValue ?? 9, two = state(b.element)?.rawValue ?? 9
            return one == two ? a.offset < b.offset : one < two
        }.map(\.element)
    }

    // MARK: - A conversation's rail

    /// One message, as the rail sees it.
    struct Turn: Equatable {
        let mine: Bool
        /// What it looked up has a row of its own, over the answer.
        var looked = false
        /// It has an answer to show: a turn still working may have none yet.
        var said = true
        /// The day it was said, as its midnight.
        var day: Date? = nil

        var rows: Int { mine ? 1 : max(1, (looked ? 1 : 0) + (said ? 1 : 0)) }
    }

    /// A question after an answer starts a new piece, and so does another day,
    /// when jkai writes on three mornings and nobody answers. Midnight passing
    /// between a question and its answer does not.
    private static func starts(_ turns: [Turn], _ index: Int) -> Bool {
        guard index > 0 else { return true }
        let turn = turns[index], above = turns[index - 1]
        guard turn.mine == above.mine else { return turn.mine }
        guard let day = turn.day, let before = above.day else { return false }
        return day != before
    }

    /// Which turns have their day over them: the first piece of each day, and
    /// none in a thread that is all today's. PURE.
    static func headed(_ turns: [Turn], today: Date) -> [Bool] {
        var said = today
        return turns.indices.map { index in
            guard starts(turns, index), let day = turns[index].day, day != said else { return false }
            said = day
            return true
        }
    }

    /// Every row of a conversation as its length of the rail. A question, what
    /// was looked up and the answer are one piece; between an answer and the
    /// next question there is no line. `after` is how many rows follow the
    /// last message and belong to it: a card that needs you, a turn running
    /// on another device. PURE.
    static func rail(_ turns: [Turn], after: Int = 0) -> (turns: [[LineSpan]], after: [LineSpan]) {
        var pieces: [Int] = []
        for (index, turn) in turns.enumerated() {
            if starts(turns, index) { pieces.append(0) }
            pieces[pieces.count - 1] += turn.rows
        }
        if after > 0 {
            if pieces.isEmpty { pieces.append(0) }
            pieces[pieces.count - 1] += after
        }
        var spans = pieces.flatMap { LineSpan.run(later: Array(repeating: false, count: $0)) }
        var out: [[LineSpan]] = []
        for turn in turns {
            out.append(Array(spans.prefix(turn.rows)))
            spans.removeFirst(turn.rows)
        }
        return (out, spans)
    }

    /// Whether what you wrote is set as a headline: a line or two of plain
    /// words. Anything longer, or laid out, is read as text.
    static func headline(_ text: String) -> Bool {
        text.count <= 120 && !["\n", "`", "](", "**"].contains { text.contains($0) }
    }

    // MARK: - What it looked up

    struct Step: Equatable {
        let tool: String
        let failed: Bool
    }

    /// "Looked at your activities, your health and the web", from the tools a
    /// turn ran; "Looking at …" while it runs. A tool with no plain name for
    /// what it does is counted rather than printed: `jkai_extended` tells
    /// nobody anything.
    static func lookedUp(_ steps: [Step], working: Bool = false) -> String? {
        guard !steps.isEmpty else { return nil }
        var names: [String] = [], other = 0
        for step in steps {
            guard let name = subject(step.tool) else { other += 1; continue }
            if !names.contains(name) { names.append(name) }
        }
        if names.isEmpty {
            let count = "\(steps.count) step\(steps.count == 1 ? "" : "s")"
            return working ? "\(count) so far" : "Took \(count)"
        }
        var shown = Array(names.prefix(3))
        other += names.count - shown.count
        if other > 0 { shown.append("\(other) more") }
        return "\(working ? "Looking" : "Looked") at \(list(shown))"
    }

    /// "1 didn’t answer".
    static func failures(_ steps: [Step]) -> String? {
        let failed = steps.filter(\.failed).count
        return failed == 0 ? nil : failed == steps.count && failed == 1 ? "It didn’t answer" : "\(failed) didn’t answer"
    }

    /// Longest names first: `health_sleep` is sleep before it is health.
    private static let subjects: [(String, String)] = [
        ("health_sleep", "your sleep"), ("health_activit", "your activities"), ("health_training", "your training"),
        ("activit", "your activities"), ("health", "your health"), ("whoop", "your health"),
        ("gmail", "your email"), ("mail", "your email"), ("whatsapp", "WhatsApp"),
        ("calendar", "your calendar"), ("reminder", "your reminders"), ("weather", "the weather"),
        ("ha_", "the house"), ("home_", "the house"), ("workflow", "your workflows"), ("scheduler", "your schedules"),
        ("news", "the news"), ("research", "the web"), ("web_", "the web"), ("fetch_url", "the web"), ("search_web", "the web"),
        ("drive", "your files"), ("file_", "your files"), ("document", "your files"), ("presentation", "your files"),
        ("trip", "your trips"), ("rail", "the trains"), ("flight", "the flights"), ("travel", "travel times"),
        ("route", "the route"), ("nearby", "the map"), ("geocode", "the map"),
        ("family", "the family"), ("task", "the tasks"), ("intel", "what I know"), ("memor", "what I know"), ("knowledge", "what I know"),
        ("spend", "your spending"), ("paypal", "your spending"), ("blog", "your blog"),
    ]

    private static func subject(_ tool: String) -> String? {
        let name = tool.lowercased().replacingOccurrences(of: "mcp__jkai__", with: "")
        return subjects.first { name.contains($0.0) }?.1
    }

    // MARK: - What to do with an answer

    /// What an answer offers, from its own desk page and tools.
    struct Answer: Equatable {
        /// A button on the desk page that is a question: what it says, and the
        /// longer text it puts in the box.
        struct Ask: Equatable {
            let id: String
            let label: String
            let text: String
        }

        struct Link: Equatable {
            let id: String
            let label: String
            let href: String
        }

        var asks: [Ask] = []
        var links: [Link] = []
        var hasDesk = false
        var steps: [Step] = []
        var text = ""
        /// Only the newest answer asks to be followed up: a question put to
        /// an older one would be answered about this one.
        var newest = false
        /// What jkai itself offered to do next. It knows the answer it gave,
        /// so these come before anything worked out here.
        var moves: [String] = []
    }

    /// Two or three taps, the answer's own first: what its desk offers, the
    /// page it came from, then a question that follows. PURE.
    static func next(_ answer: Answer, pages: Set<ChatPage> = Set(ChatPage.allCases), limit: Int = nextLimit) -> [ChatNext] {
        var out: [ChatNext] = []
        let moves = answer.newest ? Array(answer.moves.prefix(limit)) : []
        // One more place with jkai's own: a page to open is no reason to lose one.
        let limit = moves.isEmpty ? limit : limit + 1
        for (index, move) in moves.enumerated() {
            out.append(.init(id: "move-\(index)", label: move, icon: "arrow.turn.down.right", act: .send(move)))
        }
        if moves.isEmpty, answer.newest, let ask = answer.asks.first {
            out.append(.init(id: ask.id, label: ask.label, icon: "arrow.turn.down.right", act: .compose(ask.text)))
        }
        // Its own link where it has one: `/health/sleep` says more than Health.
        let from = answer.steps.filter { !$0.failed }.compactMap { page($0.tool) }.first { pages.contains($0) }
        if let link = answer.links.first {
            // One of the site's pages the app has too opens here, not there.
            let own = page(href: link.href).flatMap { pages.contains($0) ? $0 : nil }
            out.append(.init(id: link.id, label: link.label, icon: own?.icon ?? "arrow.up.right", act: own.map { .page($0) } ?? .link(link.href)))
        } else if let from {
            out.append(.init(id: from.rawValue, label: from.label, icon: from.icon, act: .page(from)))
        }
        if answer.hasDesk { out.append(.init(id: "desk", label: "On the desk", icon: "sidebar.right", act: .desk)) }
        guard answer.newest, moves.isEmpty else { return Array(out.prefix(limit)) }
        for question in follows(answer) where out.count < limit {
            out.append(.init(id: "follow-\(out.count)", label: question, icon: "arrow.turn.down.right", act: .send(question)))
        }
        return Array(out.prefix(limit))
    }

    static func page(_ tool: String) -> ChatPage? {
        let name = tool.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        if has("health_coach") { return .coach }
        if has("health_goal") { return .goals }
        if has("health_sleep") { return .sleep }
        if has("activit") { return .activities }
        if has("health", "whoop") { return .health }
        if has("workflow") { return .flows }
        if has("drive", "file_", "document", "presentation") { return .drive }
        if has("news") { return .news }
        if has("trip") { return .trips }
        if has("family_task") { return .tasks }
        if has("family", "calendar") { return .family }
        return nil
    }

    /// The app's page for one of the site's paths; nil where only the site has it.
    static func page(href: String) -> ChatPage? {
        guard href.hasPrefix("/"), !href.hasPrefix("//") else { return nil }
        let path = href.prefix { $0 != "?" && $0 != "#" }
        switch path.hasSuffix("/") && path.count > 1 ? path.dropLast() : path {
        case "/health": return .health
        case "/health/coach": return .coach
        case "/health/goals": return .goals
        case "/health/sleep": return .sleep
        case "/health/activities": return .activities
        case "/drive": return .drive
        case "/jkai/canvas": return .flows
        default: return nil
        }
    }

    /// Questions that follow, in the words that will be sent.
    private static func follows(_ answer: Answer) -> [String] {
        var out: [String] = []
        let tools = answer.steps.map { $0.tool.lowercased() }
        func used(_ words: String...) -> Bool { tools.contains { tool in words.contains { tool.contains($0) } } }
        if used("health", "whoop", "activit") { out.append("How does that compare with last month?") }
        if used("mail", "whatsapp") { out.append("Draft the replies for me") }
        if used("workflow") { out.append("What would you fix first?") }
        if used("web", "research", "news", "fetch_url") { out.append("How sure are you?") }
        if answer.text.count > 900 { out.append("Give me the short version") }
        out.append("What should I do next?")
        if answer.text.count < 280 { out.append("Tell me more") }
        return out
    }

    // MARK: - The family's side

    /// The family's chat, in a sentence. `latest` is "Sam: Dinner at 7?", or
    /// "You: …"; `ago` is how long since. `known` is false until it has been
    /// read: nobody is said to be silent before then.
    static func family(unread: Int, latest: String?, ago: String?, known: Bool = true) -> LineSentence {
        let parts = latest.flatMap { line -> (who: String, said: String)? in
            guard let colon = line.range(of: ": ") else { return nil }
            return (String(line[..<colon.lowerBound]), String(line[colon.upperBound...]))
        }
        guard let parts else {
            guard known else { return LineSentence(runs: [.init("Write to "), .init("everyone", .strong), .init(" at once.")]) }
            return LineSentence(runs: [.init("Nobody has said anything yet. "), .init("Start with hello.", .strong)])
        }
        let who = parts.who.split(separator: " ").first.map(String.init) ?? parts.who
        let mine = parts.who == "You"
        if unread > 0 {
            let count = LineSentence.Run(unread == 1 ? "One new message" : "\(unread) new messages", .strong)
            // The latest is yours, sent over the top of them: they are somebody else's.
            guard !mine else { return LineSentence(runs: [count, .init(".")]) }
            return LineSentence(runs: [count, .init(unread == 1 ? " from " : ", the latest from "), .init(who, .strong), .init(".")])
        }
        let when = ago.map { ", \($0)" } ?? ""
        let last = "\(mine ? "You" : who) had the last word\(when)."
        return LineSentence(runs: [.init("You’re "), .init("up to date", .good), .init(". \(last)")])
    }

    // MARK: - Words

    /// What is next today, still to come: the diary's first.
    private static func diary(_ f: HomeBriefing.Facts) -> HomeBriefing.Diary? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = f.zone
        return f.diary.filter { $0.start > f.now && calendar.isDate($0.start, inSameDayAs: f.now) }.min { $0.start < $1.start }
    }

    /// "Swimming", "Robin’s Swimming".
    private static func whose(_ item: HomeBriefing.Diary) -> String {
        guard let who = item.who, !item.title.contains(who) else { return item.title }
        return "\(who)’s \(item.title)"
    }

    private static func quoted(_ text: String) -> String { "“\(text)”" }

    private static func list(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }
}
