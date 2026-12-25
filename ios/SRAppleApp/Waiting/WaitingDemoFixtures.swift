import Foundation

// MARK: - Demo "Actions"
//
// One of each thing that can wait, answered the way the site answers it, so
// the page can be used and photographed with nothing connected. It remembers
// what has been answered until the demo is left. Synthetic throughout: the
// repository is public.
//
// Made to agree with the rest of the demo: the lapsed Gmail is the one on
// every tab's banner, the two workflows are the two its list flags, and the
// note is one of Daydream's own.

extension SRDemoFixtures {
    /// `GET api/native/waiting` and `POST api/native/waiting/answer`. Nil is a 404.
    static func waitingRoute(method: String, parts: [String], query: [String: String], body: Data?, clock: DemoClock) -> String? {
        switch (method, parts.dropFirst(3).first) {
        case ("GET", nil): return WaitingDemo.shared.list(ideas: query["held"] == "1" ? nil : Int(query["ideas"] ?? "") ?? 3, clock)
        case ("POST", "answer"): return WaitingDemo.shared.answer(body, clock)
        default: return nil
        }
    }
}

/// Locked, because the fixture protocol answers on URLSession's own threads.
final class WaitingDemo: @unchecked Sendable {
    static let shared = WaitingDemo()

    private let lock = NSLock()
    private var answered: Set<String> = []
    /// Ideas jkai has written a plan for.
    private var planned: Set<String> = []
    /// What a button has dealt with, which can be taken back.
    private var done: Set<String> = []

    func reset() {
        lock.lock(); defer { lock.unlock() }
        answered = []
        planned = []
        done = []
    }

    // MARK: The list

    /// `ideas`: how many, or nil for only what is held up.
    func list(ideas wanted: Int?, _ clock: SRDemoFixtures.DemoClock) -> String {
        lock.lock(); defer { lock.unlock() }
        let held = Self.held(clock).filter { !answered.contains($0.id) }
        let ideas = Self.ideas.filter { !answered.contains("idea:\($0.slug)") }
        var items = held.map(\.fields) + Self.together(clock).filter { !answered.contains($0.id) }.map { done.contains($0.id) ? Self.settled($0) : $0.fields }
        if let wanted {
            items += Self.whenever(clock).filter { !answered.contains($0.id) }.map(\.fields)
            items += ideas.prefix(wanted).map { idea($0) }
        }
        return Self.json(["count": held.count, "items": items, "moreIdeas": wanted.map { max(0, ideas.count - $0) } ?? 0, "missing": [String]()])
    }

    private struct Row {
        let id: String
        var fields: [String: Any]
    }

    private static func row(_ id: String, _ kind: String, _ part: String, _ title: String, _ detail: String, at: String? = nil,
                            rows: [(String, String)] = [], answers: [[String: Any]] = [], _ more: [String: Any] = [:]) -> Row {
        var fields: [String: Any] = [
            "id": id, "kind": kind, "part": part, "title": title, "detail": detail, "at": at ?? NSNull(),
            "rows": rows.map { ["label": $0.0, "value": $0.1] }, "answers": answers,
        ]
        fields.merge(more) { $1 }
        return Row(id: id, fields: fields)
    }

    private static func held(_ clock: SRDemoFixtures.DemoClock) -> [Row] {
        var all = [
            row("gate:\(emailJob):confirm:demo-boiler", "approval", "now", "Send this email?", "robin@example.com · The boiler service", at: clock.iso(minutesAgo: 14), [
                "thread": "demo-thread-backups",
                "gate": ["jobId": emailJob, "key": "confirm:demo-boiler", "kind": "confirm", "payload": [
                    "type": "confirm", "confirmId": "demo-boiler", "prompt": "Send email to robin@example.com?", "destructive": true,
                    "card": [
                        "title": "Send this email?",
                        "rows": [
                            ["label": "To", "value": "robin@example.com"],
                            ["label": "Subject", "value": "The boiler service"],
                            ["label": "Message", "value": "Hi Robin,\n\nThursday at 9 is fine. Somebody will be in all morning, and the boiler is in the cupboard on the landing.\n\nSam"],
                        ],
                        "note": "It goes as soon as you say yes.",
                    ],
                ] as [String: Any]] as [String: Any],
            ]),
            row("gate:\(questionJob):clarify:demo-weekend", "question", "now", "Which weekend should I look at for the cottage?", "jkai needs this to carry on", at: clock.iso(minutesAgo: 6), [
                "thread": "demo-thread-lakes",
                "gate": ["jobId": questionJob, "key": "clarify:demo-weekend", "kind": "clarify", "payload": [
                    "type": "clarify", "clarifyId": "demo-weekend",
                    "questions": [["id": "weekend", "text": "Which weekend should I look at for the cottage?", "kind": "choice",
                                   "choices": ["The 9th of January", "The 16th of January", "Either"]] as [String: Any]],
                ] as [String: Any]] as [String: Any],
            ]),
        ]
        // Not in the App Store's pictures, where no connection has lapsed.
        if !SRDemo.isStoreShots {
            let howTo = "Sign in with the same address. It takes about a minute."
            all.append(row("link:gmail:2", "connection", "stopped", "Gmail needs signing in again", howTo, at: clock.iso(minutesAgo: 60 * 26),
                           rows: [("What it said", "Google stopped accepting the site's sign-in, so mail steps are paused."), ("What to do", howTo)],
                           ["link": ["label": "Sign in to Google", "url": "https://strangeramblings.com/api/gmail/connect"]]))
            if let calendar = droppedCalendar(clock) { all.append(calendar) }
        }
        all += [
            row("flow-build:\(SRDemoFixtures.questionSlug)", "flow", "stopped", "Hourly jokes", SRDemoFixtures.demoQuestion, at: clock.iso(minutesAgo: 3),
                ["flow": SRDemoFixtures.questionSlug]),
            row("flow:demo-inbox-triage", "flow", "stopped", "Inbox triage", "Failed twice since this morning", at: clock.iso(minutesAgo: 22),
                rows: [("What it said", "Label the thread: Gmail refused the request (token expired).")],
                answers: [["op": "run", "label": "Run it again", "tone": "yes"],
                          ["op": "ask", "label": "Ask jkai to fix it", "ask": "The workflow “Inbox triage” went wrong. Find out why, tell me in a line or two, and fix it if you can."]],
                ["flow": "inbox-triage"]),
            row("build:demo-heating", "build", "stopped", "Say when the heating is on with a window open", "Which rooms should it watch?", at: clock.iso(minutesAgo: 60 * 30),
                rows: [("Its question", "Which rooms should it watch?"),
                       ("What it would do", "Sends one message when a radiator has been on for twenty minutes in a room with an open window."),
                       ("Done when", "• One message, not one a minute\n• Nothing overnight")],
                answers: [["op": "answer", "label": "Answer and carry on", "text": "Your answer", "busy": "jkai is rewriting the brief", "tone": "yes", "faceId": true],
                          ["op": "build", "label": "Build it as it stands", "busy": "Checking the brief", "faceId": true],
                          ["op": "drop", "label": "Drop it", "tone": "no"]],
                ["version": "3"]),
        ]
        return all
    }

    /// `-SRDemoKeys`: the calendar on the Connections list, with the same form.
    private static func droppedCalendar(_ clock: SRDemoFixtures.DemoClock) -> Row? {
        guard SRDemo.isKeysShot, !SRDemoSession.shared.isRepaired(SRDemoFixtures.demoCalendarId),
              let form = (fields(Data(SRDemoFixtures.demoCalendarItem(clock).utf8))["fix"] as? [String: Any])?["form"] as? [String: Any],
              let why = form["why"] as? String, let todo = form["note"] as? String else { return nil }
        return row("link:\(SRDemoFixtures.demoCalendarId)", "connection", "stopped", "Apple Calendar needs signing in again", why, at: clock.iso(minutesAgo: 95),
                   rows: [("What it said", "Apple turned down the password the site reads your calendars with."), ("What to do", todo)],
                   ["form": form, "link": ["label": "Do it on the website instead", "url": "https://strangeramblings.com/admin/connections"]])
    }

    /// Things from different parts of a life that matter more together.
    private static func together(_ clock: SRDemoFixtures.DemoClock) -> [Row] {
        let rate: [[String: Any]] = [["op": "good", "label": "Good to know"], ["op": "snooze", "label": "Not today"], ["op": "no", "label": "Not worth it", "tone": "no"]]
        func ask(_ what: String) -> [String: Any] { ["op": "ask", "label": "Sort it with jkai", "ask": "Sort this out with me: \(what)"] }
        return [
            row("joined:demo-passport", "joined", "later", "Your passport and the Lisbon trip", "It runs out five weeks after you land, and the airline wants three months. A renewal takes about three weeks.",
                at: clock.iso(minutesAgo: 50),
                rows: [("Trip", "Lisbon, four days in February"), ("Document", "Passport scan, with its last day"), ("Email", "The airline: check your travel documents"),
                       ("What to do", "Start the renewal this week"), ("Worth", "Plans, 88 out of 100")],
                answers: [["op": "do", "label": "Put it in my to-dos", "tone": "yes", "busy": "Adding it"], ask("the passport and the Lisbon trip.")] + rate),
            row("joined:demo-insurance", "joined", "later", "Two policies for the same bike", "The renewal email and the house insurance both cover it. Dropping one saves £64 a year.",
                at: clock.iso(minutesAgo: 60 * 5),
                rows: [("Email", "Your cycle cover renews on the 9th"), ("Document", "Home insurance schedule"), ("Worth", "Money, 74 out of 100")],
                answers: [ask("the two policies that cover the same bike.")] + rate),
        ]
    }

    private static func settled(_ one: Row) -> [String: Any] {
        one.fields.merging(["detail": "On your to-do list", "answers": [["op": "undo", "label": "Undo"]]]) { $1 }
    }

    private static func whenever(_ clock: SRDemoFixtures.DemoClock) -> [Row] {
        [
            row("fix:demo-morning-brief", "fix", "later", "Morning brief keeps going wrong", "The forecast takes longer than the step will wait for on a cold morning.",
                at: clock.iso(minutesAgo: 60 * 9),
                rows: [("What happens", "The weather step gives up, and the brief goes out without it."),
                       ("Why", "The forecast takes longer than the step will wait for on a cold morning."),
                       ("The fix", "Give that step thirty seconds instead of ten."), ("Seen", "4 times")],
                answers: [["op": "fix", "label": "Fix it with jkai", "tone": "yes", "ask": "The workflow “Morning brief” keeps going wrong. The doctor thinks the forecast takes longer than the step will wait for. Find out why, tell me in a line or two, and fix it if you can."],
                          ["op": "leave", "label": "Leave it", "tone": "no"]],
                ["flow": "morning-brief"]),
            row("note:demo-note-zone2", "note", "later", "What counts as easy for a 40-minute run", "A report came back", at: clock.iso(minutesAgo: 60 * 26),
                ["note": "demo-note-zone2"]),
        ]
    }

    // MARK: Ideas

    private struct Idea {
        let slug: String
        let title: String
        let gets: String
        let why: String
        let outcome: String
    }

    private func idea(_ i: Idea) -> [String: Any] {
        let id = "idea:\(i.slug)"
        guard planned.contains(i.slug) else {
            return Self.row(id, "idea", "later", i.title, i.gets, rows: [("What you would get", i.gets), ("Why", i.why)],
                            answers: [["op": "brief", "label": "Yes, plan it", "tone": "yes", "busy": "jkai is writing the plan"]] + Self.notNow).fields
        }
        return Self.row(id, "idea", "later", i.title, i.outcome,
                        rows: [("What you would get", i.outcome), ("Done when", "• It works from the phone\n• It says so when it has nothing to show"),
                               ("Left out", "• Anything that costs money to run"), ("Size", "Small, low risk")],
                        answers: [["op": "accept", "label": "Queue it for tonight", "tone": "yes", "faceId": true]] + Self.notNow, ["version": "1:demo"]).fields
    }

    private static let notNow: [[String: Any]] = [["op": "later", "label": "Not now"], ["op": "no", "label": "No", "tone": "no"]]

    private static let ideas: [Idea] = [
        Idea(slug: "bin-day", title: "Say which bin goes out the night before", gets: "One line on Home the evening before, naming the bin.",
             why: "You have asked jkai which bin it is five times since October.", outcome: "The right bin named on Home from six in the evening, and gone by the next morning."),
        Idea(slug: "gig-watch", title: "Tell me when a band I follow plays nearby", gets: "A message when tickets go on sale, not after they have gone.",
             why: "Two were missed this autumn, both found out about afterwards.", outcome: "A short list of artists, checked once a day, with one message for each new date within an hour of home."),
        Idea(slug: "route-weather", title: "Put the weather on a saved route", gets: "Wind and rain along the way, for the hour you mean to set off.",
             why: "Every long ride this year began with the forecast open in another app.", outcome: "The wind and the chance of rain at the start, the middle and the end of a saved route."),
        Idea(slug: "receipts", title: "File receipts from photos", gets: "The shop, the date and the amount, read off a photo.",
             why: "Eleven receipts are sitting in the camera roll.", outcome: "A photo shared to the app is filed under its shop and month."),
        Idea(slug: "library", title: "Remind me before library books are due", gets: "One message two days before.",
             why: "It came up in two chats in November.", outcome: "One message two days before the first of them is due."),
        Idea(slug: "garden-frost", title: "Warn me before the first frost", gets: "The evening before, in time to bring the pots in.",
             why: "The pots were caught out twice last year.", outcome: "One message by five in the evening when the night will drop below two degrees."),
        Idea(slug: "quiet-hours", title: "Turn the hall speaker down after nine", gets: "The same announcements, quieter.",
             why: "It has been asked for by voice four times.", outcome: "Announcements after nine at a third of the volume."),
        Idea(slug: "shoe-miles", title: "Count the miles on each pair of running shoes", gets: "A line in Health when a pair is worn out.",
             why: "The last pair did 900 km before anybody noticed.", outcome: "Miles by pair, with a line in Health at 600 km."),
    ]

    // MARK: Answers

    func answer(_ body: Data?, _ clock: SRDemoFixtures.DemoClock) -> String? {
        let fields = Self.fields(body)
        guard let id = fields["id"] as? String, let op = fields["op"] as? String else { return nil }
        lock.lock(); defer { lock.unlock() }
        if id.hasPrefix("idea:"), let one = Self.ideas.first(where: { "idea:\($0.slug)" == id }) {
            switch op {
            case "brief":
                planned.insert(one.slug)
                return Self.json(["ok": true, "message": "Here is the plan.", "item": idea(one)])
            case "undo":
                answered.remove(id)
                return Self.json(["ok": true, "message": "Back on the list.", "item": idea(one)])
            case "no":
                answered.insert(id)
                let gone = Self.row(id, "idea", "later", one.title, "You said no", answers: [["op": "undo", "label": "Undo"]])
                return Self.json(["ok": true, "message": "Gone. jkai will not suggest it again.", "item": gone.fields])
            default: break
            }
        }
        if let one = Self.together(clock).first(where: { $0.id == id }), op == "do" || op == "undo" {
            if op == "do" { done.insert(id) } else { done.remove(id) }
            return Self.json(["ok": true, "message": op == "do" ? "On your to-do list." : "Taken back.", "item": op == "do" ? Self.settled(one) : one.fields])
        }
        answered.insert(id)
        return Self.json(["ok": true, "message": Self.replies[op] ?? "Done.", "item": NSNull()])
    }

    private static let replies = [
        "run": "Running it again now.", "fix": "Over to jkai.", "leave": "Left alone. The doctor will not bring it up again.",
        "accept": "Queued for tonight. It stops at a pull request.", "later": "Moved down the list.",
        "answer": "jkai has rewritten the brief, and starts on it in about ten minutes.",
        "build": "Building it. You will hear when there is something to look at.", "drop": "Off the list. The work so far is kept.",
        "good": "Noted. More like it.", "snooze": "Back tomorrow.", "no": "Gone. It takes more to show you one like it now.",
    ]

    private static let emailJob = "demo-waiting-email"
    private static let questionJob = "demo-waiting-question"

    /// The answer to a turn that has stopped: `PATCH …/chat?jobId=`. Nil for one
    /// that is not on this list, or has been answered.
    func acknowledge(jobId: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        let ids = [Self.emailJob: "gate:\(Self.emailJob):confirm:demo-boiler", Self.questionJob: "gate:\(Self.questionJob):clarify:demo-weekend"]
        guard let id = ids[jobId], answered.insert(id).inserted else { return nil }
        return #"{"ok":true}"#
    }

    // MARK: Wire

    private static func fields(_ body: Data?) -> [String: Any] {
        body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }

    private static func json(_ value: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: value)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
}
