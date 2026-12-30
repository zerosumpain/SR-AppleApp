import Foundation
import SwiftUI
import UIKit

// MARK: - The App Review demo
//
// App Review Guideline 2.1 accepts "a fully-featured demo mode" in place of a
// reviewer account, and a real account is ruled out here: anyone the family
// lane admits can see the household's live locations.
//
// So: Welcome → "I have a pairing code" → the reviewer types the review code →
// `POST /api/native/review-demo {code}` on the site, which compares it with a
// secret held there (the code is NOT in this binary) and answers
// `{demo: true}`. From then on, until Settings → Leave demo:
//
//  * every site request is answered in-process from `SRDemoFixtures` — the
//    same synthetic fixtures the `-SRDemo` screenshots use — by the demo
//    session in `SiteClient`. Nothing reaches the site;
//  * the companion lane (health and location uploads, `API.request`) refuses
//    before it builds a request, and nothing is paired, so nothing uploads.
//    Permission prompts still appear, so a reviewer sees them;
//  * no push token goes to the site (`PushRegistration`), no Live Activity
//    token, nothing into Spotlight, no credential for the widgets;
//  * what the reviewer does (a chat message, a task added or confirmed) is
//    remembered in memory by `SRDemoSession` and forgotten on leaving.
//
// Persisted (UserDefaults), so a relaunch mid-review is still the demo.

@MainActor
final class ReviewDemo: ObservableObject {
    static let shared = ReviewDemo()

    nonisolated static let key = "review-demo"

    /// Readable from any thread: the fixture protocol and `SRDemo.isOn` ask.
    nonisolated static var isActive: Bool { UserDefaults.standard.bool(forKey: key) }

    /// The same fact, for views to observe.
    @Published private(set) var active: Bool

    private init() {
        active = Self.isActive
    }

    /// Called first thing at launch. DEBUG only: a UI test's fresh install, or
    /// a `-SRDemo` screenshot run, must not inherit a review demo an earlier
    /// test on the same simulator left switched on.
    nonisolated static func prepareLaunch() {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-SRFreshInstall") || args.contains("-SRDemo") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        #endif
    }

    /// The site said yes: run on fixtures from now on.
    func enter() {
        UserDefaults.standard.set(true, forKey: Self.key)
        settle()
    }

    /// Back to Welcome, with nothing of the demo left behind.
    func leave() {
        guard Self.isActive || active else { return }
        UserDefaults.standard.removeObject(forKey: Self.key)
        settle()
    }

    /// Bring every shared piece of state into line with the flag.
    private func settle() {
        SRDemoSession.shared.reset()
        // Asked in the demo too, and a yes given there is not one for real.
        AIConsent.shared.withdraw()
        SiteClient.shared.demoChanged()
        AccessStore.shared.demoChanged()
        // Shared stores that outlive `ContentView`: drop whatever they read.
        FamilyStepsStore.shared.reset()
        FamilyTasksStore.shared.reset()
        FamilyBacklogStore.shared.reset()
        LandgrabStore.shared.reset()
        ResearchNewStore.shared.reset()
        UIApplication.shared.shortcutItems = AccessPolicy.quickActions(for: AccessStore.shared.current).map { $0.item }
        active = Self.isActive
    }

    // MARK: - Asking the site

    /// Whether the site's answer to `api/native/review-demo` switches the demo
    /// on. Only a 200 whose body says `demo: true` does; anything else — a
    /// 401 wrong code, a 404 switched-off route, a 429, an HTML error page —
    /// is "not the review code", and the caller tries it as a pairing code.
    nonisolated static func switchesOn(status: Int, body: Data) -> Bool {
        guard status == 200 else { return false }
        struct Answer: Decodable { let demo: Bool? }
        return (try? JSONDecoder().decode(Answer.self, from: body))?.demo == true
    }
}

/// Said on every screen while the review demo runs, so a look at made-up data
/// never passes for the real thing. A strip stacked above the tabs, not an
/// overlay: it covers nothing.
struct DemoBanner: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "play.rectangle")
                .imageScale(.small)
            Text("DEMO")
                .font(SR.Text.mono(11))
                .tracking(1.2)
            Text("Sample data · nothing leaves this iPhone")
                .font(SR.Text.secondary())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(SR.paper)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(SR.accentDeep.ignoresSafeArea(edges: .top))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Demo mode. Sample data; nothing leaves this iPhone.")
        .accessibilityIdentifier("demo-badge")
    }
}

/// Settings' first section while the review demo runs: what it is, and the
/// way out. Leaving swaps the window back to Welcome, which also closes this.
struct ReviewDemoSettingsSection: View {
    @ObservedObject private var demo = ReviewDemo.shared

    var body: some View {
        if demo.active {
            Section {
                SRRow(title: "You are in the demo",
                      subtitle: "Everything here is sample data made up on this iPhone. Nothing you do is sent anywhere.",
                      icon: "play.rectangle")
                    .srGlassRow()
                    .accessibilityIdentifier("settings-demo-note")
                Button {
                    SRHaptic.select()
                    demo.leave()
                } label: {
                    SRRow(title: "Leave demo", subtitle: "Back to the welcome screen", icon: "rectangle.portrait.and.arrow.right", tone: SR.error)
                }
                .srGlassRow()
                .accessibilityIdentifier("settings-leave-demo")
            } header: {
                SRSectionLabel(text: "Demo")
            }
        }
    }
}

// MARK: - What the demo remembers

/// The review demo's short memory: messages sent and the task list as changed.
///
/// In memory only, reset on entering and leaving. Locked, because the fixture
/// protocol answers on URLSession's own threads.
final class SRDemoSession: @unchecked Sendable {
    static let shared = SRDemoSession()

    private let lock = NSLock()
    /// Message JSON objects, per conversation, in order.
    private var sent: [String: [String]] = [:]
    /// Replies waiting to be streamed, by job id.
    private var replies: [String: String] = [:]
    /// Turns stopped at a card, by job id: their thread, what they ask, and nil until answered.
    private var cards: [String: (conversation: String, ask: DemoAsk, answer: String?)] = [:]
    /// Connections put right in this demo.
    private var repaired: Set<String> = []
    private var turns = 0
    private var tasks: FamilyTasksBoard?
    private var newTasks = 0

    func reset() {
        lock.lock(); defer { lock.unlock() }
        sent = [:]
        replies = [:]
        cards = [:]
        repaired = []
        turns = 0
        tasks = nil
        newTasks = 0
        FamilyMessagesDemo.shared.reset()
        FamilyBacklogDemo.shared.reset()
        WaitingDemo.shared.reset()
    }

    // MARK: Chat

    /// `POST api/workflows/orchestrator/chat`: remember the message and a canned
    /// reply, and hand back a job id for the stream.
    func startTurn(body: Data?, clock: SRDemoFixtures.DemoClock) -> String {
        let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let message = (fields["message"] as? String) ?? ""
        let conversation = (fields["conversationId"] as? String) ?? "demo-thread-new"
        let reply = Self.reply(to: message)

        lock.lock(); defer { lock.unlock() }
        turns += 1
        let job = "demo-job-\(turns)"
        if let ask = DemoAsk.about(message) {
            // Asked about first, as the real ones are.
            cards[job] = (conversation, ask, nil)
            sent[conversation, default: []].append(Self.message(id: "demo-sent-\(turns)-q", role: "user", content: message, at: clock.iso(minutesAgo: 0)))
            return "{\"jobId\": \(SRDemoFixtures.s(job))}"
        }
        replies[job] = reply
        let asked = Self.message(id: "demo-sent-\(turns)-q", role: "user", content: message, at: clock.iso(minutesAgo: 0))
        let answered = Self.message(id: "demo-sent-\(turns)-a", role: "assistant", content: reply, at: clock.iso(minutesAgo: 0))
        sent[conversation, default: []] += [asked, answered]
        return "{\"jobId\": \(SRDemoFixtures.s(job))}"
    }

    /// `GET …/chat/stream?jobId=`: the reply as server-sent events, a few words
    /// a frame, then `done` — the same frames a real turn sends.
    func stream(jobId: String) -> String? {
        lock.lock()
        let reply = replies[jobId]
        let card = cards[jobId]
        lock.unlock()
        if let card, card.answer == nil {
            var frames: [[String: Any]] = [["type": "connected"], ["type": "status", "text": card.ask.doing]]
            if let steps = card.ask.steps(answered: false) { frames.append(steps) }
            frames.append(card.ask.card(jobId: jobId))
            return Self.events(frames, from: 1)
        }
        guard let reply else { return nil }

        var frames: [[String: Any]] = [["type": "connected"], ["type": "status", "text": "Demo reply"]]
        let words = reply.split(separator: " ", omittingEmptySubsequences: false)
        stride(from: 0, to: words.count, by: 4).forEach { start in
            let chunk = words[start..<min(start + 4, words.count)].joined(separator: " ")
            frames.append(["type": "token", "delta": start + 4 < words.count ? chunk + " " : chunk])
        }
        var result: [String: Any] = ["reply": reply]
        if let steps = card?.ask.steps(answered: true) { result["steps"] = steps }
        if let next = card?.ask.next { result["next"] = next }
        frames.append(["type": "done", "result": result])
        // After a card, the numbering carries on from it.
        return Self.events(frames, from: card == nil ? 1 : 10)
    }

    /// `PATCH …/chat?jobId=`: the answer to a card, and what jkai says next.
    func answerCard(jobId: String, body: Data?, clock: SRDemoFixtures.DemoClock) -> String? {
        let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if let answers = fields["answers"] as? [String: String] {
            return settle(jobId, key: false, answers.values.first ?? "", yes: true, clock) ? #"{"ok":true}"# : nil
        }
        guard let decision = fields["decision"] as? String else { return nil }
        return settle(jobId, key: false, decision, yes: decision == "approved", clock) ? #"{"ok":true}"# : nil
    }

    /// The card is answered, and what jkai says next is ready to stream. A key
    /// is answered with its form and nothing else, as on the site.
    private func settle(_ jobId: String, key: Bool, _ answer: String, yes: Bool, _ clock: SRDemoFixtures.DemoClock) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let card = cards[jobId], (card.ask == .key) == key, card.answer == nil else { return false }
        cards[jobId] = (card.conversation, card.ask, answer)
        let reply = card.ask == .walk ? "\(answer) it is. " + card.ask.yes : yes ? card.ask.yes : card.ask.no
        replies[jobId] = reply
        sent[card.conversation, default: []].append(Self.message(id: "\(jobId)-a", role: "assistant", content: reply, at: clock.iso(minutesAgo: 0),
                                                                 steps: card.ask.steps(answered: true), next: card.ask.next))
        return true
    }

    // MARK: Keys

    /// `POST api/native/keys`: a private form saved, or turned down. What was
    /// typed is not read, let alone kept.
    func answerKey(body: Data?, clock: SRDemoFixtures.DemoClock) -> String? {
        let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if let connection = fields["connection"] as? String {
            lock.lock(); defer { lock.unlock() }
            repaired.insert(connection)
            return #"{"ok":true,"text":"Apple accepted it. Your 4 calendars are back."}"#
        }
        let no = fields["refuse"] as? Bool == true
        guard settle(fields["jobId"] as? String ?? "", key: true, no ? "refused" : "stored", yes: !no, clock) else { return nil }
        return no ? #"{"ok":true,"text":"Turned down. jkai is carrying on without it."}"#
            : #"{"ok":true,"text":"Saved. jkai is carrying on."}"#
    }

    func isRepaired(_ connection: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return repaired.contains(connection)
    }

    /// What the demo's jkai stops for, as the site words it: two things it will
    /// not do without a yes, one it has no key for, and one that is yours to
    /// choose.
    private enum DemoAsk {
        case email, build, key, walk

        /// How it goes about the one with a choice in it.
        func steps(answered: Bool) -> [String: Any]? {
            guard self == .walk else { return nil }
            let list: [[String: Any]] = [
                ["title": "Check the forecast", "status": "done"],
                ["title": "Find walks near home", "status": "done"],
                ["title": "Plan the one you pick", "status": answered ? "done" : "doing"],
            ]
            return ["type": "steps", "approach": "I’ll check the forecast, then find walks that suit it.", "steps": list]
        }

        var next: [String]? { self == .walk ? ["Put it in my calendar", "Find lunch near the end"] : nil }

        static func about(_ message: String) -> DemoAsk? {
            let text = message.lowercased()
            if text.contains("email") { return .email }
            // Before the tides: a page about them is a build.
            if text.contains("build") { return .build }
            if text.contains("plan a walk") { return .walk }
            return text.contains("tide") ? .key : nil
        }

        var doing: String {
            switch self {
            case .email: return "Writing the email"
            case .build: return "Pricing the build"
            case .key: return "Looking up the tides"
            case .walk: return "Looking at Saturday"
            }
        }

        var yes: String {
            switch self {
            case .email: return "Sent. Robin has it, and I'll say here if they reply.\n\n*(Demo mode: nothing was sent.)*"
            case .build: return "Started. I'll say here when there's a preview to look at.\n\n*(Demo mode: nothing was started.)*"
            case .walk: return "Set off at 11 and you’ll be back before the rain.\n\n*(Demo mode: sample data, generated on this iPhone.)*"
            case .key: return "High water on Saturday is at 10:42 and again at 23:05. The beach is at its widest just before five.\n\n*(Demo mode: sample data, generated on this iPhone.)*"
            }
        }

        var no: String {
            switch self {
            case .email: return "Not sent. Tell me what to change and I'll ask again.\n\n*(Demo mode: nothing was sent.)*"
            case .build: return "Not started. Tell me what to change and I'll ask again.\n\n*(Demo mode: nothing was started.)*"
            case .walk: return "No walk, then."
            case .key: return "No problem. I have no tide times without it, so check a harbour board before you set off.\n\n*(Demo mode: sample data, generated on this iPhone.)*"
            }
        }

        func card(jobId: String) -> [String: Any] {
            switch self {
            case .email:
                return Self.confirm("demo-card", "Send email to robin@example.com?", "Send this email?", [
                    ("To", "robin@example.com"),
                    ("Subject", "Saturday"),
                    ("Message", "Hi Robin,\n\nSaturday works. Shall we meet at the station at 10, and walk along the river to lunch?\n\nSam"),
                ], note: "It goes as soon as you say yes.")
            case .build:
                return Self.confirm("demo-build", "Commission a build on SR-Main: A page for tide times", "Start this build?", [
                    ("What", "A page for tide times\n\nToday's high and low water at the beach we go to most, on a line through the day, so it's plain when there will be sand. It should read at a glance on a phone, still work with no signal once it has loaded, and say so when its figures are old. Nothing else on the site changes."),
                    ("Done when", "• The next high and low water are the first thing on the page\n• It opens in under a second on a phone\n• With no signal it shows the last figures and how old they are"),
                    ("Area", "Public site"),
                    ("Stops at", "Draft pull request"),
                    ("Spend", "up to 25 rounds, 2 hours, $2"),
                    ("Quota now", "ChatGPT 34% of the 5-hour window, 12% of the week"),
                ], note: "It never goes live by itself.")
            case .walk:
                let options: [[String: Any]] = [
                    ["label": "The river path", "detail": "4 miles, flat, a café half way", "recommended": true],
                    ["label": "The hill", "detail": "5 miles, a steep finish, the best view"],
                ]
                let question: [String: Any] = ["id": "q1", "text": "Which walk shall I plan around?", "kind": "choice",
                                               "choices": ["The river path", "The hill"], "options": options]
                return ["type": "clarify", "clarifyId": "demo-walk", "questions": [question]]
            case .key:
                // As SR-Main writes one (`formForRequest`).
                return [
                    "type": "secret_request", "requestId": "demo-key", "provider": "custom", "title": "Tide tables",
                    "form": [
                        "id": "demo-key", "jobId": jobId, "requestId": "demo-key", "title": "Key for Tide tables",
                        "why": "I can look up high water at Whitby on Saturday, but the tide service wants a key first. A free one is enough.",
                        "fields": [
                            ["name": "api_key", "label": "API key", "secret": true, "hint": "On your account page, under API keys."],
                            ["name": "bind:host", "label": "Only ever send it to", "secret": false, "value": "api.example.com",
                             "hint": "Check this is the service's own address. The key cannot go anywhere else."],
                        ],
                        "note": "jkai can use it to read at the address below, and never sees it.",
                    ],
                ]
            }
        }

        private static func confirm(_ id: String, _ prompt: String, _ title: String, _ rows: [(String, String)], note: String) -> [String: Any] {
            ["type": "confirm", "confirmId": id, "prompt": prompt, "destructive": true,
             "card": ["title": title, "rows": rows.map { ["label": $0.0, "value": $0.1] }, "note": note] as [String: Any]]
        }
    }

    private static func events(_ frames: [[String: Any]], from first: Int) -> String {
        frames.enumerated().map { index, frame in
            let data = (try? JSONSerialization.data(withJSONObject: frame)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return "id: \(index + first)\ndata: \(data)\n\n"
        }.joined()
    }

    func sentMessages(conversation: String) -> [String] {
        lock.lock(); defer { lock.unlock() }
        return sent[conversation] ?? []
    }

    static func message(id: String, role: String, content: String, at: String, steps: [String: Any]? = nil, next: [String]? = nil) -> String {
        func json(_ key: String, _ value: Any?) -> String {
            guard let value, let data = try? JSONSerialization.data(withJSONObject: value) else { return "" }
            return ", \"\(key)\": " + String(decoding: data, as: UTF8.self)
        }
        let more = json("steps", steps) + json("next", next)
        return "{\"id\": \(SRDemoFixtures.s(id)), \"role\": \(SRDemoFixtures.s(role)), \"content\": \(SRDemoFixtures.s(content)), \"createdAt\": \(SRDemoFixtures.s(at)), \"source\": \"web\", \"toolSteps\": [], \"attachments\": []\(more)}"
    }

    /// A canned answer. Honest about being one, and useful about what the real
    /// thing does with the same question.
    static func reply(to message: String) -> String {
        let text = message.lowercased()
        let lead: String
        if ["sleep", "run", "step", "heart", "hrv", "health", "train", "walk"].contains(where: { text.contains($0) }) {
            lead = "Here's how a health question is answered. For real, jkai reads your own figures (sleep, heart rate, steps and workouts from Apple Health) and replies with the numbers and a short read of the trend.\n\n- **Sleep** last night: 7h 24m, 18 minutes over your week\n- **Resting heart rate**: 52 bpm, down 2\n- **Steps** so far today: 9,120"
        } else if ["news", "story", "headline", "article"].contains(where: { text.contains($0) }) {
            lead = "Here's how a news question is answered. For real, jkai reads the stories on your news desk and summarises the ones that match, with a link to each."
        } else {
            lead = "Thanks. This is a demo reply: in demo mode the assistant is not connected, so nothing you type leaves this iPhone.\n\nFor real, jkai answers from your notes, your health figures and the web, and shows each step it took under the reply."
        }
        return lead + "\n\n*(Demo mode: sample data, generated on this iPhone.)*"
    }

    // MARK: Family tasks

    func tasksJSON(clock: SRDemoFixtures.DemoClock) -> String {
        lock.lock(); defer { lock.unlock() }
        return Self.encode(board(clock))
    }

    /// `POST api/native/family/tasks`: add it to the list.
    func createTask(body: Data?, clock: SRDemoFixtures.DemoClock) -> String? {
        let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let title = ((fields["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        lock.lock(); defer { lock.unlock() }
        var list = board(clock)
        newTasks += 1
        var reward: FamilyReward?
        if let r = fields["reward"] as? [String: Any], let kind = r["kind"] as? String {
            reward = FamilyReward(kind: kind, pence: (r["pence"] as? NSNumber)?.intValue, note: r["note"] as? String)
        }
        let task = FamilyTask(
            id: "t_demo_\(newTasks)", title: title, notes: fields["notes"] as? String,
            deadline: fields["deadline"] as? String, assignee: fields["assigneeId"] as? String,
            createdBy: list.me.id, reward: reward, createdAt: clock.iso(minutesAgo: 0)
        )
        list.open.insert(task, at: 0)
        tasks = list
        return "{\"task\": \(Self.encode(task))}"
    }

    /// `PATCH api/native/family/tasks/<id>` `{action, note?}`: move it along.
    func actOnTask(id: String, body: Data?, clock: SRDemoFixtures.DemoClock) -> String? {
        let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        guard let action = FamilyTaskAction(rawValue: (fields["action"] as? String) ?? "") else { return nil }
        lock.lock(); defer { lock.unlock() }
        var list = board(clock)
        let now = clock.iso(minutesAgo: 0)
        let me = list.me.id

        guard var task = list.open.first(where: { $0.id == id }) ?? list.completed.first(where: { $0.id == id }) else { return nil }
        list.open.removeAll { $0.id == id }
        list.completed.removeAll { $0.id == id }

        switch action {
        case .done:
            task.status = "done"; task.doneBy = me; task.doneAt = now; task.sentBackNote = nil
        case .undo:
            task.status = "open"; task.doneBy = nil; task.doneAt = nil
        case .confirm:
            task.status = "confirmed"; task.confirmedBy = me; task.confirmedAt = now
            if task.doneBy == nil { task.doneBy = me; task.doneAt = now }
        case .sendBack:
            task.status = "open"; task.doneBy = nil; task.doneAt = nil
            task.sentBackNote = (fields["note"] as? String) ?? "Not quite yet."
        case .paid:
            task.reward?.paidAt = now
        case .delete:
            task.status = "deleted"
        }
        if task.status == "confirmed" {
            list.completed.insert(task, at: 0)
        } else if task.status != "deleted" {
            list.open.insert(task, at: 0)
        }
        list.owed = Self.owed(list.completed)
        tasks = list
        return "{\"task\": \(Self.encode(task))}"
    }

    /// The board as it stands, starting from the canned one. Lock held.
    private func board(_ clock: SRDemoFixtures.DemoClock) -> FamilyTasksBoard {
        if let tasks { return tasks }
        let start = (try? JSONDecoder().decode(FamilyTasksBoard.self, from: Data(SRDemoFixtures.familyTasks(clock).utf8)))
            ?? FamilyTasksBoard(me: FamilyTaskMe(id: "f_alex", parent: true), people: [], open: [], completed: [],
                                owed: FamilyOwed(totalPence: 0, items: []))
        tasks = start
        return start
    }

    /// Confirmed with a reward not yet paid.
    static func owed(_ completed: [FamilyTask]) -> FamilyOwed {
        let items = completed.filter { $0.reward != nil && $0.reward?.paid == false }
        return FamilyOwed(totalPence: items.reduce(0) { $0 + ($1.reward?.pence ?? 0) }, items: items)
    }

    private static func encode<T: Encodable>(_ value: T) -> String {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
    }
}

#if DEBUG
/// `-SRStubNetwork` (UI tests only): the site, as far as Welcome's code box
/// needs one. `POST api/native/review-demo` says yes to `stubCode` and 401s
/// anything else; every other request is a 404, as if the site had no such
/// pairing code. Compiled out of Release — the real review code lives only on
/// the server.
final class SRStubURLProtocol: URLProtocol {
    static let stubCode = "UITEST-REVIEW-CODE"

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        var status = 404
        var body = #"{"error":"That pairing code is not valid."}"#
        if url.path.hasSuffix("api/native/review-demo") {
            let sent = Self.body(of: request).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            if (sent?["code"] as? String) == Self.stubCode {
                status = 200
                body = #"{"demo":true}"#
            } else {
                status = 401
            }
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
#endif
