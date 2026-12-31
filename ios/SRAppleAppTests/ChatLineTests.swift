import XCTest
@testable import SRAppleApp

/// Chat's sentence, the questions it offers, and what to do with an answer.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class ChatLineTests: XCTestCase {

    private let london = TimeZone(identifier: "Europe/London")!
    /// Tuesday 27 October 2026, 15:00 in London (GMT).
    private let three = Date(timeIntervalSince1970: 1_793_113_200)

    private func facts(hour: Int = 15) -> HomeBriefing.Facts {
        HomeBriefing.Facts(now: three.addingTimeInterval(Double(hour - 15) * 3600), zone: london)
    }

    private func late(_ title: String = "Put the bins out", count: Int = 1, since: String? = "Mon 26 Oct") -> HomeBriefing.Tasks {
        .init(toDo: 3, overdue: count, awaiting: 0, parent: true, owedPence: 0, overdueTitle: title, nextTitle: title,
              nextDue: nil, overdueSince: since)
    }

    private func vital(_ key: String, _ value: Double, _ shown: String, _ delta: Double?, _ improving: Bool? = nil) -> HomeBriefing.Vital {
        .init(key: key, label: key, value: value, shown: shown, delta: delta, deltaDisplay: nil, improving: improving)
    }

    private var swimming: HomeBriefing.Diary {
        .init(title: "Swimming", start: three.addingTimeInterval(105 * 60), leaveBy: three.addingTimeInterval(92 * 60), place: "Leisure Centre")
    }

    // MARK: - The sentence

    func testWhatJkaiHasForYouComesFirst() {
        var f = facts()
        f.tasks = late()
        XCTAssertEqual(ChatLine.sentence(f, name: "Alex Kelly", live: .init(waiting: ["Backups"], replies: ["Training plan"], running: ["Blog draft"])).spoken,
                       "Good afternoon, Alex. “Backups” is waiting on you, an answer is ready and I’m working on another.")
        XCTAssertEqual(ChatLine.sentence(f, name: "Alex", live: .init(replies: ["Training plan"])).spoken,
                       "Good afternoon, Alex. Your answer on “Training plan” is ready.")
        XCTAssertEqual(ChatLine.sentence(f, name: "Alex", live: .init(replies: ["Training plan"], running: ["Blog draft"])).spoken,
                       "Good afternoon, Alex. Your answer on “Training plan” is ready and I’m working on another.")
        XCTAssertEqual(ChatLine.sentence(f, name: "Alex", live: .init(running: ["Blog draft"])).spoken,
                       "Good afternoon, Alex. I’m working on “Blog draft”.")
        XCTAssertEqual(ChatLine.sentence(f, name: nil, live: .init(replies: ["A", "B"], running: ["C", "D"])).spoken,
                       "Good afternoon. 2 answers are ready and I’m working on 2 threads.")
    }

    func testOtherwiseTheDaysTwoMostPressing() {
        var f = facts()
        f.tasks = late()
        f.diary = [swimming]
        f.failingFlows = ["Morning brief"]
        let line = ChatLine.sentence(f, name: "Alex", live: .init())
        XCTAssertEqual(line.spoken, "Good afternoon, Alex. “Put the bins out” is late and Swimming is at 16:45. Shall we sort it?")
        XCTAssertEqual(line.runs.first { $0.text == "“Put the bins out”" }?.weight, .bad)
        f.tasks = late(count: 3)
        f.diary = []
        XCTAssertEqual(ChatLine.sentence(f, name: "Alex", live: .init()).spoken,
                       "Good afternoon, Alex. 3 tasks are late and “Morning brief” is failing. Shall we sort it?")
    }

    func testOneMoreIsNotSeveral() {
        var f = facts()
        f.tasks = late()
        f.tasks?.overdue = 2
        XCTAssertTrue(ChatLine.asks(f)[0].prompt.contains("There is another late one after it."), ChatLine.asks(f)[0].prompt)
        f.tasks?.overdue = 3
        XCTAssertTrue(ChatLine.asks(f)[0].prompt.contains("There are 2 more late ones after it."), ChatLine.asks(f)[0].prompt)
        f.tasks?.overdue = 1
        XCTAssertFalse(ChatLine.asks(f)[0].prompt.contains("after it."), ChatLine.asks(f)[0].prompt)
    }

    /// Nothing has answered yet, or could: that is not a quiet day.
    func testNotKnowingIsNotNothing() {
        var f = facts(hour: 9)
        f.known = false
        XCTAssertEqual(ChatLine.sentence(f, name: "Sam", live: .init()).spoken, "Good morning, Sam. Ask me anything.")
    }

    func testAQuietDayIsAnOffer() {
        XCTAssertEqual(ChatLine.sentence(facts(hour: 9), name: "Sam", live: .init()).spoken, "Good morning, Sam. Nothing is pressing. Ask me anything.")
    }

    func testWhatHasStartedIsNotNext() {
        var f = facts(hour: 18)
        f.diary = [swimming]
        XCTAssertFalse(ChatLine.sentence(f, name: "Alex", live: .init()).spoken.contains("Swimming"))
        XCTAssertFalse(ChatLine.asks(f).contains { $0.id == "diary" })
    }

    // MARK: - The asks

    func testTheAsksAreAboutToday() {
        var f = facts()
        f.tasks = late()
        f.vitals = [vital("rhr", 58, "58 bpm", 6, false)]
        f.diary = [swimming]
        let asks = ChatLine.asks(f)
        XCTAssertEqual(asks.map(\.label), ["Sort “Put the bins out”", "Why is my heart rate up?", "Plan around Swimming", "What’s on today?"])
        XCTAssertEqual(asks.map(\.why), ["Late since Mon 26 Oct", "Resting 58 bpm, 6 above your normal", "16:45, leave by 16:32", nil])
        XCTAssertTrue(asks[2].prompt.hasPrefix("Swimming is at 16:45 at Leisure Centre, and we need to leave by 16:32."), asks[2].prompt)
    }

    func testNothingIsAskedWithNothingBehindIt() {
        var f = facts()
        // An ordinary heart, a good night, a trip months off with nothing open.
        f.vitals = [vital("rhr", 52, "52 bpm", -2, true), vital("sleep", 7.4, "7h 24m", 0.3, true), vital("hrv", 64, "64 ms", 5, true)]
        f.trip = .init(place: "Lisbon", days: 80, questions: 0, nextStop: nil, leaveInMinutes: nil)
        XCTAssertEqual(ChatLine.asks(f).map(\.id), ["today", "messages", "plan", "house"], "only what is always worth asking")
        XCTAssertEqual(ChatLine.asks(facts(hour: 20)).first?.label, "What’s on tomorrow?")
    }

    func testTheBodyAsksOnlyItsWorst() {
        var f = facts()
        f.vitals = [vital("rhr", 58, "58 bpm", 6, false), vital("sleep", 5.2, "5h 12m", -2, false), vital("hrv", 40, "40 ms", -22, false)]
        XCTAssertEqual(ChatLine.asks(f).filter { $0.source == .vitals || $0.source == .sleep }.map(\.id), ["heart"])
        f.vitals.removeFirst()
        XCTAssertEqual(ChatLine.asks(f).first?.why, "5h 12m asleep")
        f.vitals = [vital("hrv", 40, "40 ms", -22, false)]
        XCTAssertEqual(ChatLine.asks(f).first?.label, "Why is my HRV down?")
        f.vitals = [vital("sleep", 0, "—", nil)]
        XCTAssertEqual(ChatLine.asks(f).first?.id, "today", "a night nobody measured is not a short one")
    }

    func testTripsAndDecisions() {
        var f = facts()
        f.trip = .init(place: "Lisbon", days: 5, questions: 3, nextStop: nil, leaveInMinutes: nil)
        XCTAssertEqual(ChatLine.asks(f).first?.label, "Decide what’s left for Lisbon")
        XCTAssertEqual(ChatLine.asks(f).first?.why, "3 questions, 5 days to go")
        f.trip = .init(place: "Lisbon", days: 1, questions: 0, nextStop: nil, leaveInMinutes: nil)
        XCTAssertEqual(ChatLine.asks(f).first?.why, "Tomorrow")
        f.trip = .init(place: "Lisbon", days: nil, questions: 2, nextStop: "Castle", leaveInMinutes: 12)
        XCTAssertEqual(ChatLine.asks(f).first?.label, "What’s next in Lisbon?")
        XCTAssertEqual(ChatLine.asks(f).first?.why, "Next is Castle")
        f.trip = nil
        f.toDecide = 2
        f.decideTitle = "Move the backups to Sunday"
        XCTAssertEqual(ChatLine.asks(f).first?.why, "Move the backups to Sunday")
    }

    func testAFullDayKeepsToFourAndNeverRepeatsAnId() {
        var f = facts()
        f.tasks = late()
        f.vitals = [vital("rhr", 58, "58 bpm", 6, false)]
        f.failingFlows = ["Morning brief", "Inbox sweep"]
        f.diary = [swimming]
        f.trip = .init(place: "Lisbon", days: 5, questions: 3, nextStop: nil, leaveInMinutes: nil)
        f.toDecide = 2
        f.readiness = .init(score: 72, label: "Primed", recommendation: "")
        f.newsUnseen = 5
        f.topStory = "Something happened"
        XCTAssertEqual(ChatLine.asks(f).map(\.id), ["task", "heart", "flow", "diary"])
        let all = ChatLine.asks(f, limit: 99)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertTrue(all.allSatisfy { !$0.prompt.isEmpty && !$0.icon.isEmpty })
    }

    func testTrainingIsNotOfferedInTheEvening() {
        var f = facts(hour: 10)
        f.readiness = .init(score: 72, label: "Primed", recommendation: "")
        XCTAssertEqual(ChatLine.asks(f).first?.label, "What should I train today?")
        var evening = facts(hour: 20)
        evening.readiness = f.readiness
        XCTAssertFalse(ChatLine.asks(evening).contains { $0.id == "train" })
    }

    // MARK: - The threads

    func testWhatIsForYouIsAtTheTopOfTheLine() {
        let states: [String: ChatLine.State] = ["c": .running, "d": .waiting, "b": .reply]
        XCTAssertEqual(ChatLine.ordered(["a", "b", "c", "d", "e"]) { states[$0] }, ["d", "b", "c", "a", "e"])
        XCTAssertEqual(ChatLine.ordered(["a", "b"]) { _ in nil }, ["a", "b"], "otherwise the day as it went")
    }

    func testTheLineIsTodaysAndWhateverIsWaiting() {
        func on(_ hoursAgo: Double, _ state: ChatLine.State? = nil, hour: Int = 15) -> Bool {
            let now = facts(hour: hour).now
            return ChatLine.onTheLine(now.addingTimeInterval(-hoursAgo * 3600), state: state, now: now, zone: london)
        }
        XCTAssertTrue(on(14), "one in the morning is today")
        XCTAssertFalse(on(16), "last night is not")
        XCTAssertTrue(on(16, .waiting), "unless it is waiting on you")
        XCTAssertTrue(on(2, hour: 25), "one in the morning still has the evening")
        XCTAssertFalse(on(9, hour: 25))
        XCTAssertFalse(ChatLine.onTheLine(nil, state: nil, now: three, zone: london))
    }

    // MARK: - The rail

    func testAQuestionAndItsAnswerAreOnePiece() {
        let rail = ChatLine.rail([.init(mine: true), .init(mine: false, looked: true), .init(mine: true), .init(mine: false)])
        XCTAssertEqual(rail.turns.map(\.count), [1, 2, 1, 1])
        XCTAssertEqual(rail.turns[0][0], LineSpan(above: .none, below: .solid, index: 0, count: 3))
        XCTAssertEqual(rail.turns[1], [LineSpan(above: .solid, below: .solid, index: 1, count: 3),
                                       LineSpan(above: .solid, below: .none, index: 2, count: 3)])
        XCTAssertEqual(rail.turns[2][0], LineSpan(above: .none, below: .solid, index: 0, count: 2), "the next question starts again")
        XCTAssertEqual(rail.turns[3][0].below, .none)
        XCTAssertTrue(rail.after.isEmpty)
    }

    func testTheRailWithNobodyAsking() {
        // jkai wrote first, twice, and then you did, twice.
        let rail = ChatLine.rail([.init(mine: false), .init(mine: false), .init(mine: true), .init(mine: true)], after: 1)
        XCTAssertEqual(rail.turns.map { $0[0].above }, [.none, .solid, .none, .solid])
        XCTAssertEqual(rail.turns.map { $0[0].below }, [.solid, .none, .solid, .solid])
        XCTAssertEqual(rail.after, [LineSpan(above: .solid, below: .none, index: 2, count: 3)], "what is waiting belongs to the last question")
        XCTAssertTrue(ChatLine.rail([]).turns.isEmpty)
        XCTAssertEqual(ChatLine.rail([], after: 1).after, [LineSpan(above: .none, below: .none)])
    }

    /// jkai writes every morning and nobody answers: three pieces, each with
    /// its day over it.
    func testUnansweredMorningsAreEachTheirOwnDay() {
        let day = { (n: Double) in Date(timeIntervalSince1970: 1_800_000_000 + n * 86_400) }
        let mornings = (0..<3).map { ChatLine.Turn(mine: false, day: day(Double($0))) }
        XCTAssertEqual(ChatLine.rail(mornings).turns.map { $0[0].above }, [.none, .none, .none])
        XCTAssertEqual(ChatLine.headed(mornings, today: day(2)), [true, true, true])
        XCTAssertEqual(ChatLine.headed(Array(mornings.suffix(1)), today: day(2)), [false], "a thread that is all today's says nothing")
        XCTAssertEqual(ChatLine.headed([.init(mine: true, day: day(1)), .init(mine: false, day: day(1)), .init(mine: true, day: day(1))], today: day(2)),
                       [true, false, false])
    }

    /// Midnight between a question and its answer leaves them one piece, and
    /// the next question says which day it is.
    func testMidnightDoesNotPartAQuestionFromItsAnswer() {
        let one = Date(timeIntervalSince1970: 1_800_000_000), two = one.addingTimeInterval(86_400)
        let turns = [ChatLine.Turn(mine: true, day: one), .init(mine: false, day: two), .init(mine: true, day: two), .init(mine: false, day: two)]
        XCTAssertEqual(ChatLine.rail(turns).turns.map { $0[0].above }, [.none, .solid, .none, .solid])
        XCTAssertEqual(ChatLine.headed(turns, today: two), [true, false, true, false])
    }

    func testATurnStillWorkingHasOneRow() {
        XCTAssertEqual(ChatLine.Turn(mine: false, looked: true, said: false).rows, 1)
        XCTAssertEqual(ChatLine.Turn(mine: false, looked: false, said: false).rows, 1, "an answer is never no rows at all")
        XCTAssertEqual(ChatLine.Turn(mine: true, looked: true).rows, 1)
    }

    func testShortPlainWordsAreAHeadline() {
        XCTAssertTrue(ChatLine.headline("How did week 6 go? Plan attached."))
        XCTAssertFalse(ChatLine.headline("First line\nsecond line"))
        XCTAssertFalse(ChatLine.headline("What does `launchctl` do?"))
        XCTAssertFalse(ChatLine.headline(String(repeating: "word ", count: 40)))
    }

    func testWhatItIsLookingAtNow() {
        XCTAssertEqual(ChatLine.lookedUp([.init(tool: "health_summary", failed: false)], working: true), "Looking at your health")
        XCTAssertEqual(ChatLine.lookedUp([.init(tool: "jkai_extended", failed: false)], working: true), "1 step so far")
    }

    // MARK: - An answer

    private func steps(_ names: String..., failed: Set<String> = []) -> [ChatLine.Step] {
        names.map { .init(tool: $0, failed: failed.contains($0)) }
    }

    func testWhatItLookedUpIsInWords() {
        XCTAssertEqual(ChatLine.lookedUp(steps("health_activities", "health_summary", "web_search")),
                       "Looked at your activities, your health and the web")
        XCTAssertEqual(ChatLine.lookedUp(steps("health_summary", "health_readiness")), "Looked at your health")
        XCTAssertEqual(ChatLine.lookedUp(steps("gmail_search", "apple_calendar_list", "weather_now", "ha_query_state", "jkai_extended")),
                       "Looked at your email, your calendar, the weather and 2 more")
        XCTAssertEqual(ChatLine.lookedUp(steps("jkai_extended")), "Took 1 step")
        XCTAssertNil(ChatLine.lookedUp([]))
        XCTAssertEqual(ChatLine.failures(steps("web_search", "health_summary", failed: ["web_search"])), "1 didn’t answer")
        XCTAssertEqual(ChatLine.failures(steps("web_search", failed: ["web_search"])), "It didn’t answer")
        XCTAssertNil(ChatLine.failures(steps("web_search")))
    }

    func testAnAnswersOwnDeskComesFirst() {
        let answer = ChatLine.Answer(asks: [.init(id: "draft", label: "Draft week 7", text: "Use the selected context…")],
                                     links: [.init(id: "health", label: "Open health", href: "/health")], hasDesk: true,
                                     steps: steps("health_activities"), text: "…", newest: true)
        XCTAssertEqual(ChatLine.next(answer), [
            .init(id: "draft", label: "Draft week 7", icon: "arrow.turn.down.right", act: .compose("Use the selected context…")),
            .init(id: "health", label: "Open health", icon: "heart.fill", act: .page(.health)),
            .init(id: "desk", label: "On the desk", icon: "sidebar.right", act: .desk),
        ])
    }

    func testASitePathOpensTheAppsOwnPage() {
        XCTAssertEqual(ChatLine.page(href: "/health/sleep?night=2026-10-27"), .sleep)
        XCTAssertEqual(ChatLine.page(href: "/health/coach"), .coach)
        XCTAssertEqual(ChatLine.page(href: "/health/goals"), .goals)
        XCTAssertEqual(ChatLine.page(href: "/drive/"), .drive)
        XCTAssertNil(ChatLine.page(href: "/blog/a-post"))
        XCTAssertNil(ChatLine.page(href: "https://example.org/health"))
        XCTAssertNil(ChatLine.page(href: "//example.org/health"))
        let away = ChatLine.next(.init(links: [.init(id: "x", label: "Read it", href: "https://example.org")], text: "…"))
        XCTAssertEqual(away.first?.act, .link("https://example.org"))
        let shut = ChatLine.next(.init(links: [.init(id: "x", label: "Open Drive", href: "/drive")], text: "…"), pages: [.health])
        XCTAssertEqual(shut.first?.act, .link("/drive"), "a page this person has not got stays a link")
    }

    func testAnOlderAnswerOnlyOpensThings() {
        let answer = ChatLine.Answer(asks: [.init(id: "draft", label: "Draft week 7", text: "…")], hasDesk: true, steps: steps("health_sleep"))
        XCTAssertEqual(ChatLine.next(answer).map(\.act), [.page(.sleep), .desk])
        XCTAssertEqual(ChatLine.next(.init(text: "Hello")), [])
    }

    func testAPlainAnswerGetsQuestionsThatFollow() {
        XCTAssertEqual(ChatLine.next(.init(text: "Yes.", newest: true)).map(\.label), ["What should I do next?", "Tell me more"])
        XCTAssertEqual(ChatLine.next(.init(text: String(repeating: "word ", count: 300), newest: true)).map(\.label),
                       ["Give me the short version", "What should I do next?"])
        let health = ChatLine.next(.init(steps: steps("health_summary"), text: String(repeating: "word ", count: 100), newest: true))
        XCTAssertEqual(health.map(\.label), ["Open Health", "How does that compare with last month?", "What should I do next?"])
        XCTAssertTrue(health.dropFirst().allSatisfy { $0.act == .send($0.label) }, "what is sent is what is read")
        XCTAssertEqual(Set(health.map(\.id)).count, 3)
    }

    func testAPageNobodyMayOpenIsNotOffered() {
        XCTAssertFalse(ChatLine.next(.init(steps: steps("workflow_list"), text: "…"), pages: [.health]).contains { $0.act == .page(.flows) })
        XCTAssertFalse(ChatLine.next(.init(steps: [.init(tool: "health_summary", failed: true)], text: "…")).contains { $0.act == .page(.health) },
                       "a page it could not read is not where the answer came from")
    }

    // MARK: - The family's side

    func testTheFamilysSentence() {
        XCTAssertEqual(ChatLine.family(unread: 3, latest: "Sam Kelly: Dinner at 7?", ago: "2 min ago").spoken, "3 new messages, the latest from Sam.")
        XCTAssertEqual(ChatLine.family(unread: 1, latest: "Sam: Dinner at 7?", ago: nil).spoken, "One new message from Sam.")
        XCTAssertEqual(ChatLine.family(unread: 0, latest: "Sam: Dinner at 7?", ago: "2 h ago").spoken, "You’re up to date. Sam had the last word, 2 h ago.")
        XCTAssertEqual(ChatLine.family(unread: 0, latest: "You: On my way", ago: nil).spoken, "You’re up to date. You had the last word.")
        XCTAssertEqual(ChatLine.family(unread: 0, latest: nil, ago: nil).spoken, "Nobody has said anything yet. Start with hello.")
        XCTAssertEqual(ChatLine.family(unread: 0, latest: nil, ago: nil, known: false).spoken, "Write to everyone at once.")
        XCTAssertEqual(ChatLine.family(unread: 1, latest: "You: On my way", ago: nil).spoken, "One new message.", "a new one is never your own")
    }

    // MARK: - What jkai offers itself

    func testJkaisOwnOffersComeFirstAndSendThemselves() {
        let answer = ChatLine.Answer(asks: [.init(id: "a", label: "Ask", text: "Longer")], hasDesk: true,
                                     steps: [.init(tool: "health_sleep", failed: false)], text: "…", newest: true,
                                     moves: ["Set a bedtime reminder", "Compare last week", "Show my best nights", "A fourth"])
        XCTAssertEqual(ChatLine.next(answer).map(\.act), [.send("Set a bedtime reminder"), .send("Compare last week"), .send("Show my best nights"), .page(.sleep)])
        let one = ChatLine.next(.init(text: "Yes.", newest: true, moves: ["Do it now"]))
        XCTAssertEqual(one.map(\.label), ["Do it now"], "nothing made up here goes beside its own")
    }

    func testAnOlderAnswersOffersAreOver() {
        XCTAssertEqual(ChatLine.next(.init(text: "…", moves: ["Do it now"])), [])
    }
}
