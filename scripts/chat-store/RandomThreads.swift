import XCTest
@testable import SRAppleApp

/// Made-up threads by the hundred, driven as `ChatView` and `JkaiLive` drive
/// the store, and what is on the page at the end held against the site.
///
/// It reports, and does not fail: some rare faults are known, and which seeds
/// have them moves with the timing. What it is for is a change to the store.
/// Run it over the version before as well, and compare.
@MainActor
final class RandomThreads: XCTestCase {
    struct Rng: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    @MainActor final class Run {
        let seed: UInt64
        var rng: Rng
        let site = MemorySite()
        let store: ChatStore
        var log: [String] = []
        var count = 0
        var front = true, shown = true
        var refused: Set<String> = []
        let began = Date()
        init(_ seed: UInt64) {
            self.seed = seed
            rng = Rng(state: seed &* 7919 &+ 13)
            store = ChatStore(conversationId: site.thread)
        }
        func note(_ what: String) { log.append(String(format: "%.2f ", Date().timeIntervalSince(began)) + what) }
        func roll(_ n: Int) -> Int { Int.random(in: 0..<n, using: &rng) }
        func pick(_ of: [Double]) -> Double { of[roll(of.count)] }
        func name(_ kind: String) -> String {
            count += 1
            return same && kind == "phone" ? ["Yes", "No"][roll(2)] : "\(kind)\(count)"
        }
        /// The phone says the same few things over and over.
        var same = false
        var live: MemorySite.Turn? { site.turns.last.flatMap { $0.live ? $0 : nil } }
        var waiting: [String] { live?.waiting.compactMap { GateHold.card($0.frame) } ?? [] }
    }

    @MainActor private final class Town: PretendSite {
        var sites: [String: MemorySite] = [:]
        private func site(_ path: String, _ body: Data?) -> MemorySite? {
            let text = (path.removingPercentEncoding ?? path) + (body.flatMap { String(data: $0, encoding: .utf8) } ?? "")
            guard let at = text.range(of: "thread-") else { return nil }
            return sites[String(text[at.lowerBound...].prefix(43))]
        }
        func reply(_ path: String, _ method: String, _ body: Data?) async throws -> (Int, Data) {
            guard let site = site(path, body) else { return (404, Data("{}".utf8)) }
            return try await site.reply(path, method, body)
        }
        func stream(_ job: String, after: Int?) -> AsyncThrowingStream<SiteClient.StreamFrame, Error> {
            guard let site = site(job, nil) else { return AsyncThrowingStream { $0.finish() } }
            return site.stream(job, after: after)
        }
    }

    // MARK: The screen

    private func appear(_ run: Run) async {
        run.shown = true
        run.store.resume()
        run.store.startPresence()
        await run.store.load()
        await run.store.rejoin()
    }

    private func leave(_ run: Run) {
        run.shown = false
        run.store.stop()
        run.store.stopPresence()
    }

    private func back(_ run: Run) {
        run.front = false
        run.store.stopPresence()
        run.site.freeze()
    }

    private func forward(_ run: Run) {
        run.front = true
        run.site.thaw()
        run.store.resume()
        run.store.startPresence()
        Task { await run.store.rejoin() }
    }

    private func hear(_ run: Run, _ event: JkaiEvent) {
        guard run.shown, run.front else { return }
        let store = run.store
        for action in JkaiEventAction.route(event, open: [run.site.thread]) {
            switch action {
            case .reload: Task { await store.reloadFromServer() }
            case .probe: Task { await store.rejoin() }
            case .turnEnded(_, let job): Task { await store.serverTurnEnded(jobId: job) }
            default: break
            }
        }
    }

    // MARK: One made-up thread

    private func step(_ run: Run) {
        let store = run.store, site = run.site
        let here = run.front && run.shown
        switch run.roll(rough ? 120 : 100) {
        case 100..<103 where here:
            let words = run.name("phone"), back = run.pick([4.2, 5, 7])
            guard !store.sending, !site.offline, site.refuses == nil, !site.pending else { return }
            run.note("phone sends \(words): it gets there, its reply does not; in range again \(back) s later")
            site.deaf = true
            Task { await store.send(words) }
            Task { try? await Task.sleep(for: .seconds(back)); site.offline = false }
        case 103..<105 where run.front && run.shown:
            let late = run.pick([0.3, 1, 2.5])
            run.note("a page asked for \(late) s late")
            site.loadLate = [late]
            Task { await store.reloadFromServer() }
        case 108..<114 where run.live != nil && run.waiting.isEmpty:
            run.note("done")
            site.done(run.name("answer"))
        case 114..<120 where run.live != nil:
            let words = run.name("w") + ". "
            guard run.waiting.isEmpty else { return }
            run.note("says \(words)")
            site.say(words)
        case 105..<108:
            site.pending.toggle()
            run.note("sends are held: \(site.pending)")
            if !site.pending { site.accept() }
        case 0..<13 where here && !store.sending:
            let words = run.name("phone")
            if site.refuses != nil { run.refused.insert(words) }
            run.note("phone sends \(words)")
            Task { await store.send(words) }
        case 13..<20:
            let words = run.name("desk")
            run.note("desk sends \(words)")
            site.post(words)
        case 20..<34 where run.live != nil && run.waiting.isEmpty:
            let words = run.name("w") + ". "
            run.note("says \(words)")
            site.say(words)
        case 34..<37 where run.live != nil:
            run.note("a tool")
            site.push(["type": "tool_result", "tool": "weather", "status": "ok"])
        case 37..<51 where run.live != nil:
            let card = run.name("c") + "/" + site.thread
            run.note("asks \(card.prefix { $0 != "/" })")
            site.confirm(card)
        case 51..<57 where !run.waiting.isEmpty:
            let card = run.waiting[run.roll(run.waiting.count)]
            run.note("desk answers \(card.prefix { $0 != "/" })")
            site.answer(card)
        case 57..<66 where here && store.approval != nil && !store.answering:
            run.note("phone says no to \(store.cardId!.prefix { $0 != "/" })")
            Task { await store.answerApproval(false) }
        case 66..<69 where here && store.approval != nil && !store.answering:
            run.note("phone says yes to \(store.cardId!.prefix { $0 != "/" })")
            Task { await store.answerApproval(true) }
        case 69..<72 where here && !run.waiting.isEmpty:
            let card = run.waiting[run.roll(run.waiting.count)]
            run.note("presses \(card.prefix { $0 != "/" })")
            Task { await store.bringUp(card) }
        case 72..<77 where run.live != nil && run.waiting.isEmpty:
            run.note("done")
            site.done(run.name("answer"))
        case 77..<80 where run.live != nil:
            run.note("fails")
            site.fail("It broke.")
        case 80..<82 where here && store.sending:
            run.note("stop")
            Task { await store.cancel() }
        case 82..<84 where here && !store.sending && store.failedSend != nil:
            run.note("try again")
            Task { await store.retryFailedSend() }
        case 84..<88 where run.shown:
            if run.front { run.note("to the back"); back(run) } else { run.note("to the front"); forward(run) }
        case 88..<91 where run.front:
            if run.shown { run.note("leaves"); leave(run) } else { run.note("returns"); Task { await appear(run) } }
        case 91..<93:
            run.note("drops")
            site.drop()
        case 93..<95:
            site.offline.toggle()
            run.note(site.offline ? "offline" : "online")
            if site.offline { site.drop() }
        case 95..<96:
            site.refuses = site.refuses == nil ? "No." : nil
            run.note("refuses \(site.refuses != nil)")
        case 96..<100:
            site.takes = run.pick([0.005, 0.1, 0.5])
            site.probeTakes = run.pick([0.02, 0.05, 0.3])
            site.loadTakes = run.pick([0.03, 0.1, 0.4])
            site.eventTakes = run.pick([0.002, 0.02, 0.2])
            run.note("line \(site.takes) \(site.probeTakes) \(site.loadTakes) \(site.eventTakes)")
        default:
            break
        }
    }

    /// What is on the page that the site would not say.
    private func wrong(_ run: Run) -> [String] {
        let store = run.store, site = run.site
        var out: [String] = []
        if run.same {
            // Nothing of the phone's is lost without a word, or called unsent
            // when it went, or there twice.
            let went = site.lastSend.map { site.receipts[$0.id] != nil } ?? true
            if !went, store.failedSend == nil, !store.sending { out.append("lost without a word") }
            if let failed = store.failedSend, site.receipts[failed.request.requestId] != nil {
                out.append(run.live == nil ? "called unsent, and it went" : "called unsent as it is answered")
            }
            // (What the desk asked is read once its turn is over, as before.)
            let own: (String) -> Bool = { ["Yes", "No"].contains($0) }
            let asked = store.messages.filter(\.isUser).map(\.content).filter(own), there = site.rows.filter { $0["role"] as? String == "user" }.compactMap { $0["content"] as? String }.filter(own)
            let unsent = store.failedSend.map { $0.pendingSince == nil ? [$0.request.message] : [] } ?? []
            if out.isEmpty, asked != there + unsent { out.append(asked.count > (there + unsent).count ? "a question too many" : asked.count < (there + unsent).count ? "a question too few" : "questions out of order") }
            if site.loads > 60 { out.append("reads and reads: \(site.loads / 50 * 50)") }
            if run.live == nil, store.sending { out.append("busy with a turn that is over") }
            return out
        }
        let page = store.messages
        let saved0 = Set(site.rows.compactMap { $0["content"] as? String })
        let all = page.map(\.content).joined(separator: " ")
        if let turn = run.live {
            let waiting = run.waiting
            if waiting.isEmpty {
                if store.cardId != nil { out.append("a card nobody waits at") }
                if !store.sending { out.append("the turn is not followed") }
            } else {
                if store.cardId == nil { out.append("no card") } else if !waiting.contains(store.cardId!) { out.append("another turn's card") }
                if store.cardId != nil && store.sending { out.append("busy at a card") }
            }
            let said = turn.frames.compactMap { $0["type"] as? String == "token" ? $0["delta"] as? String : nil }.map { $0.trimmingCharacters(in: .whitespaces) }
            if said.contains(where: { !(all + " ").contains($0) }) { out.append(waiting.isEmpty ? "its words are missing" : "its words are missing at a card") }
            if store.message == "Superseded by new request" { out.append("says superseded over a live turn") }
        } else {
            if store.cardId != nil { out.append("a card for a turn that is over") }
            if store.sending { out.append("busy with a turn that is over") }
            if let last = site.turns.last, last.status == "done", let reply = last.frames.last?["result"] as? [String: Any],
               !all.contains(reply["message"] as? String ?? "?") { out.append("the answer is missing") }
        }
        for n in 0...run.count where all.components(separatedBy: "w\(n). ").count + (all.hasSuffix("w\(n).") ? 1 : 0) > 2 { out.append("words said twice"); break }
        let words = page.map(\.content)
        if page.contains(where: { row in row.isUser && words.filter { $0 == row.content }.count > 1 }) { out.append("a message shown twice") }
        if page.contains(where: { row in row.content.hasPrefix("answer") && words.filter { $0 == row.content }.count > 1 }) { out.append("an answer shown twice") }
        let order = site.rows.compactMap { $0["content"] as? String }
        let places = words.compactMap { order.firstIndex(of: $0) }
        if zip(places, places.dropFirst()).contains(where: { $0 > $1 }) { out.append("out of order") }
        if let failed = store.failedSend, saved0.contains(failed.request.message) {
            out.append(store.message?.hasPrefix("Not sent") == true ? "says not sent, and it was" : "Try again for one that went")
        }
        if let first = site.turns.last, let ask = order.last(where: { $0.hasPrefix("phone") || $0.hasPrefix("desk") }), let at = words.firstIndex(of: ask) {
            let own = Set(first.frames.compactMap { $0["type"] as? String == "token" ? ($0["delta"] as? String)?.trimmingCharacters(in: .whitespaces) : nil })
            let older = site.turns.dropLast().flatMap { $0.frames }.compactMap { $0["type"] as? String == "token" ? ($0["delta"] as? String)?.trimmingCharacters(in: .whitespaces) : nil }
            let below = words[(at + 1)...].joined(separator: " ") + " "
            if older.contains(where: { !own.contains($0) && below.contains($0 + " ") }) { out.append("an older turn's words under the newest question") }
        }
        if site.loads > 60 { out.append("reads and reads: \(site.loads / 50 * 50)") }
        if site.asked > 80 { out.append("asks and asks: \(site.asked / 100)00") }
        if page.contains(where: { !$0.isUser && $0.content.isEmpty && $0.id != store.liveMessageId }) { out.append("a row that says …") }
        let saved = Set(site.rows.compactMap { $0["content"] as? String })
        if !store.sending, store.failedSend == nil,
           let lost = page.first(where: { $0.isUser && $0.id.hasPrefix("local-user-") && !saved.contains($0.content) }) {
            out.append(run.refused.contains(lost.content) ? "refused, and looks sent" : "never sent, and looks sent")
        }
        return out
    }

    /// Nothing wrong, or what still is after a while.
    private func settle(_ run: Run, _ limit: Double) async -> [String] {
        let end = Date().addingTimeInterval(limit)
        var now = wrong(run)
        while true {
            if now.isEmpty {
                try? await Task.sleep(for: .milliseconds(900))
                now = wrong(run)
                if now.isEmpty { return [] }
            }
            guard Date() < end else { return now }
            try? await Task.sleep(for: .milliseconds(100))
            now = wrong(run)
        }
    }

    private func drive(_ run: Run) async -> [String] {
        let site = run.site
        site.probeTakes = 0.05; site.loadTakes = 0.09; site.eventTakes = 0.01
        site.channel = { [weak self, weak run] event in if let self, let run { self.hear(run, event) } }
        if run.same {
            for (n, words) in ["Yes", "Very well.", "No", "As you like."].enumerated() {
                site.rows.append(["id": "old-\(n)", "role": n % 2 == 0 ? "user" : "assistant", "content": words, "toolSteps": [Any](),
                                  "attachments": [Any](), "createdAt": MemorySite.stamp(Date().addingTimeInterval(-86400 + Double(n)))])
            }
        }
        await appear(run)
        for _ in 0..<((rough ? 14 : 8) + run.roll(12)) {
            step(run)
            try? await Task.sleep(for: .seconds(run.pick([0, 0.01, 0.05, 0.2, 0.4, 0.8, 1.5])))
        }
        site.offline = false
        site.refuses = nil
        site.deaf = false
        site.loadLate = []
        if site.pending { site.accept() }
        site.takes = 0.05; site.probeTakes = 0.05; site.loadTakes = 0.09; site.eventTakes = 0.01
        run.note("— quiet")
        var faults: [String] = []
        if run.front && run.shown { faults += await settle(run, 14).map { "until the next time it is opened: " + $0 } }
        if !faults.isEmpty { run.note("state: " + state(run)) }
        if !run.front { forward(run) } else if !run.shown { await appear(run) } else { back(run); forward(run) }
        run.note("— opened again")
        let after = await settle(run, 14)
        if !after.isEmpty { run.note("state: " + state(run)) }
        faults += after.map { "even so: " + $0 }
        run.store.stopPresence()
        run.store.stop()
        ActiveTurns().clear(site.thread)
        return faults
    }

    /// Lost replies, late pages and held sends as well.
    private var rough = false
    private var same = false

    private func state(_ run: Run) -> String {
        let s = run.store
        return "page \(s.messages.map { ($0.isUser ? "Q:" : "A:") + $0.content }) card \(s.cardId.map { String($0.prefix { $0 != "/" }) } ?? "-") sending \(s.sending) banner \(s.message ?? "-") tryAgain \(s.failedSend != nil) | site \(run.site.turns.last?.status ?? "-") waiting \(run.waiting.map { $0.prefix { $0 != "/" } })"
    }

    private func many(_ kind: String, presence: Bool, events: Bool) async {
        SiteClient.shared.pretendPaired("a stand-in's token")
        let town = Town()
        SiteClient.shared.pretend = town
        Presence.shared.takes = 0.2
        defer {
            SiteClient.shared.pretend = nil
            Presence.shared.takes = nil
            JkaiLive.shared.note(.off)
        }
        let runs = seeds.map { seed -> Run in
            let run = Run(seed)
            run.site.presence = presence
            run.site.events = events
            run.same = same
            town.sites[run.site.thread] = run.site
            return run
        }
        var found: [String: [Run]] = [:]
        await withTaskGroup(of: (Int, [String]).self) { group in
            for (index, run) in runs.enumerated() {
                group.addTask { @MainActor in
                    try? await Task.sleep(for: .milliseconds(index * 15))
                    return (index, await self.drive(run))
                }
            }
            for await (index, faults) in group { for fault in Set(faults) { found[fault, default: []].append(runs[index]) } }
        }
        print("THREADS \(runs.count), \(kind): \(Set(found.values.flatMap { $0.map(\.seed) }).count) went wrong")
        for (fault, runs) in found.sorted(by: { $0.key < $1.key }) {
            let runs = runs.sorted { $0.log.count < $1.log.count }
            print("THREADS   \(runs.count)\t\(fault)\tseeds \(runs.prefix(12).map { String($0.seed) }.joined(separator: " "))")
        }
        for (fault, runs) in found.sorted(by: { $0.key < $1.key }) {
            for run in runs.sorted(by: { $0.log.count < $1.log.count }).prefix(2) {
                print("THREAD [\(fault)] seed \(run.seed)\n  " + run.log.joined(separator: "\n  "))
            }
        }
    }

    /// `RANDOM_THREADS=500`, or some of them by number, `RANDOM_THREADS=251-500`.
    private var seeds: ClosedRange<UInt64> {
        let ends = (ProcessInfo.processInfo.environment["RANDOM_THREADS"] ?? "").split(separator: "-").compactMap { UInt64($0) }
        return ends.count == 2 ? ends[0]...max(ends[0], ends[1]) : 1...max(1, ends.first ?? 200)
    }

    /// As the live site is: the channel on, and the stream let go at a card.
    func testThreads() async { await many("as the site is", presence: false, events: true) }
    /// With lost replies, late pages and messages held as well.
    func testRoughThreads() async { rough = true; await many("on a bad line", presence: false, events: true) }
    /// The phone says "Yes" and "No", over and over.
    func testTheSameWords() async { rough = true; same = true; await many("the same words again", presence: false, events: true) }
    /// `JKAI_DURABLE_TURNS` off.
    func testWithoutTheChannel() async { await many("without the channel", presence: false, events: false) }
    /// `JKAI_PHONE_PRESENCE` on: the stream is held at a card.
    func testHeldAtACard() async { await many("with the stream held", presence: true, events: true) }
}
