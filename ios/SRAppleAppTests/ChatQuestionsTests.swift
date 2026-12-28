import Combine
import XCTest
@testable import SRAppleApp

/// A turn stopped at several questions, end to end: the real chat store and
/// site client, over a stand-in for the site that keeps one turn.
///
/// jkai's tools run side by side, so "put these three in my calendar" stops at
/// three approvals at once. Each has to be asked, one at a time, and once.
@MainActor
final class ChatQuestionsTests: XCTestCase {
    private let site = StandInSite.shared
    private var store: ChatStore!
    /// Every card that came up, in order.
    private var shown: [String] = []
    private var watching: [AnyCancellable] = []
    private var credential: String?
    /// A question's id is never used twice, and neither are these.
    private let run = UUID().uuidString

    private func id(_ name: String) -> String { "\(name)/\(run)" }

    override func setUp() async throws {
        try XCTSkipIf(SRDemo.isOn, "a demo answers for the site")
        site.reset()
        credential = SiteClient.shared.pretendPaired("a stand-in's token")
        SiteClient.shared.useLiveTransport([StandInSite.Wire.self])
        AIConsent.shared.allow()
        store = ChatStore(conversationId: StandInSite.thread)
        shown = []
        watching = [
            store.$approval.sink { [weak self] in self?.note($0?.confirmId) },
            store.$plan.sink { [weak self] in self?.note($0?.planId) },
            store.$clarify.sink { [weak self] in self?.note($0?.clarifyId) },
            store.$keyAsk.sink { [weak self] in self?.note($0?.requestId) },
        ]
    }

    override func tearDown() async throws {
        store?.stopPresence()
        store?.stop()
        store = nil
        watching = []
        SiteClient.shared.useLiveTransport([])
        SiteClient.shared.pretendPaired(credential)
        ActiveTurns().clear(StandInSite.thread)
        JkaiLive.shared.note(.off)
    }

    private func note(_ card: String?) {
        guard let card else { return }
        shown.append(String(card.prefix { $0 != "/" }))
    }

    /// The thread is opened, as its screen opens it.
    private func open(pressing card: String? = nil) async {
        store.pressed = card.map(id)
        await store.load()
        await store.rejoin()
    }

    private func until(_ what: String, line: UInt = #line, _ done: () -> Bool) async {
        let limit = Date().addingTimeInterval(10)
        while !done() {
            guard Date() < limit else { return XCTFail("still waiting for \(what): \(shown)", line: line) }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func up(_ name: String, line: UInt = #line) async {
        await until("\(name) to come up", line: line) { store.approval?.confirmId == id(name) }
    }

    /// No to the card that is up, which must be this one. (A yes needs Face ID.)
    private func refuse(_ name: String, line: UInt = #line) async {
        await up(name, line: line)
        await store.answerApproval(false)
    }

    /// Nothing is left on screen, and the thread has the answer.
    private func finished(line: UInt = #line) async {
        let answer = site.turns == 1 ? "answer" : "answer-\(site.turns)"
        await until("the end of the turn", line: line) { !store.sending && store.messages.last?.id == answer }
        XCTAssertNil(store.approval, line: line)
        XCTAssertNil(store.message, line: line)
    }

    // MARK: -

    func testEveryQuestionIsAskedInTurn() async {
        for name in ["a", "b", "c"] { site.confirm(id(name)) }
        site.result("weather")
        await open()
        for name in ["a", "b", "c"] { await refuse(name) }
        await finished()
        XCTAssertEqual(shown, ["a", "b", "c"])
        XCTAssertEqual(site.answered, ["a", "b", "c"].map(id))
    }

    func testThePressedQuestionIsAskedFirst() async {
        for name in ["a", "b", "c"] { site.confirm(id(name)) }
        await open(pressing: "b")
        for name in ["b", "a", "c"] { await refuse(name) }
        await finished()
        XCTAssertEqual(shown, ["b", "a", "c"])
    }

    /// Approve pressed on the second one's notification with the first up, and
    /// the stream not yet past either of the others.
    func testAPressOnAnotherBringsItUpAndTheFirstIsAskedAfter() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.confirm(id("b"))
        site.confirm(id("c"))
        await store.bringUp(id("c"))
        for name in ["c", "a", "b"] { await refuse(name) }
        await finished()
        XCTAssertEqual(shown, ["a", "c", "a", "b"])
    }

    func testOneAnsweredFromTheLockScreenIsNotAskedAgain() async throws {
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("a")
        // One the stream is past, and one it has still to say.
        site.confirm(id("c"))
        for name in ["a", "c"] {
            let info: [AnyHashable: Any] = ["gate": "confirm", "jobId": StandInSite.job, "confirmId": id(name)]
            let answer = try XCTUnwrap(GateAnswer(action: AlertActions.reject, userInfo: info, text: nil))
            let delivery = await answer.send()
            XCTAssertEqual(delivery, .sent)
        }
        // The app comes back to the front.
        await store.rejoin()
        await refuse("b")
        await finished()
        XCTAssertEqual(shown, ["a", "b"])
    }

    func testOneAnsweredAtTheDeskMakesWayForTheNext() async {
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("a")
        XCTAssertTrue(site.answer(id("a")))
        await store.rejoin()
        await refuse("b")
        await finished()
        XCTAssertEqual(shown, ["a", "b"])
    }

    func testAnAnswerThatCameTooLateGoesOnToTheNext() async {
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("a")
        XCTAssertTrue(site.answer(id("a")))
        await store.answerApproval(false)
        await up("b")
        XCTAssertNotNil(store.message, "it says what became of the last answer")
        await store.answerApproval(false)
        await finished()
        XCTAssertEqual(site.answered, ["a", "b"].map(id))
    }

    func testAnAnswerAfterTheTurnEndedReadsTheThread() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        XCTAssertTrue(site.answer(id("a")))
        await store.answerApproval(false)
        await until("the thread") { store.messages.last?.id == "answer" }
        XCTAssertNil(store.approval)
        XCTAssertFalse(store.sending)
        XCTAssertNotNil(store.message)
    }

    /// One asked while another is up is left to the stream, which brings what
    /// jkai wrote before it as well. The server's list has only the question.
    func testWhatIsAskedSinceComesWithWhatWasSaidBeforeIt() async {
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("a")
        site.say("One more thing.")
        site.confirm(id("c"))
        await store.answerApproval(false)
        await refuse("b")
        await up("c")
        XCTAssertTrue(store.messages.contains { $0.content.contains("One more thing.") })
        await store.answerApproval(false)
        await finished()
        XCTAssertEqual(shown, ["a", "b", "c"])
    }

    /// A plan, a question and a key are answered on their own cards.
    func testEveryKindOfCardTakesItsTurn() async {
        site.ask(["type": "plan", "planId": id("p"), "plan": ["summary": "Three steps", "steps": [["id": "1", "title": "Look"]]]])
        site.ask(["type": "clarify", "clarifyId": id("q"), "questions": [["id": "which", "text": "Which day?"]]])
        site.ask(["type": "secret_request", "requestId": id("k"), "form": [
            "id": id("k"), "title": "A key for the map", "jobId": StandInSite.job, "requestId": id("k"),
            "fields": [["name": "key", "label": "Key", "secret": true] as [String: Any]],
        ] as [String: Any]])
        await open()
        await until("the plan") { store.plan != nil }
        await store.answerPlan("approved", adjustment: nil)
        await until("the question") { store.clarify != nil }
        XCTAssertNil(store.plan)
        await store.answerClarify(["which": "Friday"])
        await until("the key") { store.keyAsk != nil }
        await store.rejectKey()
        await finished()
        XCTAssertEqual(shown, ["p", "q", "k"])
        XCTAssertNil(store.keyAsk)
    }

    /// A member is told of no question by the server: only the stream says,
    /// from the first frame, with another tool still at work behind them.
    func testAReplayKeepsEveryQuestionItMet() async {
        site.tells = .nothing
        for name in ["a", "b", "c"] { site.confirm(id(name)) }
        XCTAssertTrue(site.answer(id("b")))
        site.result("weather")
        await open()
        for name in ["a", "c"] { await refuse(name) }
        await finished()
        XCTAssertEqual(shown, ["a", "c"])
    }

    /// The site before it listed them all: the latest is asked, as it was.
    func testAnOlderSiteStillGetsItsAnswer() async {
        site.tells = .latest
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("b")
        XCTAssertTrue(site.answer(id("a")))
        await store.answerApproval(false)
        await finished()
        XCTAssertEqual(shown, ["b"])
    }

    /// With the stream kept open at a card (`features.presence`), an answer
    /// given at the desk arrives on it.
    func testAStreamHeldAtACardGoesOnToTheNext() async {
        site.presence = true
        for name in ["a", "b"] { site.confirm(id(name)) }
        store.startPresence()
        await open()
        await up("a")
        XCTAssertTrue(site.answer(id("a")))
        await refuse("b")
        await finished()
        XCTAssertEqual(shown, ["a", "b"])
    }

    func testAPressOnAnotherWithTheStreamHeld() async {
        site.presence = true
        for name in ["a", "b"] { site.confirm(id(name)) }
        store.startPresence()
        await open()
        await up("a")
        await store.bringUp(id("b"))
        for name in ["b", "a"] { await refuse(name) }
        await finished()
        XCTAssertEqual(shown, ["a", "b", "a"])
    }

    // MARK: Answered at the desk

    /// One asked while another was up, and answered at the desk before it.
    func testOneAskedAndAnsweredBehindTheCardIsNeverShown() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.confirm(id("b"))
        XCTAssertTrue(site.answer(id("b")))
        await refuse("a")
        await finished()
        XCTAssertEqual(shown, ["a"])
    }

    /// Two of three answered at the desk, one of them not yet said here.
    func testOnlyTheOneStillOpenIsAsked() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        for name in ["b", "c"] { site.confirm(id(name)) }
        for name in ["a", "b"] { XCTAssertTrue(site.answer(id(name))) }
        await store.rejoin()
        await refuse("c")
        await finished()
        XCTAssertEqual(shown, ["a", "c"])
    }

    /// Another tab, or a pocket, in the middle of a turn: a question is asked
    /// and answered at the desk, the turn ends, and the thread is opened again.
    func testOneAskedAndAnsweredWhileThePhoneWasAwayIsNeverShown() async {
        site.busy = true
        site.confirm(id("a"))
        await open()
        await refuse("a")
        await until("the turn to go on") { store.sending }
        store.stop()
        store.stopPresence()
        site.confirm(id("b"))
        XCTAssertTrue(site.answer(id("b")))
        site.finish()
        store.resume()
        store.startPresence()
        await open()
        await finished()
        XCTAssertEqual(shown, ["a"])
    }

    /// On a slow line the answer can be a good way behind the question. The
    /// card is up by then, and the server is asked.
    func testAnAnswerThatIsSlowToFollowTakesTheCardDown() async {
        site.busy = true
        site.confirm(id("a"))
        await open()
        await refuse("a")
        site.confirm(id("b"))
        site.streamsTo = site.length
        XCTAssertTrue(site.answer(id("b")))
        await until("b to come and go") { shown.last == "b" && store.approval == nil }
        site.finish()
        site.streamsTo = .max
        await finished()
        XCTAssertEqual(shown, ["a", "b"])
    }

    /// No to a key that was given at the desk, with another question open.
    func testAKeyTurnedDownTooLateGoesOnToTheNext() async {
        site.key(id("k"))
        site.confirm(id("b"))
        await open()
        await until("the key") { store.keyAsk?.requestId == id("k") }
        XCTAssertTrue(site.answer(id("k")))
        await store.rejectKey()
        XCTAssertNil(store.keyAsk)
        XCTAssertNotNil(store.message)
        await refuse("b")
        await finished()
        XCTAssertEqual(shown, ["k", "b"])
    }

    // MARK: What the server said is no longer so

    /// Asked with nothing open; by the time the answer is in, there is.
    func testALateReplyDoesNotTakeDownANewerCard() async {
        site.busy = true
        site.confirm(id("a"))
        await open()
        await up("a")
        XCTAssertTrue(site.answer(id("a")))
        site.late = [2.5]
        async let slow: Void = store.rejoin()
        await until("the slow one to be asked") { site.late.isEmpty }
        await store.rejoin()
        site.confirm(id("b"))
        await up("b")
        await slow
        XCTAssertEqual(store.approval?.confirmId, id("b"))
        await refuse("b")
        site.finish()
        await finished()
        XCTAssertEqual(shown, ["a", "b"])
    }

    /// Asked with a card up; by the time the answer is in, the turn is over.
    func testALateReplyDoesNotBringATurnBack() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.late = [1]
        async let slow: Void = store.rejoin()
        await until("the slow one to be asked") { site.late.isEmpty }
        XCTAssertTrue(site.answer(id("a")))
        await store.serverTurnEnded(jobId: StandInSite.job)
        await finished()
        await slow
        await finished()
        XCTAssertEqual(store.messages.map(\.id), ["question", "answer"])
        XCTAssertEqual(shown, ["a"])
    }

    /// App Store guideline 5.1.2(i): no yes, no message.
    func testNothingIsSentWithoutAYesToOutsideAI() async {
        let before = site.turns
        AIConsent.shared.withdraw()
        await store.send("Never mind")
        XCTAssertEqual(store.message, AIConsent.refusal)
        XCTAssertTrue(store.messages.isEmpty)
        XCTAssertEqual(site.turns, before)
    }

    /// The same, and a message of one's own has gone meanwhile: the question
    /// was the turn before's.
    func testALateReplyDoesNotPutAnOldCardOverANewTurn() async {
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("a")
        site.late = [0.3]
        site.takes = 1
        async let press: Void = store.bringUp(id("b"))
        await until("the site to be asked") { site.late.isEmpty }
        await store.send("Never mind")
        await press
        await until("the next turn to start") { site.turns == 2 && store.messages.last?.content == "Right then." }
        XCTAssertNil(store.approval)
        site.finish()
        await finished()
        XCTAssertEqual(shown, ["a"])
    }

    /// The stream being held at a card is the turn before's, and so is what it
    /// says when a new message takes its place.
    func testAMessageSentWithTheStreamHeldAtACard() async {
        site.presence = true
        site.confirm(id("a"))
        store.startPresence()
        await open()
        await up("a")
        site.takes = 1
        await store.send("Never mind")
        await until("the next turn to start") { site.turns == 2 && store.messages.last?.content == "Right then." }
        XCTAssertNil(store.message)
        XCTAssertTrue(store.sending)
        site.finish()
        await finished()
        XCTAssertEqual(shown, ["a"])
    }

    /// The app comes back to the front while a message is still on its way.
    func testComingBackWhileAMessageGoesLeavesTheOldTurnAlone() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.takes = 1
        async let sent: Void = store.send("Never mind")
        await until("the message to be on its way") { store.sending }
        store.resume()
        await store.rejoin()
        await sent
        await until("the next turn to start") { site.turns == 2 && store.messages.last?.content == "Right then." }
        XCTAssertNil(store.message)
        XCTAssertEqual(store.messages.map(\.content), ["Put these in my calendar", "Right then.", "Never mind", "Right then."])
        site.finish()
        await finished()
        XCTAssertEqual(shown, ["a"])
    }

    /// A message from the desk ends the turn the phone is following. What the
    /// next one asks is asked here too.
    func testATurnThatEndsForTheDesksMessageGivesWayToIt() async {
        site.presence = true
        site.confirm(id("a"))
        store.startPresence()
        await open()
        await up("a")
        site.next()
        site.confirm(id("b"))
        await refuse("b")
        await finished()
        XCTAssertEqual(shown, ["a", "b"])
    }

    /// The desk goes on with the thread before the phone has read back what
    /// the last turn saved.
    func testAnAnswerStaysOnScreenWhileTheNextTurnRuns() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.unread = true
        await refuse("a")
        await until("the turn to end") { !store.sending && store.message != nil }
        site.next()
        await store.rejoin()
        await until("the next turn") { store.messages.last?.content == "Right then." }
        XCTAssertEqual(store.messages.map(\.content), ["Put these in my calendar", "Right then.", "All done.", "Right then."])
        site.unread = false
        site.finish()
        await finished()
        XCTAssertEqual(store.messages.map(\.id), ["question", "answer", "question-2", "answer-2"])
    }

    /// The server lets the turn go with a question still to come up.
    func testNoCardGoesUpForATurnThatIsGone() async {
        site.tells = .nothing
        site.vanishes = true
        site.confirm(id("a"))
        await open()
        await until("the turn to be let go") { !store.sending }
        try? await Task.sleep(for: .seconds(GateHold.settle + 0.3))
        XCTAssertEqual(shown, [])
        XCTAssertEqual(store.messages.last?.content, "Right then.")

        // Found again, and what it had said is not said twice.
        site.vanishes = false
        await store.rejoin()
        await up("a")
        XCTAssertEqual(store.messages.map(\.content), ["Put these in my calendar", "Right then."])
    }

    // MARK: A turn that fails, is stopped, or is lost

    private var page: [String] { store.messages.map(\.content) }

    /// The thread is opened on a turn at work.
    private func openAtWork(line: UInt = #line) async {
        site.busy = true
        await open()
        await until("its words", line: line) { page.last == "Right then." }
    }

    /// The site saves nothing of a turn that failed. What it had said, and why
    /// it stopped, stay on the page though the channel says that it is over.
    func testAFailedTurnKeepsItsWordsAndTheReason() async {
        // An older turn of the phone's own, which the desk has since replaced.
        ActiveTurns().record("an-older-job", for: StandInSite.thread)
        await openAtWork()
        site.fail("The model stopped answering.")
        await until("the reason") { store.message != nil }
        await store.serverTurnEnded(jobId: StandInSite.job)
        await store.rejoin()
        XCTAssertEqual(store.message, "The model stopped answering.")
        XCTAssertEqual(page, ["Put these in my calendar", "Right then."])
        XCTAssertFalse(store.sending)
    }

    /// The site's record of the turn is behind, and says that it still runs.
    func testAFailedTurnKeepsItsWordsWhilstTheRecordIsBehind() async {
        await openAtWork()
        site.elsewhere = true
        site.fail("The model stopped answering.")
        await until("the reason") { store.message != nil }
        await store.rejoin()
        site.elsewhere = false
        await store.rejoin()
        XCTAssertEqual(store.message, "The model stopped answering.")
        XCTAssertEqual(page, ["Put these in my calendar", "Right then."])
    }

    /// A deploy: the turn goes on in the server on its way out, and the one
    /// taking its place has no stream for it.
    func testATurnStillAtWorkOnTheOtherServerIsWaitedFor() async {
        site.busy = true
        site.elsewhere = true
        site.vanishes = true
        ActiveTurns().record(StandInSite.job, for: StandInSite.thread)
        await store.load()
        await store.send("And another thing")
        await until("the stream to be lost") { !store.sending && store.elsewhere != nil }
        XCTAssertEqual(page, ["Put these in my calendar", "And another thing", "Right then."])
        site.vanishes = false
        site.elsewhere = false
        site.finish()
        await store.rejoin()
        XCTAssertNil(store.elsewhere)
        XCTAssertEqual(page.suffix(2), ["And another thing", "All done."])
    }

    func testAFailedTurnThatHadSaidNothingLeavesNoRow() async {
        site.say(nothing: true)
        await open()
        XCTAssertTrue(store.sending)
        site.fail("The model stopped answering.")
        await until("the reason") { store.message != nil }
        XCTAssertEqual(page, ["Put these in my calendar"])
    }

    func testTheNextTurnIsFollowedAfterStop() async {
        await openAtWork()
        await store.cancel()
        XCTAssertEqual(store.message, "Stopped.")
        site.next()
        await store.rejoin()
        XCTAssertTrue(store.sending)
        site.finish()
        await finished()
    }

    /// Replaced from the desk so long ago that the site has let the job go.
    func testATurnTheSiteHasForgottenGivesWayToTheNext() async {
        await openAtWork()
        store.stop()
        site.forgets = true
        site.next(saying: "Looking.")
        store.resume()
        await until("the next turn") { page.last == "Looking." }
        XCTAssertEqual(page, ["Put these in my calendar", "And another thing", "Looking."])
        site.finish()
        await finished()
    }

    /// The phone's own turn finished whilst it was away, and the desk's next
    /// one is stopped at a question. The channel said so too soon.
    func testTheNextTurnIsFollowedAfterOneThatFinishedMeanwhile() async {
        await openAtWork()
        store.stop()
        site.finish()
        site.next(saying: "Looking.")
        site.confirm(id("a"))
        store.resume()
        await up("a")
        XCTAssertEqual(page, ["Put these in my calendar", "All done.", "And another thing", "Looking."])
        await refuse("a")
        site.finish()
        await finished()
    }

    /// It was replaced from the desk, and that turn is over too, before the
    /// phone is back. The thread says so, and not the words for it.
    func testAThreadThatWentOnWithoutThePhoneIsReadAgain() async {
        await openAtWork()
        store.stop()
        site.next()
        site.finish()
        store.resume()
        await finished()
        XCTAssertEqual(page, ["Put these in my calendar", "And another thing", "All done."])
    }

    /// Asked whilst it ran; it is over before the answer is in.
    func testALateReplyDoesNotPlayATurnThatIsOverAgain() async {
        site.busy = true
        await store.load()
        site.late = [1]
        async let slow: Void = store.rejoin()
        await until("the site to be asked") { site.late.isEmpty }
        site.finish()
        await store.serverTurnEnded(jobId: StandInSite.job)
        XCTAssertEqual(page, ["Put these in my calendar", "All done."])
        await slow
        XCTAssertFalse(store.sending)
        XCTAssertEqual(page, ["Put these in my calendar", "All done."])
    }

    // MARK: The thread read again

    /// A turn is joined whilst the thread is on its way. Its words go into a
    /// bubble the thread knows nothing of.
    func testATurnJoinedWhilstTheThreadIsReadIsSeen() async {
        site.busy = true
        await store.load()
        site.slow = [1]
        async let read: Void = store.load()
        await until("the thread to be asked for") { site.slow.isEmpty }
        await store.rejoin()
        await until("its words") { page.last == "Right then." }
        await read
        XCTAssertEqual(page, ["Put these in my calendar", "Right then."])
        site.say("Nearly there.")
        await until("the rest of them") { page.last == "Right then.Nearly there." }
    }

    /// A message sent whilst the thread is on its way stays, and only once.
    func testAMessageSentWhilstTheThreadIsReadStays() async {
        site.slow = [1]
        async let read: Void = store.load()
        await until("the thread to be asked for") { site.slow.isEmpty }
        await store.send("And another thing")
        await read
        await until("the answer to start") { page.last == "Right then." }
        XCTAssertEqual(page.filter { $0 == "And another thing" }.count, 1)
        site.finish()
        await finished()
    }

    /// What jkai said before it asked is saved only once the turn is over.
    func testWhatWasSaidBeforeACardStaysWhenTheThreadIsReadAgain() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        await store.load()
        XCTAssertEqual(page, ["Put these in my calendar", "Right then."])
        await refuse("a")
        await finished()
        XCTAssertEqual(page, ["Put these in my calendar", "All done."])
    }

    /// At a card, the reader looks at another page, something else is asked at
    /// the desk, and the reader comes back.
    func testTheWordsOfAReplacedTurnAreNotPutUnderTheNextQuestion() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        store.stop()
        site.next(saying: "Looking.")
        await open()
        await until("the desk's turn") { page.last == "Looking." }
        XCTAssertEqual(page, ["Put these in my calendar", "And another thing", "Looking."])
        XCTAssertNil(store.approval)
        site.finish()
        await finished()
    }

    /// The same turn as before, which had not said a word when the desk's took
    /// its place: the words before a card are the desk's, and stay.
    func testTheWordsOfTheTurnThatTookOverStay() async {
        site.say(nothing: true)
        await open()
        site.next(saying: "Looking.")
        site.confirm(id("a"))
        await up("a")
        await open()
        XCTAssertEqual(page, ["Put these in my calendar", "And another thing", "Looking."])
        await refuse("a")
        await finished()
    }

    /// A page asked for before a message went, and made after its answer was
    /// in, has both. They are not said twice.
    func testAPageMadeLateDoesNotSayItAllTwice() async {
        site.finish()
        await open()
        site.tardy = [1.5]
        async let read: Void = store.load()
        await until("the thread to be asked for") { site.tardy.isEmpty }
        await store.send("And another thing")
        site.finish()
        await read
        await finished()
        XCTAssertEqual(page, ["Put these in my calendar", "All done.", "And another thing", "All done."])
    }

    /// Earlier turns are on their way as the thread is asked for again.
    func testEarlierTurnsStayWhenTheThreadIsAskedForMeanwhile() async {
        site.finish()
        site.older = true
        await open()
        XCTAssertTrue(store.hasOlder)
        site.slow = [0.5]
        async let older: Void = store.loadOlder()
        await until("them to be asked for") { site.slow.isEmpty }
        await store.reloadFromServer()
        await older
        try? await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(page, ["Long ago", "Put these in my calendar", "All done."])
    }

    /// Opened with no signal, and then there is some.
    func testAThreadThatCouldNotBeReadIsReadOnceItCan() async {
        site.finish()
        site.offline = true
        await open()
        XCTAssertNotNil(store.message)
        site.offline = false
        await store.rejoin()
        XCTAssertEqual(page, ["Put these in my calendar", "All done."])
        XCTAssertNil(store.message)
    }

    // MARK: A message that does not go

    /// Nothing has changed for the turn it was sent over, so its card is back,
    /// and the message still says that it was not sent.
    func testAMessageThatDoesNotGoPutsTheCardBack() async {
        for name in ["a", "b"] { site.confirm(id(name)) }
        await open()
        await up("a")
        site.offline = true
        await store.send("Never mind")
        XCTAssertEqual(store.approval?.confirmId, id("a"))
        XCTAssertNotNil(store.failedSend)
        XCTAssertNotNil(store.message)
        XCTAssertFalse(store.sending)
        XCTAssertEqual(page, ["Put these in my calendar", "Right then.", "Never mind"])

        // Back in range, and back in the app.
        site.offline = false
        await store.load()
        await store.rejoin()
        XCTAssertEqual(page, ["Put these in my calendar", "Right then.", "Never mind"])
        XCTAssertNotNil(store.failedSend)
        XCTAssertNotNil(store.message)

        // Both can still be answered, and the message can still be sent.
        await refuse("a")
        await refuse("b")
        await until("the turn to end") { !store.sending && page.contains("All done.") }
        XCTAssertEqual(site.answered, [id("a"), id("b")])
        XCTAssertNotNil(store.failedSend)
        await store.retryFailedSend()
        XCTAssertNil(store.failedSend)
        XCTAssertEqual(page.filter { $0 == "Never mind" }.count, 1)
        site.finish()
        await finished()
    }

    /// The message got there, and only the site's reply to it was lost.
    func testAMessageThatWentAfterAllIsNotShownTwice() async {
        site.finish()
        await open()
        site.deaf = true
        await store.send("And another thing")
        XCTAssertNotNil(store.failedSend)
        site.deaf = false
        await store.load()
        XCTAssertEqual(page.filter { $0 == "And another thing" }.count, 1)
        await store.rejoin()
        XCTAssertNil(store.failedSend)
        XCTAssertNil(store.message)
        await until("the answer to start") { page.last == "Right then." }
        XCTAssertEqual(page.filter { $0 == "And another thing" }.count, 1)
        site.finish()
        await finished()
    }

    /// The same, and it has been answered as well by the time the phone is back.
    func testAMessageAnsweredMeanwhileIsNotCalledUnsent() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.deaf = true
        await store.send("And another thing")
        XCTAssertNotNil(store.failedSend)
        site.deaf = false
        site.finish()
        await store.load()
        await store.rejoin()
        await until("the thread as it is") { page == ["Put these in my calendar", "And another thing", "All done."] }
        XCTAssertNil(store.failedSend)
        XCTAssertNil(store.message)
        XCTAssertNil(store.approval)
    }

    /// The thread was read whilst the message was on its way, and has it. Then
    /// the reply to it is lost.
    func testAMessageAlreadyOnThePageIsNotCalledUnsent() async {
        site.finish()
        await open()
        site.deaf = true
        site.tardy = [0.3]
        async let read: Void = store.load()
        await until("the thread to be asked for") { site.tardy.isEmpty }
        await store.send("And another thing")
        await read
        XCTAssertNotNil(store.failedSend)
        site.deaf = false
        site.finish()
        await store.load()
        XCTAssertNil(store.failedSend)
        XCTAssertNil(store.message)
        XCTAssertEqual(page, ["Put these in my calendar", "All done.", "And another thing", "All done."])
    }

    /// Opened with no signal, and what is asked every day does not go.
    /// Yesterday's is no proof that today's did.
    func testYesterdaysQuestionIsNotTakenForTodays() async {
        site.finish()
        site.age(days: 1)
        site.offline = true
        await open()
        await store.send("Put these in my calendar")
        XCTAssertNotNil(store.failedSend)
        site.offline = false
        await store.load()
        await store.rejoin()
        XCTAssertNotNil(store.failedSend)
        XCTAssertNotNil(store.message)
        XCTAssertEqual(page, ["Put these in my calendar", "All done.", "Put these in my calendar"])
    }

    /// Something else is asked at the desk. What never went from here still
    /// says so, below that answer, and can still be sent.
    func testAMessageTurnedAwayStillSaysSoWhenTheDeskAsks() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.refuses = "Two conversations are already working."
        await store.send("Never mind")
        site.refuses = nil
        site.next(saying: "Looking.")
        await store.rejoin()
        await until("the desk's turn") { page.contains("Looking.") }
        XCTAssertEqual(page, ["Put these in my calendar", "And another thing", "Looking.", "Never mind"])
        XCTAssertEqual(store.message, "Two conversations are already working.")
        site.finish()
        await until("the end of it") { !store.sending && page == ["Put these in my calendar", "And another thing", "All done.", "Never mind"] }
        XCTAssertEqual(store.message, "Two conversations are already working.")
        await store.retryFailedSend()
        XCTAssertNil(store.failedSend)
        XCTAssertEqual(site.turns, 3)
        site.finish()
        await finished()
    }

    /// Whether it was taken is not known, and coming back to the app joins the
    /// turn it was sent over. It is still not known.
    func testAMessageInDoubtStillSaysSoWhenTheOldTurnIsJoined() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.accepting = true
        site.slow = [1]
        async let send: Void = store.send("And another thing")
        await until("the thread to be asked for") { site.slow.isEmpty }
        await store.rejoin()
        await send
        await up("a")
        XCTAssertNotNil(store.failedSend)
        XCTAssertNotNil(store.message)
    }

    /// The same words as a message that did go are no proof of this one.
    func testTheSameWordsAgainAreNotTakenForTheOnesThatWent() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.refuses = "Two conversations are already working."
        await store.send("Put these in my calendar")
        await store.load()
        XCTAssertNotNil(store.failedSend)
        XCTAssertEqual(store.message, "Two conversations are already working.")
        XCTAssertEqual(page, ["Put these in my calendar", "Right then.", "Put these in my calendar"])
    }

    /// The site is a long time accepting it, and starts on it as the phone
    /// gives up. The old card does not go back over the new turn.
    func testACardIsNotPutBackOverTheTurnThatDidStart() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.accepting = true
        site.slow = [1]
        async let send: Void = store.send("And another thing")
        await until("the thread to be asked for") { site.slow.isEmpty }
        site.next(saying: "Looking.")
        await store.rejoin()
        await send
        await until("the new turn") { page.last == "Looking." }
        XCTAssertNil(store.approval)
        XCTAssertNil(store.message)
        XCTAssertTrue(store.sending)
        site.finish()
        await finished()
    }

    /// The site turns the message away, which it does before it stops anything.
    func testAMessageTurnedAwayPutsTheCardBack() async {
        site.confirm(id("a"))
        await open()
        await up("a")
        site.refuses = "Two conversations are already working."
        await store.send("Never mind")
        XCTAssertEqual(store.approval?.confirmId, id("a"))
        XCTAssertEqual(store.message, "Two conversations are already working.")
        XCTAssertNotNil(store.failedSend)
        XCTAssertEqual(page, ["Put these in my calendar", "Right then.", "Never mind"])
        // Something else instead: the first was never sent.
        site.refuses = nil
        await store.send("Leave it, then")
        XCTAssertFalse(page.contains("Never mind"))
        site.finish()
        await finished()
    }
}

/// strangeramblings.com, as far as one thread with one turn on it goes. What
/// it says is what SR-Jkai-Core says: a question stays open until its answer
/// has gone by on the stream, and nobody waiting for an answer is a 404. A
/// message sent, from here or at the desk, starts the next turn.
final class StandInSite: @unchecked Sendable {
    static let shared = StandInSite()
    static let thread = "stand-in-thread"
    static let job = "stand-in-job"

    /// What `/chat/active` says of the questions that are open.
    enum Tells { case every, latest, nothing }

    private let lock = NSRecursiveLock()
    private var frames: [[String: Any]] = []
    private var over = false
    private var _answered: [String] = []
    private var _tells = Tells.every
    private var _presence = false
    private var _busy = false
    private var _vanishes = false
    private var gone = false
    private var _late: [Double] = []
    private var _streamsTo = Int.max
    private var _turns = 1
    private var _takes = 0.0
    private var _unread = false
    private var failed = false
    private var _offline = false
    private var _slow: [Double] = []
    private var _forgets = false
    private var _refuses: String?
    private var _deaf = false
    private var _elsewhere = false
    private var _accepting = false
    private var _tardy: [Double] = []
    /// Turns that finished, for a phone that is still behind. Nothing is
    /// saved of one that was replaced.
    private var past: [String: [[String: Any]]] = [:]
    private var saved: Set<Int> = []
    /// When each was asked, as the site dates it.
    private var began: [Int: Date] = [:]
    private var _older = false

    private func locked<T>(_ work: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return work()
    }

    var answered: [String] { locked { _answered } }
    var tells: Tells { get { locked { _tells } } set { locked { _tells = newValue } } }
    var presence: Bool { get { locked { _presence } } set { locked { _presence = newValue } } }
    /// Another tool is at work: the turn does not end with the last answer.
    var busy: Bool { get { locked { _busy } } set { locked { _busy = newValue } } }
    /// The server loses the turn once it has said what there is.
    var vanishes: Bool {
        get { locked { _vanishes } }
        set { locked { _vanishes = newValue; gone = false } }
    }
    /// `/chat/active` says how things are now, and these many seconds late.
    var late: [Double] { get { locked { _late } } set { locked { _late = newValue } } }
    /// How much of the stream is getting through.
    var streamsTo: Int { get { locked { _streamsTo } } set { locked { _streamsTo = newValue } } }
    var length: Int { locked { frames.count } }
    /// How many turns there have been.
    var turns: Int { locked { _turns } }
    /// How long a message takes to be accepted.
    var takes: Double { get { locked { _takes } } set { locked { _takes = newValue } } }
    /// The thread cannot be read just now.
    var unread: Bool { get { locked { _unread } } set { locked { _unread = newValue } } }
    /// Nothing gets there.
    var offline: Bool { get { locked { _offline } } set { locked { _offline = newValue } } }
    /// The thread as it is now, and these many seconds late.
    var slow: [Double] { get { locked { _slow } } set { locked { _slow = newValue } } }
    /// A turn that is over is no longer known by its job.
    var forgets: Bool { get { locked { _forgets } } set { locked { _forgets = newValue } } }
    /// Messages get there, once, and the reply to them is lost.
    var deaf: Bool { get { locked { _deaf } } set { locked { _deaf = newValue } } }
    /// The turn is said to be at work in another server than this one.
    var elsewhere: Bool { get { locked { _elsewhere } } set { locked { _elsewhere = newValue } } }
    /// Messages are still being accepted, however often it is asked.
    var accepting: Bool { get { locked { _accepting } } set { locked { _accepting = newValue } } }
    /// The thread as it will be, these many seconds from now.
    var tardy: [Double] { get { locked { _tardy } } set { locked { _tardy = newValue } } }
    /// There are earlier messages than the thread sends at first.
    var older: Bool { get { locked { _older } } set { locked { _older = newValue } } }
    /// All that has been said so far was said that long ago.
    func age(days: Double) { locked { began = began.mapValues { $0.addingTimeInterval(-86_400 * days) } } }
    /// Messages are turned away, with this said.
    var refuses: String? { get { locked { _refuses } } set { locked { _refuses = newValue } } }

    func reset() {
        locked {
            frames = [["type": "status", "text": "Working on it"], ["type": "token", "delta": "Right then."]]
            over = false
            _answered = []
            _tells = .every
            _presence = false
            _busy = false
            _vanishes = false
            gone = false
            _late = []
            _streamsTo = .max
            _turns = 1
            _takes = 0
            _unread = false
            failed = false
            _offline = false
            _slow = []
            _forgets = false
            _refuses = nil
            _deaf = false
            _elsewhere = false
            _accepting = false
            _tardy = []
            past = [:]
            saved = []
            began = [1: Date()]
            _older = false
        }
    }

    private var job: String { _turns == 1 ? Self.job : "\(Self.job)-\(_turns)" }

    /// Another message, and another turn.
    func next(saying words: String = "Right then.") {
        locked {
            if over {
                past[job] = frames
                if !failed { saved.insert(_turns) }
            }
            _turns += 1
            began[_turns] = Date()
            frames = [["type": "status", "text": "Working on it"], ["type": "token", "delta": words]]
            over = false
            failed = false
        }
    }

    // MARK: What the turn does

    func ask(_ frame: [String: Any]) { locked { frames.append(frame) } }

    func confirm(_ id: String) {
        ask(["type": "confirm", "confirmId": id, "prompt": "Add it?", "card": ["title": "Add this to your calendar?"]])
    }

    func key(_ id: String) {
        ask(["type": "secret_request", "requestId": id, "form": [
            "id": id, "title": "A key for the map", "jobId": Self.job, "requestId": id,
            "fields": [["name": "key", "label": "Key", "secret": true] as [String: Any]],
        ] as [String: Any]])
    }

    func say(_ text: String) { ask(["type": "token", "delta": text]) }

    /// It has not said a word yet.
    func say(nothing: Bool) { locked { frames.removeAll { $0["type"] as? String == "token" } } }

    /// Another tool, finishing beside whatever is being asked.
    func result(_ tool: String) { ask(["type": "tool_result", "tool": tool, "status": "ok"]) }

    private static let kinds = [
        "plan": ("planId", "plan_ack"), "confirm": ("confirmId", "confirm_ack"),
        "clarify": ("clarifyId", "clarify_ack"), "secret_request": ("requestId", "secret_ack"),
    ]

    private func card(_ frame: [String: Any]) -> String? {
        (frame["type"] as? String).flatMap { Self.kinds[$0] }.flatMap { frame[$0.0] as? String }
    }

    private var open: [(seq: Int, frame: [String: Any])] {
        frames.enumerated().compactMap { seq, frame in
            guard !over, let id = card(frame), !_answered.contains(id) else { return nil }
            return (seq, frame)
        }
    }

    /// Answer one, from anywhere. False when nobody was waiting for it.
    @discardableResult
    func answer(_ id: String) -> Bool {
        locked {
            guard let asked = open.first(where: { card($0.frame) == id })?.frame,
                  let kind = (asked["type"] as? String).flatMap({ Self.kinds[$0] }) else { return false }
            _answered.append(id)
            frames.append(["type": kind.1, kind.0: id])
            result("calendar_add")
            if open.isEmpty, !_busy { finish() }
            return true
        }
    }

    func finish() {
        locked {
            say("All done.")
            frames.append(["type": "done", "result": ["message": "All done."]])
            over = true
        }
    }

    /// It stops short, and nothing of it is saved.
    func fail(_ why: String) {
        locked {
            frames.append(["type": "error", "message": why])
            over = true
            failed = true
        }
    }

    // MARK: What the site says

    /// How long it is before this is looked at.
    fileprivate func wait(_ request: URLRequest) -> Double {
        locked { request.url?.path.hasSuffix("/messages") == true && !_tardy.isEmpty ? _tardy.removeFirst() : 0 }
    }

    /// How late the answer to this is.
    fileprivate func delay(_ request: URLRequest) -> Double {
        locked {
            if request.httpMethod == "POST", request.url?.path.hasSuffix("/chat") == true { return _takes }
            if request.url?.path.hasSuffix("/messages") == true, !_slow.isEmpty { return _slow.removeFirst() }
            return request.url?.path.hasSuffix("/chat/active") == true && !_late.isEmpty ? _late.removeFirst() : 0
        }
    }

    fileprivate func reply(_ request: URLRequest, body: Data?) -> (status: Int, type: String, body: Data) {
        locked {
            let sent = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            switch (request.httpMethod ?? "GET", request.url?.path ?? "") {
            case ("GET", "/api/workflows/orchestrator/chat/active"):
                return json(active)
            case ("GET", "/api/workflows/orchestrator/chat/stream") where asked(request) != job:
                if let old = past[asked(request)] { return stream(old, to: request) }
                let why = _forgets ? "job not found" : "Superseded by new request"
                return (200, "text/event-stream", Data("data: {\"type\":\"error\",\"message\":\"\(why)\"}\n\n".utf8))
            case ("GET", "/api/workflows/orchestrator/chat/stream"):
                gone = _vanishes
                return stream(frames, to: request, lost: gone)
            case ("PATCH", "/api/workflows/orchestrator/chat"):
                let id = ["planId", "confirmId", "clarifyId", "requestId"].compactMap { sent[$0] as? String }.first ?? ""
                return answer(id) ? json(["ok": true]) : json(["error": "no waiter registered for that key"], 404)
            case ("POST", "/api/native/keys"):
                let id = sent["requestId"] as? String ?? ""
                return answer(id) ? json(["text": "Turned down."]) : json(["error": "Nobody is waiting for that."], 404)
            case ("POST", "/api/workflows/orchestrator/chat"):
                if let _refuses { return json(["error": _refuses], 429) }
                if _accepting { return json(["error": "Still accepting it.", "pending": true], 409) }
                if _deaf {
                    if _turns == 1 { next() }
                    return json(["error": "Bad gateway"], 502)
                }
                next()
                return json(["jobId": job])
            case ("GET", "/api/native/chat/conversations/\(Self.thread)/messages") where !_unread:
                let earlier = request.url?.query?.contains("before=") == true
                var page: [String: Any] = ["conversation": ["id": Self.thread, "title": "Calendar"], "hasOlder": _older && !earlier,
                                           "messages": earlier ? [row("long-ago", "user", "Long ago", .distantPast)] : messages]
                if _older, !earlier { page["cursor"] = ["before": "2026-01-01T00:00:00Z", "beforeId": "question"] }
                return json(page)
            case ("POST", "/api/workflows/orchestrator/chat/presence"):
                return json(["ok": true])
            default:
                return json(["error": "The stand-in has no such page."], 404)
            }
        }
    }

    private func asked(_ request: URLRequest) -> String {
        request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.first { $0.name == "jobId" }?.value ?? ""
    }

    private func stream(_ frames: [[String: Any]], to request: URLRequest, lost: Bool = false) -> (status: Int, type: String, body: Data) {
        let after = request.value(forHTTPHeaderField: "Last-Event-ID").flatMap(Int.init) ?? -1
        let text = frames.enumerated().filter { $0.offset > after && $0.offset < _streamsTo }.map { "id: \($0.offset)\ndata: \(Self.text($0.element))\n\n" }
        let end = lost ? "data: {\"type\":\"error\",\"message\":\"job not found\"}\n\n" : ""
        return (200, "text/event-stream", Data((": hello\n\n" + text.joined() + end).utf8))
    }

    private var active: [String: Any] {
        if _elsewhere {
            return [
                "jobId": NSNull(), "openGate": NSNull(), "features": ["presence": false, "events": false, "durable": true],
                "turn": ["jobId": job, "status": "running", "phase": "tool", "lastSeq": frames.count - 1,
                         "partialText": "", "held": false] as [String: Any],
            ]
        }
        let running = !over && !gone, waiting = open
        func gate(_ one: (seq: Int, frame: [String: Any])) -> [String: Any] {
            ["kind": one.frame["type"] ?? "", "id": "gate:\(card(one.frame) ?? "")", "payload": one.frame]
        }
        let spoken = frames.filter { $0["type"] as? String == "token" }.compactMap { $0["delta"] as? String }.joined(separator: " ")
        let latest: Any = _tells == .nothing ? NSNull() : waiting.last.map { gate($0) as Any } ?? NSNull()
        var out: [String: Any] = [
            "jobId": running ? job : NSNull(),
            "turn": ["jobId": job, "status": running ? (waiting.isEmpty ? "running" : "gated") : failed ? "error" : "done", "phase": "tool",
                     "lastSeq": frames.count - 1, "partialText": spoken, "held": running] as [String: Any],
            "openGate": latest,
            "features": ["presence": _presence, "events": false, "durable": true],
        ]
        if running, _tells == .every { out["openGates"] = waiting.map { gate($0).merging(["seq": $0.seq]) { $1 } } }
        return out
    }

    private func row(_ id: String, _ role: String, _ content: String, _ at: Date) -> [String: Any] {
        ["id": id, "role": role, "content": content, "createdAt": ISO8601DateFormatter().string(from: at), "toolSteps": [Any](), "attachments": [Any]()]
    }

    private var messages: [[String: Any]] {
        (1..._turns).flatMap { turn -> [[String: Any]] in
            let n = turn == 1 ? "" : "-\(turn)", at = began[turn] ?? Date()
            return [row("question" + n, "user", turn == 1 ? "Put these in my calendar" : "And another thing", at)]
                + (saved.contains(turn) || (turn == _turns && over && !failed) ? [row("answer" + n, "assistant", "All done.", at)] : [])
        }
    }

    private func json(_ object: [String: Any], _ status: Int = 200) -> (status: Int, type: String, body: Data) {
        (status, "application/json", Data(Self.text(object).utf8))
    }

    private static func text(_ object: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: object)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// The wire to it, under the app's own session.
    final class Wire: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            let wait = StandInSite.shared.wait(request)
            guard wait > 0 else { return answer() }
            DispatchQueue.global().asyncAfter(deadline: .now() + wait) { self.answer() }
        }

        private func answer() {
            guard !StandInSite.shared.offline else {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }
            let reply = StandInSite.shared.reply(request, body: Self.body(of: request))
            guard let url = request.url, let response = HTTPURLResponse(
                url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": reply.type]
            ) else { return }
            let send = { [self] in
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: reply.body)
                client?.urlProtocolDidFinishLoading(self)
            }
            let delay = StandInSite.shared.delay(request)
            if delay > 0 { DispatchQueue.global().asyncAfter(deadline: .now() + delay, execute: send) } else { send() }
        }

        override func stopLoading() {}

        /// A body reaches a `URLProtocol` as a stream.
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
}
