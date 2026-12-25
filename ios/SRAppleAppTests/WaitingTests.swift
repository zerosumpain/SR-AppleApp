import XCTest
@testable import SRAppleApp

/// Waiting on you: what is read off the wire, what the page and Home say about
/// it, and what is signed.
final class WaitingTests: XCTestCase {
    private func list(_ json: String) throws -> WaitingList { try JSONDecoder().decode(WaitingList.self, from: Data(json.utf8)) }

    private func item(_ id: String, _ part: WaitingItem.Part, title: String? = nil, detail: String? = nil) -> WaitingItem {
        WaitingItem(id: id, kind: .build, part: part, title: title ?? id, detail: detail)
    }

    private func said(_ list: WaitingList?, answered: Set<String> = []) -> String { WaitingWords.sentence(list, answered: answered).spoken }

    // MARK: - The wire

    func testReadsWhatTheSiteSends() throws {
        let read = try list("""
        {"count": 2, "moreIdeas": 487, "missing": ["the workflow doctor"], "items": [
          {"id": "gate:job-1:confirm:c1", "kind": "approval", "part": "now", "title": "Send this email?", "detail": "robin@example.com · Saturday",
           "at": "2026-12-22T21:00:00Z", "rows": [], "answers": [], "thread": "t1",
           "gate": {"jobId": "job-1", "key": "confirm:c1", "kind": "confirm", "payload": {"type": "confirm", "confirmId": "c1", "prompt": "Send?",
             "card": {"title": "Send this email?", "rows": [{"label": "To", "value": "robin@example.com"}], "note": "It goes at once."}}}},
          {"id": "build:b1", "kind": "build", "part": "stopped", "title": "Heating alarm", "detail": "Which room?", "at": null, "version": "7",
           "rows": [{"label": "Its question", "value": "Which room?"}],
           "answers": [{"op": "answer", "label": "Answer and carry on", "text": "Your answer", "tone": "yes", "faceId": true}, {"op": "drop", "label": "Drop it", "tone": "no"}]}
        ]}
        """)
        XCTAssertEqual(read.count, 2)
        XCTAssertEqual(read.moreIdeas, 487)
        XCTAssertEqual(read.missing, ["the workflow doctor"])
        let gate = try XCTUnwrap(read.items[0].gate)
        let card = try XCTUnwrap((gate.payload.plain as? [String: Any]).flatMap(ApprovalGate.init))
        XCTAssertEqual(card.confirmId, "c1")
        XCTAssertEqual(card.rows, [.init(label: "To", value: "robin@example.com")])
        XCTAssertEqual(card.note, "It goes at once.")
        XCTAssertEqual(read.items[1].version, "7")
        XCTAssertEqual(read.items[1].answers.map(\.op), ["answer", "drop"])
        XCTAssertEqual(read.items[1].answers[0].faceId, true)
        XCTAssertTrue(read.items[0].opens)
    }

    /// A kind the site learns to ask later is drawn from its own words.
    func testANewKindStillReads() throws {
        let read = try list("""
        {"count": 1, "items": [{"id": "x:1", "kind": "parcel", "part": "stopped", "title": "Sign for a parcel", "answers": [{"op": "yes", "label": "Sign"}]}]}
        """)
        XCTAssertEqual(read.items[0].kind, .other)
        XCTAssertEqual(read.items[0].answers[0].label, "Sign")
        XCTAssertEqual(read.items[0].rows, [])
    }

    /// One it cannot read at all costs that one, not the list.
    func testOneBadItemIsLeftOut() throws {
        let read = try list(#"{"items": [{"id": 4}, {"id": "note:1", "kind": "note", "part": "later", "title": "A note", "note": "1"}]}"#)
        XCTAssertEqual(read.items.map(\.id), ["note:1"])
        XCTAssertEqual(read.count, 0)
    }

    func testTellsDealtWithFromNotSaid() throws {
        func reply(_ json: String) throws -> WaitingReply { try JSONDecoder().decode(WaitingReply.self, from: Data(json.utf8)) }
        XCTAssertTrue(try reply(#"{"ok": true, "message": "Dropped.", "item": null}"#).gone)
        XCTAssertFalse(try reply(#"{"error": "That needs Face ID.", "reason": "no-proof"}"#).gone)
        let next = try reply(#"{"ok": true, "message": "Here is the plan.", "item": {"id": "idea:x", "kind": "idea", "part": "later", "title": "X"}}"#)
        XCTAssertFalse(next.gone)
        XCTAssertEqual(next.item?.id, "idea:x")
    }

    /// The same two lines as the site's own test (`waiting.server.test.ts`).
    func testSignsWhatTheSiteChecks() {
        XCTAssertEqual(WaitingAnswer.subject(item: "build:b1", op: "build", version: "7", fingerprint: nil), "build:b1/build/7/-")
        let print = "2998bd1f487a49a2f40742f1515c08889f72aa0abb08b099bc903f609e015760"
        let subject = WaitingAnswer.subject(item: "build:b1", op: "answer", version: "7", fingerprint: print)
        XCTAssertEqual(subject, "build:b1/answer/7/\(print)")
        // Face ID signs plain words only: every part of this has to be one.
        XCTAssertNotNil(PresenceStatement.text(action: "waiting", subject: subject, at: 1))
        XCTAssertNotNil(PresenceStatement.text(action: "waiting", subject: WaitingAnswer.subject(item: "idea:weekly-digest", op: "accept", version: "2:2026-12-22T09:00:00.000Z", fingerprint: nil), at: 1))
    }

    // MARK: - The words

    func testTheSentenceSaysWhatIsHeldUp() {
        let now = item("a", .now), stopped = item("b", .stopped), idea = item("c", .later)
        XCTAssertEqual(said(nil), "Finding what needs you…")
        XCTAssertEqual(WaitingWords.sentence(nil, failed: true).spoken, "I couldn’t look just now.")
        XCTAssertEqual(WaitingWords.sentence(.init(count: 0, items: [idea]), failed: true).spoken, "Nothing is waiting on you that I can see.")
        XCTAssertEqual(WaitingWords.sentence(.init(count: 1, items: [now]), failed: true).spoken, "jkai is waiting on one answer.")
        XCTAssertEqual(said(.init(count: 1, items: [now])), "jkai is waiting on one answer.")
        XCTAssertEqual(said(.init(count: 3, items: [now, stopped, item("d", .stopped)])), "jkai is waiting on one answer, and 2 things have stopped.")
        XCTAssertEqual(said(.init(count: 1, items: [stopped, idea])), "One thing has stopped until you look.")
        XCTAssertEqual(said(.init(count: 0, items: [idea], moreIdeas: 9)), "Nothing is waiting on you. There’s plenty for when you like.")
        XCTAssertEqual(said(.init(count: 0, items: [])), "Nothing is waiting on you.")
    }

    /// What he has just answered is still on the page, and no longer waiting.
    func testAnsweredThingsStopCounting() {
        let list = WaitingList(count: 2, items: [item("a", .now), item("b", .stopped)])
        XCTAssertEqual(said(list, answered: ["a"]), "One thing has stopped until you look.")
        XCTAssertEqual(WaitingWords.summary(list, answered: ["a"])?.title, "b")
        XCTAssertNil(WaitingWords.summary(list, answered: ["a", "b"]))
    }

    func testNeverSaysNothingWhenItCouldNotLook() {
        XCTAssertEqual(said(.init(count: 0, items: [], missing: ["your builds"])), "Nothing is waiting on you that I can see.")
        XCTAssertNil(WaitingWords.missing([]))
        XCTAssertEqual(WaitingWords.missing(["your builds"]), "I couldn’t read your builds just now.")
        XCTAssertEqual(WaitingWords.missing(["your builds", "daydream", "the ideas"]), "I couldn’t read your builds, daydream or the ideas just now.")
    }

    func testOnlyWhatJkaiHoldsForOpensByItself() {
        XCTAssertEqual(WaitingWords.firstOpen(.init(count: 2, items: [item("a", .now), item("b", .stopped)])), "a")
        XCTAssertNil(WaitingWords.firstOpen(.init(count: 1, items: [item("b", .stopped)])))
    }

    /// What goes together has a heading, a sentence and Home's row; it is never
    /// something held up.
    func testWhatGoesTogether() throws {
        let read = try list("""
        {"count": 0, "items": [
          {"id": "joined:n1", "kind": "joined", "part": "later", "title": "Your passport and Lisbon", "detail": "It runs out too soon.",
           "rows": [{"label": "Trip", "value": "Lisbon"}],
           "answers": [{"op": "do", "label": "Put it in my to-dos"}, {"op": "ask", "label": "Sort it with jkai", "ask": "Sort this out with me."}]},
          {"id": "idea:x", "kind": "idea", "part": "later", "title": "An idea"}
        ]}
        """)
        XCTAssertEqual(read.joined.map(\.id), ["joined:n1"])
        XCTAssertEqual(read.heldUp.items, [])
        XCTAssertNil(WaitingWords.summary(read))
        XCTAssertEqual(said(read), "Nothing is waiting on you. One thing worth seeing together.")
        XCTAssertEqual(said(read, answered: ["joined:n1"]), "Nothing is waiting on you. There’s plenty for when you like.")
        XCTAssertEqual(WaitingWords.firstOpen(read), "joined:n1")

        let both = WaitingList(count: 1, items: [item("b", .stopped)] + read.items)
        XCTAssertNil(WaitingWords.firstOpen(both), "something has stopped: that is his to open first")
        XCTAssertEqual(said(both), "One thing has stopped until you look. One thing worth seeing together.")
    }

    /// Always there, whatever is on the page.
    func testHomesWayIn() {
        let joined = [WaitingItem(id: "joined:a", kind: .joined, part: .later, title: "Passport and Lisbon")]
        let held = WaitingList(count: 1, items: [item("b", .stopped)])
        XCTAssertEqual(WaitingWords.door(held, joined: joined).detail, "Passport and Lisbon")
        XCTAssertEqual(WaitingWords.door(held, joined: joined).figure, "2")
        XCTAssertEqual(WaitingWords.door(held, joined: joined, answered: ["joined:a"]).detail, "b")
        XCTAssertEqual(WaitingWords.door(nil, joined: []).detail, "Everything for you to decide, in one list")
        XCTAssertNil(WaitingWords.door(nil, joined: []).figure)
    }

    func testHomeHearsOnlyAboutWhatIsHeldUp() {
        XCTAssertNil(WaitingWords.summary(nil))
        XCTAssertNil(WaitingWords.summary(.init(count: 0, items: [item("c", .later)])))
        let one = WaitingWords.summary(.init(count: 1, items: [item("a", .now, title: "Send this email?", detail: "To Robin")]))
        XCTAssertEqual(one, .init(title: "Send this email?", detail: "jkai is holding for your answer", holding: true, count: 1))
        XCTAssertNil(one?.figure)
        let stopped = WaitingWords.summary(.init(count: 1, items: [item("b", .stopped, title: "Heating alarm", detail: "Which room?")]))
        XCTAssertEqual(stopped, .init(title: "Heating alarm", detail: "Which room?", holding: false, count: 1))
        let three = WaitingWords.summary(.init(count: 3, items: [item("a", .now, title: "Send this email?"), item("b", .stopped), item("d", .stopped)]))
        XCTAssertEqual(three, .init(title: "3 things need you", detail: "Send this email?", holding: true, count: 3))
        XCTAssertEqual(three?.figure, "3")
    }

    /// So Home and More do not say it a second time.
    func testSaysWhenAWorkflowIsAmongThem() {
        let flow = WaitingItem(id: "flow:x", kind: .flow, part: .stopped, title: "Hourly jokes")
        XCTAssertEqual(WaitingWords.summary(.init(count: 1, items: [flow]))?.flows, true)
        XCTAssertEqual(WaitingWords.summary(.init(count: 1, items: [item("b", .stopped)]))?.flows, false)
        XCTAssertEqual(WaitingWords.summary(.init(count: 2, items: [flow, item("b", .stopped)]), answered: ["flow:x"])?.flows, false)
    }

    func testSaysHowLongItHasWaited() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func age(_ minutes: Double) -> String? { WaitingWords.age(now.addingTimeInterval(-minutes * 60), now: now) }
        XCTAssertNil(WaitingWords.age(nil, now: now))
        XCTAssertEqual(age(0.4), "Now")
        XCTAssertEqual(age(4), "4 min")
        XCTAssertEqual(age(130), "2 h")
        XCTAssertEqual(age(60 * 25), "1 day")
        XCTAssertEqual(age(60 * 24 * 3), "3 days")
    }

    // MARK: - While the page is open

    /// Answered, and gone from the site's list: it stays where it was until the
    /// page is left, so what happened to it can be read.
    func testAnAnsweredRowKeepsItsPlace() {
        let a = item("a", .now), b = item("b", .stopped), c = item("c", .stopped), d = item("d", .later)
        let old = WaitingList(count: 3, items: [a, b, c, d], moreIdeas: 5)
        let fresh = WaitingList(count: 2, items: [a, c, d, item("e", .later)], moreIdeas: 4)
        let kept = fresh.keeping(["b"], from: old)
        XCTAssertEqual(kept.items.map(\.id), ["a", "b", "c", "d", "e"])
        XCTAssertEqual(kept.moreIdeas, 4)
        // The first of all, and two in a row.
        XCTAssertEqual(WaitingList(count: 1, items: [c]).keeping(["a", "b"], from: old).items.map(\.id), ["a", "b", "c"])
        // Everything else the site has dropped is dropped.
        XCTAssertEqual(WaitingList(count: 1, items: [c]).keeping([], from: old).items.map(\.id), ["c"])
        XCTAssertEqual(fresh.keeping(["b"], from: nil), fresh)
    }

    func testCountsOnlyWhatIsHeldUp() {
        let all = WaitingList(count: 9, items: [item("a", .now), item("b", .stopped), item("d", .later)], moreIdeas: 5)
        XCTAssertEqual(all.heldUp.items.map(\.id), ["a", "b"])
        XCTAssertEqual(all.heldUp.count, 2)
        XCTAssertEqual(all.without(["b"]).count, 1)
        XCTAssertEqual(all.with(item("b", .stopped, title: "New words")).items.map(\.title), ["a", "New words", "d"])
    }

    // MARK: - One, open

    private func gate(_ kind: String, _ json: String) throws -> WaitingItem {
        try list(#"{"items": [{"id": "gate:j", "kind": "approval", "part": "now", "title": "Its own title", "detail": "Its own words", "gate": {"jobId": "j", "key": "\#(kind):1", "kind": "\#(kind)", "payload": \#(json)}}]}"#).items[0]
    }

    func testAStoppedTurnIsTheChatsOwnCard() throws {
        let approval = try gate("confirm", #"{"type": "confirm", "confirmId": "c1", "prompt": "Send it?"}"#)
        guard case .approval(let card)? = approval.card else { return XCTFail("not an approval") }
        XCTAssertEqual(card.confirmId, "c1")
        XCTAssertEqual(WaitingWords.title(approval, open: false), "Its own title")
        XCTAssertEqual(WaitingWords.title(approval, open: true), "jkai needs a yes or no")
        XCTAssertNil(approval.line(open: true))
        XCTAssertEqual(approval.line(open: false), "Its own words")

        let plan = try gate("plan", #"{"type": "plan", "planId": "p1", "plan": {"summary": "Tidy the shed", "steps": [{"title": "Look"}, {"title": "Tidy"}]}}"#)
        guard case .plan? = plan.card else { return XCTFail("not a plan") }
        XCTAssertEqual(WaitingWords.title(plan, open: true), "jkai has a plan")

        let question = try gate("clarify", #"{"type": "clarify", "clarifyId": "q1", "questions": [{"id": "a", "text": "Which room?"}, {"id": "b", "text": "When?"}]}"#)
        guard case .clarify? = question.card else { return XCTFail("not a question") }
        XCTAssertEqual(WaitingWords.title(question, open: true), "jkai has 2 questions")

        let key = try gate("secret_request", #"{"type": "secret_request", "requestId": "r1", "form": {"id": "r1", "jobId": "j", "requestId": "r1", "title": "Key for Tide tables", "fields": [{"name": "api_key", "label": "API key", "secret": true}]}}"#)
        guard case .key(let ask)? = key.card else { return XCTFail("not a key") }
        XCTAssertEqual(ask.subject, "j:r1")
        XCTAssertEqual(WaitingWords.title(key, open: true), "jkai needs a key")

        // A stop the app has no card for is still a row that goes somewhere.
        let older = try gate("secret_request", #"{"type": "secret_request", "requestId": "r1"}"#)
        XCTAssertNil(older.card)
        XCTAssertTrue(older.opens)
    }

    /// A dropped connection brings its own form. One this build cannot read
    /// leaves the page on the site.
    func testAConnectionBringsItsForm() throws {
        func dropped(_ form: String) throws -> WaitingItem {
            try list(#"{"items": [{"id": "link:apple-calendar", "kind": "connection", "part": "stopped", "title": "Apple Calendar needs signing in again", "rows": [], "answers": [], "link": {"label": "Do it on the website instead", "url": "https://example.com/admin/connections"}, "form": \#(form)}]}"#).items[0]
        }
        let mended = try dropped(#"{"id": "apple-calendar", "connection": "apple-calendar", "title": "New Apple Calendar password", "fields": [{"name": "password", "label": "App-specific password", "secret": true}]}"#)
        XCTAssertEqual(mended.form?.subject, "apple-calendar")
        XCTAssertEqual(mended.form?.isRequest, false)
        XCTAssertTrue(mended.opens)
        XCTAssertNil(mended.card, "nobody is holding for it")

        let unread = try dropped(#"{"id": "apple-calendar", "fields": "soon"}"#)
        XCTAssertNil(unread.form)
        XCTAssertEqual(unread.link?.label, "Do it on the website instead")
    }

    /// Opened, the line under the title goes when it is only the start of what
    /// is said in full underneath.
    func testAnOpenRowDoesNotSayItTwice() {
        func built(_ detail: String, _ value: String) -> WaitingItem {
            WaitingItem(id: "b", kind: .build, part: .stopped, title: "T", detail: detail, rows: [.init(label: "Its question", value: value)])
        }
        XCTAssertNil(built("Which room should…", "Which  room\nshould it be in?").line(open: true))
        XCTAssertEqual(built("Which room should…", "Which room should it be in?").line(open: false), "Which room should…")
        XCTAssertEqual(built("Stopped on Tuesday", "Which room?").line(open: true), "Stopped on Tuesday")
    }

    /// A form that is up, and "the one you tapped", go by this: not being able to
    /// read the list is not the same as its being gone from it.
    func testWhetherSomethingIsStillWaiting() {
        let all = WaitingList(count: 1, items: [item("a", .now)])
        XCTAssertEqual(all.holds("a"), true)
        XCTAssertEqual(all.holds("b"), false)
        let part = WaitingList(count: 1, items: [item("a", .now)], missing: ["jkai’s questions"])
        XCTAssertEqual(part.holds("a"), true)
        XCTAssertNil(part.holds("b"))
    }

    // MARK: - From an alert

    func testABuildsAlertFindsItsRow() {
        XCTAssertEqual(WaitingRef.build("/jkai/develop/3f0a-11")?.id, "build:3f0a-11")
        XCTAssertEqual(WaitingRef.build("https://example.com/jkai/develop/3f0a?tab=log")?.id, "build:3f0a")
        XCTAssertEqual(WaitingRef.build("/jkai/develop/3f0a-11", title: "Autopilot needs you")?.id, "build:3f0a-11")
        XCTAssertNil(WaitingRef.build("/jkai/develop/"))
        XCTAssertNil(WaitingRef.build("/jkai/chat/3f0a"))
        XCTAssertNil(WaitingRef.build(nil))
        // Nothing is waiting on a build that is live, or on a page beside them.
        XCTAssertNil(WaitingRef.build("/jkai/develop/3f0a-11", title: "Shipped"))
        for page in ["improvement", "backlog", "doctor"] { XCTAssertNil(WaitingRef.build("https://example.com/jkai/develop/\(page)"), page) }
    }

    /// The site's own name for a turn that has stopped, which is what the
    /// alert's ids are put together into.
    func testATurnWithNoThreadFindsItsRow() {
        XCTAssertEqual(WaitingRef.turn("job-1", "confirm:c1").id, "gate:job-1:confirm:c1")
        XCTAssertNil(WaitingRef.turn(nil, "secret:r-1").id, "the list, then, with nothing picked out")
    }

    // MARK: - Answering a stopped turn

    private func sent(_ ack: GateAck) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(ack)) as? NSDictionary)
    }

    func testAnAnswerReadsAsTheChatAlwaysSentIt() throws {
        XCTAssertEqual(try sent(.plan(id: "p1", decision: "approved", adjustment: nil)), ["type": "plan_ack", "planId": "p1", "decision": "approved"])
        XCTAssertEqual(try sent(.plan(id: "p1", decision: "adjusted", adjustment: "Smaller")),
                       ["type": "plan_ack", "planId": "p1", "decision": "adjusted", "adjustment": "Smaller"])
        XCTAssertEqual(try sent(.clarify(id: "q1", answers: ["a": "Blue"])), ["type": "clarify_ack", "clarifyId": "q1", "answers": ["a": "Blue"]])
        XCTAssertEqual(try sent(.confirm(id: "c1", approved: false, presence: nil)), ["type": "confirm_ack", "confirmId": "c1", "decision": "rejected"])
        XCTAssertEqual(try sent(.confirm(id: "c1", approved: true, presence: PresenceProof(at: 5, sig: "s"))),
                       ["type": "confirm_ack", "confirmId": "c1", "decision": "approved", "presence": ["at": 5, "sig": "s"]])
        XCTAssertEqual(GateAck.path(jobId: "job-1"), "api/workflows/orchestrator/chat?jobId=job-1")
        XCTAssertTrue(GateAck.confirm(id: "c", approved: true, presence: nil).isConfirm)
        XCTAssertFalse(GateAck.clarify(id: "c", answers: [:]).isConfirm)
    }
}
