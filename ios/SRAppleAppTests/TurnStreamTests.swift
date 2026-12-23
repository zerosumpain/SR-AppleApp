import XCTest
@testable import SRAppleApp

/// A chat turn across a bad network: the send, the stream, the reconnect.
final class TurnStreamTests: XCTestCase {

    // MARK: - Drop and reconnect, without doubled text

    /// One frame as the server sends it: `id: <seq>` and a token.
    private struct Frame { let id: Int?; let type: String; let delta: String }

    private let turn: [Frame] = [
        Frame(id: nil, type: "connected", delta: ""),
        Frame(id: 0, type: "status", delta: ""),
        Frame(id: 1, type: "token", delta: "The "),
        Frame(id: 2, type: "token", delta: "flight "),
        Frame(id: 3, type: "token", delta: "leaves "),
        Frame(id: 4, type: "token", delta: "at "),
        Frame(id: 5, type: "token", delta: "09:40."),
        Frame(id: 6, type: "done", delta: ""),
    ]

    /// Feed frames through the resume point and build the bubble the way
    /// `ChatStore` does: tokens APPEND.
    private func play(_ frames: [Frame], into text: inout String, resume: inout TurnStreamResume) -> Bool {
        var done = false
        for frame in frames where resume.accept(frame.id) {
            if frame.type == "token" { text += frame.delta }
            if frame.type == "done" { done = true }
        }
        return done
    }

    func testADroppedStreamResumesWithoutDoublingTheText() {
        var resume = TurnStreamResume()
        var text = ""
        // The first connection dies after "flight ".
        XCTAssertFalse(play(Array(turn[0...3]), into: &text, resume: &resume))
        XCTAssertEqual(resume.lastEventId, 2)
        XCTAssertEqual(resume.next(after: .network), .reconnect(after: 1))
        // The reconnect sends Last-Event-ID: 2. A careless proxy or an older
        // server replays from the start anyway: the resume point drops it.
        let replay = [Frame(id: nil, type: "connected", delta: "")] + turn[1...]
        XCTAssertTrue(play(Array(replay), into: &text, resume: &resume))
        XCTAssertEqual(text, "The flight leaves at 09:40.")
    }

    func testTheServersOwnReplayFromTheResumePointIsTakenAsIs() {
        var resume = TurnStreamResume()
        var text = ""
        _ = play(Array(turn[0...2]), into: &text, resume: &resume)
        _ = resume.next(after: .closedEarly)
        // What the server does with `Last-Event-ID: 1`: seq 2 onwards.
        XCTAssertTrue(play([Frame(id: nil, type: "connected", delta: "")] + turn.filter { ($0.id ?? -1) >= 2 }, into: &text, resume: &resume))
        XCTAssertEqual(text, "The flight leaves at 09:40.")
    }

    func testFramesWithoutAnIdAreAlwaysHandled() {
        var resume = TurnStreamResume(lastEventId: 9)
        XCTAssertTrue(resume.accept(nil))
        XCTAssertFalse(resume.accept(9))
        XCTAssertFalse(resume.accept(3))
        XCTAssertTrue(resume.accept(10))
        XCTAssertEqual(resume.lastEventId, 10)
    }

    // MARK: - Backoff

    func testReconnectsBackOffThenWait() {
        var resume = TurnStreamResume()
        var waits: [TimeInterval] = []
        while case .reconnect(let wait) = resume.next(after: .network) { waits.append(wait) }
        XCTAssertEqual(waits, TurnStreamResume.backoff)
        XCTAssertEqual(waits.reduce(0, +), 60, "a minute: twenty seconds of airplane mode is well inside it")
        XCTAssertEqual(resume.next(after: .network), .wait)
        // The app comes back to the foreground: a fresh count.
        resume.restart()
        XCTAssertEqual(resume.next(after: .closedEarly), .reconnect(after: 1))
    }

    /// The server answered and then sent nothing — not even the heartbeat a
    /// running job sends every five seconds. Once is a hiccup; twice in a row
    /// is a job that has finished, and the thread holds its answer.
    func testTwoSilentConnectionsInARowMeanTheTurnIsOver() {
        var resume = TurnStreamResume()
        XCTAssertEqual(resume.next(after: .silent), .reconnect(after: 1))
        XCTAssertEqual(resume.next(after: .silent), .reload)
        // A frame in between is a turn still running.
        var live = TurnStreamResume()
        XCTAssertEqual(live.next(after: .silent), .reconnect(after: 1))
        XCTAssertTrue(live.accept(4))
        XCTAssertEqual(live.next(after: .silent), .reconnect(after: 1))
        // So is a plain drop.
        XCTAssertEqual(live.next(after: .network), .reconnect(after: 2))
        XCTAssertEqual(live.next(after: .silent), .reconnect(after: 4))
    }

    func testProgressResetsTheCount() {
        var resume = TurnStreamResume()
        _ = resume.next(after: .network)
        _ = resume.next(after: .network)
        XCTAssertEqual(resume.attempts, 2)
        XCTAssertTrue(resume.accept(0))
        XCTAssertEqual(resume.attempts, 0)
        XCTAssertEqual(resume.next(after: .network), .reconnect(after: 1))
    }

    func testWhatEachFailureLeadsTo() {
        func next(_ failure: TurnStreamFailure) -> TurnStreamResume.Next {
            var resume = TurnStreamResume()
            return resume.next(after: failure)
        }
        XCTAssertEqual(next(.status(404)), .reload, "the job is gone: re-read the thread")
        XCTAssertEqual(next(.jobGone), .reload)
        XCTAssertEqual(next(.status(401)), .expired)
        XCTAssertEqual(next(.expired), .expired)
        XCTAssertEqual(next(.status(403)), .fail("403 from the server."))
        XCTAssertEqual(next(.status(502)), .reconnect(after: 1), "a release in progress")
        XCTAssertEqual(next(.status(429)), .reconnect(after: 1))
        XCTAssertEqual(next(.silent), .reconnect(after: 1), "one silent connection is a hiccup")
        XCTAssertEqual(next(.other("Bad")), .fail("Bad"))
    }

    func testTheServersJobNotFoundFrameMeansGone() {
        XCTAssertTrue(TurnStreamResume.isJobGone(type: "error", message: "job not found"))
        XCTAssertFalse(TurnStreamResume.isJobGone(type: "error", message: "That turn failed."))
        XCTAssertFalse(TurnStreamResume.isJobGone(type: "done", message: "job not found"))
    }

    func testNetworkErrorsAreTellable() {
        XCTAssertTrue(TurnStreamResume.isNetwork(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost))
        XCTAssertTrue(TurnStreamResume.isNetwork(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet))
        XCTAssertTrue(TurnStreamResume.isNetwork(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))
        XCTAssertFalse(TurnStreamResume.isNetwork(domain: NSURLErrorDomain, code: NSURLErrorCancelled))
        XCTAssertFalse(TurnStreamResume.isNetwork(domain: "SRAppleApp.SiteError", code: NSURLErrorTimedOut))
    }

    // MARK: - The send

    func testTheRequestIdIsWhatTheServerAccepts() throws {
        let id = TurnStart.newRequestId()
        // SR-Jkai-Core orchestrator/chat/+server.ts.
        XCTAssertNotNil(id.range(of: #"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"#, options: .regularExpression))
        XCTAssertNotEqual(id, TurnStart.newRequestId())
    }

    func testARetryIsTheSameRequestByteForByte() throws {
        let request = TurnRequest(message: "When do we land?", conversationId: "c1", attachmentIds: ["a2", "a1"])
        let first = try request.body()
        XCTAssertEqual(try request.body(), first)
        let json = try JSONSerialization.jsonObject(with: first) as? [String: Any]
        XCTAssertEqual(json?["requestId"] as? String, request.requestId)
        XCTAssertEqual(json?["conversationId"] as? String, "c1")
        XCTAssertEqual(json?["attachmentIds"] as? [String], ["a2", "a1"], "the order is the order picked")
        let bare = try JSONSerialization.jsonObject(with: try TurnRequest(message: "x", conversationId: "c", attachmentIds: nil).body()) as? [String: Any]
        XCTAssertNotNil(bare)
        XCTAssertNil(bare?["attachmentIds"], "no attachments: no key, as before")
    }

    func testThePhoneSaysWhereTheTurnCameFrom() throws {
        let envelope = TurnEnvelope.phone(
            info: ["CFBundleVersion": "181"],
            locale: Locale(identifier: "en_GB"),
            timeZone: TimeZone(identifier: "Europe/Rome")!
        )
        let request = TurnRequest(message: "Dinner tonight?", conversationId: "c1", attachmentIds: nil, envelope: envelope)
        let json = try JSONSerialization.jsonObject(with: try request.body()) as? [String: Any]
        let sent = json?["envelope"] as? [String: Any]
        XCTAssertEqual(sent?["surface"] as? String, "ios")
        XCTAssertEqual(sent?["locale"] as? String, "en-GB")
        XCTAssertEqual(sent?["tz"] as? String, "Europe/Rome")
        XCTAssertEqual((sent?["client"] as? [String: Any])?["build"] as? String, "181")
        XCTAssertEqual(sent?["capabilities"] as? [String], [])
        XCTAssertNil(sent?["refs"], "nothing handed over: no key")
        XCTAssertNil((sent?["client"] as? [String: Any])?["deviceId"], "the server sets the device, never the phone")
        // Built once: a retry is the same bytes, envelope included.
        XCTAssertEqual(try request.body(), try request.body())
        XCTAssertEqual(TurnEnvelope.bcp47("en_GB@calendar=gregorian"), "en-GB")
        XCTAssertNil(TurnEnvelope.bcp47(""))
    }

    /// The server's receipts (`onceChatRequest`) as a stand-in: the same id
    /// and the same body answer with the first job; a different body with the
    /// same id is refused. A retry after a lost reply is one turn.
    func testARetryWithTheSameRequestIdIsOneTurn() throws {
        final class Receipts {
            var turns = 0
            var byId: [String: (body: Data, job: String)] = [:]
            func post(_ body: Data) -> (Int, Data) {
                let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
                let id = json?["requestId"] as? String ?? ""
                if let seen = byId[id] {
                    guard seen.body == body else { return (409, Data(#"{"error":"This send identifier belongs to a different message."}"#.utf8)) }
                    return (200, Data("{\"jobId\":\"\(seen.job)\"}".utf8))
                }
                turns += 1
                let job = "job-\(turns)"
                byId[id] = (body, job)
                return (200, Data("{\"jobId\":\"\(job)\"}".utf8))
            }
        }
        let server = Receipts()
        let request = TurnRequest(message: "When do we land?", conversationId: "c1", attachmentIds: nil)
        let body = try request.body()
        // The first POST arrives, and its reply is lost on the way back.
        _ = server.post(body)
        // The retry: the same body.
        let (status, data) = server.post(body)
        XCTAssertEqual(TurnStart.classify(status: status, body: data, retryAfter: nil), .started(jobId: "job-1"))
        XCTAssertEqual(server.turns, 1)
        // A NEW send gets a new id and is a new turn.
        _ = server.post(try TurnRequest(message: "When do we land?", conversationId: "c1", attachmentIds: nil).body())
        XCTAssertEqual(server.turns, 2)
    }

    func testHowAStartIsRead() {
        let body = { (s: String) in Data(s.utf8) }
        XCTAssertEqual(TurnStart.classify(status: 200, body: body(#"{"jobId":"j1"}"#), retryAfter: nil), .started(jobId: "j1"))
        XCTAssertEqual(TurnStart.classify(status: 200, body: body(#"{"error":"No model"}"#), retryAfter: nil), .refused("No model"))
        XCTAssertEqual(
            TurnStart.classify(status: 409, body: body(#"{"error":"This send is still being accepted","pending":true}"#), retryAfter: "3"),
            .pending(retryAfter: 3))
        XCTAssertEqual(TurnStart.classify(status: 409, body: body(#"{"pending":true}"#), retryAfter: "600"), .pending(retryAfter: 10), "capped")
        XCTAssertEqual(
            TurnStart.classify(status: 409, body: body(#"{"error":"This send identifier belongs to a different message."}"#), retryAfter: nil),
            .refused("This send identifier belongs to a different message."))
        XCTAssertEqual(TurnStart.classify(status: 503, body: body("<html>"), retryAfter: nil), .unavailable("The site is not answering just now."))
        XCTAssertEqual(TurnStart.classify(status: 429, body: body(#"{"error":"Slow down"}"#), retryAfter: nil), .refused("Slow down"))
    }

    // MARK: - A rejoined turn's gates

    /// A question, as the stream or the server's list has it.
    private func question(_ type: String, _ key: String, _ id: String, at seq: Int? = nil) -> ActiveTurnProbe.OpenGate {
        ActiveTurnProbe.OpenGate(kind: type, id: "", payload: Data(#"{"type":"\#(type)","\#(key)":"\#(id)"}"#.utf8), seq: seq)
    }

    private func confirm(_ id: String, at seq: Int? = nil) -> ActiveTurnProbe.OpenGate { question("confirm", "confirmId", id, at: seq) }

    func testAGateAnsweredBeforeTheRejoinIsDropped() {
        let plan = question("plan", "planId", "p")
        var held = GateHold.waiting([], after: plan.frame, question: plan)
        XCTAssertEqual(held, [plan])
        // Another tool, still at work behind it, has answered nothing.
        for type in ["heartbeat", "status", "tool_start", "tool_result", "panel"] {
            held = GateHold.waiting(held, after: ["type": type])
            XCTAssertEqual(held, [plan], type)
        }
        XCTAssertEqual(GateHold.waiting(held, after: ["type": "plan_ack", "planId": "p"]), [])
        XCTAssertEqual(GateHold.waiting(held, after: ["type": "token", "delta": "Right"]), [], "jkai is writing again")
    }

    func testEveryGateStillOpenAtTheEndOfTheReplayIsKept() {
        var held: [ActiveTurnProbe.OpenGate] = []
        for one in [confirm("a", at: 1), confirm("b", at: 2), confirm("c", at: 3)] {
            held = GateHold.waiting(held, after: one.frame, question: one)
        }
        held = GateHold.waiting(held, after: ["type": "confirm_ack", "confirmId": "b", "decision": "approved"])
        XCTAssertEqual(held.map(\.card), ["a", "c"], "oldest first, without the one that was answered")
        let again = confirm("a", at: 9)
        XCTAssertEqual(GateHold.waiting(held, after: again.frame, question: again).map(\.seq), [3, 9], "said twice, it is one question")
    }

    /// Two tools at once: one asks, and the other goes on working beside it.
    func testWhatArrivesBesideACardLeavesItUp() {
        for type in ["connected", "heartbeat", "status", "tool_start", "tool_result", "panel", "subagent_event", "something_new", "confirm"] {
            XCTAssertFalse(GateHold.isPast(["type": type], card: "c1"), type)
        }
        XCTAssertFalse(GateHold.isPast([:], card: "c1"))
        XCTAssertFalse(GateHold.isPast(["type": "confirm_ack", "confirmId": "c2", "decision": "approved"], card: "c1"), "somebody answered the other one")
        XCTAssertFalse(GateHold.isPast(["type": "plan_ack", "planId": "p1"], card: "c1"))
    }

    func testACardGoesWhenTheTurnIsPastIt() {
        for type in ["token", "thinking", "replace_bubble", "done", "error"] {
            XCTAssertTrue(GateHold.isPast(["type": type], card: "c1"), type)
        }
        for (type, key) in [("plan_ack", "planId"), ("confirm_ack", "confirmId"), ("clarify_ack", "clarifyId"), ("secret_ack", "requestId")] {
            XCTAssertTrue(GateHold.isPast(["type": type, key: "c1"], card: "c1"), type)
            // A card this build could not read has no id to go by.
            XCTAssertTrue(GateHold.isPast(["type": type, key: "c1"], card: nil), type)
        }
    }

    /// A second question waits its turn: it comes again after the first.
    func testAFramePutBackComesAgain() {
        var resume = TurnStreamResume()
        XCTAssertTrue(resume.accept(10))
        XCTAssertTrue(resume.accept(11))
        resume.putBack(11)
        XCTAssertEqual(resume.lastEventId, 10)
        XCTAssertFalse(resume.accept(10), "what came before it does not")
        XCTAssertTrue(resume.accept(11))
        // Only the last one taken can be put back.
        resume.putBack(10)
        resume.putBack(nil)
        XCTAssertEqual(resume.lastEventId, 11)
        var first = TurnStreamResume()
        XCTAssertTrue(first.accept(0))
        first.putBack(0)
        XCTAssertNil(first.lastEventId, "from the beginning")
    }

    // MARK: - The turn in flight, across a relaunch

    private func defaults() -> UserDefaults {
        let name = "TurnStreamTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testAnActiveTurnIsRememberedAndForgotten() {
        let turns = ActiveTurns(defaults: defaults())
        let now = Date()
        turns.record("job-1", for: "c1", at: now)
        turns.record("job-9", for: "c2", at: now)
        XCTAssertEqual(turns.entry(for: "c1", now: now)?.jobId, "job-1")
        // An older job finishing must not forget the newer one.
        turns.record("job-2", for: "c1", at: now)
        turns.clear("c1", jobId: "job-1")
        XCTAssertEqual(turns.entry(for: "c1", now: now)?.jobId, "job-2")
        turns.clear("c1", jobId: "job-2")
        XCTAssertNil(turns.entry(for: "c1", now: now))
        XCTAssertEqual(turns.entry(for: "c2", now: now)?.jobId, "job-9")
    }

    func testAnOldTurnIsNotRejoined() {
        let turns = ActiveTurns(defaults: defaults())
        let then = Date(timeIntervalSince1970: 1_000_000)
        turns.record("job-1", for: "c1", at: then)
        XCTAssertNil(turns.entry(for: "c1", now: then.addingTimeInterval(ActiveTurns.maxAge + 1)))
        XCTAssertNil(turns.entry(for: "c1", now: then), "and it was cleared, not just hidden")
    }

    func testJunkInTheStoreIsAnEmptyMap() {
        let store = defaults()
        store.set(Data("not json".utf8), forKey: ActiveTurns.key)
        let turns = ActiveTurns(defaults: store)
        XCTAssertNil(turns.entry(for: "c1"))
        turns.record("job-1", for: "c1")
        XCTAssertEqual(turns.entry(for: "c1")?.jobId, "job-1")
    }

    // MARK: - Refs handed over with "Ask jkai" (slice 7a)

    func testRefsAreTheServersKindsAndIdShape() {
        XCTAssertEqual(TurnRef.capture("cap_abc"), TurnRef(kind: "capture", id: "cap_abc"))
        XCTAssertEqual(TurnRef.daydreamNote("n1").kind, "daydream_note")
        XCTAssertEqual(TurnRef.tripDay(trip: "11111111-1111-4111-8111-111111111111", date: "2026-11-03").id,
                       "11111111-1111-4111-8111-111111111111:2026-11-03")
        XCTAssertEqual(TurnRef.healthDay("2026-10-27"), TurnRef(kind: "health_day", id: "2026-10-27"))
        XCTAssertFalse(TurnRef(kind: "note", id: "n1").isSendable, "a kind the server does not read")
        XCTAssertFalse(TurnRef(kind: "capture", id: "capture:cap/1 x").isSendable, "an id the server would drop")
    }

    func testAnEnvelopeCarriesValidRefsOnceAndAtMostFive() {
        XCTAssertNil(TurnEnvelope.phone(info: [:]).refs, "none handed over is no refs, not an empty list")
        let many = (1...7).map { TurnRef.daydreamNote("n\($0)") }
        let env = TurnEnvelope.phone(refs: [.capture("cap_abc"), .capture("cap_abc"), TurnRef(kind: "bogus", id: "x")] + many, info: [:])
        XCTAssertEqual(env.refs?.first, .capture("cap_abc"))
        XCTAssertEqual(env.refs?.count, TurnRef.maxPerTurn)
        XCTAssertEqual(env.refs?.filter { $0 == .capture("cap_abc") }.count, 1)
    }

    func testTheHealthDayIsThePhonesLocalDate() {
        let instant = Date(timeIntervalSince1970: 1_793_400_000) // late evening UTC
        XCTAssertEqual(TurnRef.localDay(instant, timeZone: TimeZone(identifier: "UTC")!), "2026-10-30")
        XCTAssertEqual(TurnRef.localDay(instant, timeZone: TimeZone(identifier: "Pacific/Auckland")!), "2026-10-31")
    }

    // MARK: - A turn running anywhere (`/chat/active`)

    private func probe(_ json: String) -> ActiveTurnProbe? { ActiveTurnProbe.read(Data(json.utf8)) }

    func testAnOlderServersBareJobIdIsReadWithEverythingOff() throws {
        let p = try XCTUnwrap(probe(#"{"jobId":"job-1"}"#))
        XCTAssertEqual(p.liveJob, "job-1")
        XCTAssertNil(p.turn)
        XCTAssertNil(p.openGate)
        XCTAssertEqual(p.features, .off)
        XCTAssertEqual(try XCTUnwrap(probe(#"{"jobId":null}"#)).liveJob, nil)
        XCTAssertNil(probe("not json"))
    }

    func testTheFullAnswerIsRead() throws {
        let p = try XCTUnwrap(probe("""
        {"jobId":"j2","turn":{"jobId":"j2","status":"gated","phase":"plan","lastSeq":41,"partialText":"So far","startedAt":"2026-10-28T09:00:00Z","endedAt":null,"error":null,"surface":"web"},
         "openGate":{"kind":"plan","id":"plan:p1","payload":{"type":"plan","planId":"p1","steps":[]}},
         "features":{"presence":true,"events":true,"durable":true}}
        """))
        XCTAssertEqual(p.liveJob, "j2")
        XCTAssertEqual(p.turn?.lastSeq, 41)
        XCTAssertEqual(p.turn?.partialText, "So far")
        XCTAssertEqual(p.openGate?.kind, "plan")
        XCTAssertEqual(p.openGate?.frame["planId"] as? String, "p1")
        XCTAssertEqual(p.features, JkaiFeatures(presence: true, events: true, durable: true))
    }

    /// `lastSeq` is the last frame already sent; `Last-Event-ID: n` resumes
    /// from n + 1. So it is the resume point as it is, and -1 is none.
    func testTheResumePointIsLastSeqAndMinusOneIsAFullReplay() throws {
        let at = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"gated","partialText":"","lastSeq":41}}"#))
        XCTAssertEqual(at.turn?.resumePoint, 41)
        var resume = TurnStreamResume(lastEventId: at.turn?.resumePoint)
        XCTAssertFalse(resume.accept(41), "the last frame sent is not handled twice")
        XCTAssertTrue(resume.accept(42))
        let none = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"running","partialText":"","lastSeq":-1}}"#))
        XCTAssertNil(none.turn?.resumePoint, "no Last-Event-ID at all")
        XCTAssertTrue(TurnStreamResume(lastEventId: none.turn?.resumePoint).lastEventId == nil)
        let older = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"running","partialText":""}}"#))
        XCTAssertNil(older.turn?.resumePoint)
    }

    func testAGatePayloadWithoutItsTypeGetsTheGatesKind() throws {
        let p = try XCTUnwrap(probe(#"{"jobId":"j","openGate":{"kind":"clarify","id":"clarify:c","payload":{"clarifyId":"c"}}}"#))
        XCTAssertEqual(p.openGate?.frame["type"] as? String, "clarify")
        XCTAssertNil(try XCTUnwrap(probe(#"{"jobId":"j","openGate":{"kind":"teleport","id":"x","payload":{}}}"#)).openGate,
                     "a gate kind this build has not met is no gate")
    }

    func testAnEndedTurnIsNotJoinedEvenIfTheJobIdLingers() throws {
        let p = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"done","partialText":"","lastSeq":9}}"#))
        XCTAssertNil(p.liveJob)
    }

    func testARunningTurnFromAnywhereIsJoinedWithAFullReplay() throws {
        let p = try XCTUnwrap(probe(#"{"jobId":"web-job","turn":{"jobId":"web-job","status":"running","partialText":"Half","lastSeq":3}}"#))
        XCTAssertEqual(TurnRejoin.decide(p, local: .init()), .attach(jobId: "web-job", gate: nil, partialText: "Half"))
        XCTAssertEqual(TurnRejoin.decide(p, local: .init(busy: true)), .nothing, "never over a send in flight")
    }

    func testTheServerWinsOverThePhonesHint() throws {
        // The hint names a job the server has let go: re-read, never an error.
        let interrupted = try XCTUnwrap(probe(#"{"jobId":null,"turn":{"jobId":"mine","status":"interrupted","partialText":"Got as far as","lastSeq":12}}"#))
        XCTAssertEqual(TurnRejoin.decide(interrupted, local: .init(hint: "mine")), .reload)
        // Nothing running and nothing expected: nothing to do.
        XCTAssertEqual(TurnRejoin.decide(interrupted, local: .init()), .nothing)
        // The hint says one job, the server another: the server's.
        let other = try XCTUnwrap(probe(#"{"jobId":"theirs"}"#))
        XCTAssertEqual(TurnRejoin.decide(other, local: .init(hint: "mine")), .attach(jobId: "theirs", gate: nil, partialText: ""))
    }

    // MARK: - A turn stopped at several questions

    /// Three calendar entries in one turn: three approvals open at once.
    private let three = #"{"jobId":"j","turn":{"jobId":"j","status":"gated","partialText":"","lastSeq":6},"openGate":{"kind":"confirm","id":"confirm:c","payload":{"type":"confirm","confirmId":"c"}},"openGates":[{"kind":"confirm","id":"confirm:a","seq":2,"payload":{"type":"confirm","confirmId":"a"}},{"kind":"confirm","id":"confirm:b","seq":3,"payload":{"confirmId":"b"}},{"kind":"teleport","id":"x","seq":4,"payload":{}},{"kind":"confirm","id":"confirm:c","seq":5,"payload":{"type":"confirm","confirmId":"c"}}]}"#

    func testEveryOpenQuestionIsRead() throws {
        let p = try XCTUnwrap(probe(three))
        XCTAssertTrue(p.listsAll)
        XCTAssertEqual(p.openGates.map(\.card), ["a", "b", "c"], "and not one of a kind this build has not met")
        XCTAssertEqual(p.openGates.map(\.seq), [2, 3, 5])
        XCTAssertEqual(p.openGate?.card, "c")
        // An older site names the latest, and a member is told of none.
        let older = try XCTUnwrap(probe(#"{"jobId":"j","openGate":{"kind":"confirm","id":"confirm:c","payload":{"confirmId":"c"}}}"#))
        XCTAssertFalse(older.listsAll)
        XCTAssertEqual(older.openGates.map(\.card), ["c"])
        let member = try XCTUnwrap(probe(#"{"jobId":"j","openGate":null}"#))
        XCTAssertFalse(member.listsAll)
        XCTAssertEqual(member.openGates, [])
    }

    func testThePressedQuestionGoesFirstAndThenTheOldest() {
        let desk = question("approval", "sessionKey", "s"), a = confirm("a"), b = confirm("b")
        XCTAssertEqual(TurnRejoin.first([a, b], pressed: nil), a)
        XCTAssertEqual(TurnRejoin.first([a, b], pressed: "b"), b)
        XCTAssertEqual(TurnRejoin.first([a, b], pressed: "long gone"), a)
        XCTAssertEqual(TurnRejoin.first([desk, a], pressed: nil), a, "one for the desk does not hide one for the phone")
        XCTAssertEqual(TurnRejoin.first([desk], pressed: nil), desk)
        XCTAssertNil(TurnRejoin.first([], pressed: "a"))
    }

    func testWhatIsStillToBeAsked() throws {
        let p = try XCTUnwrap(probe(three)), behind = [confirm("a"), confirm("z")]
        func unasked(_ probe: ActiveTurnProbe?, job: String = "j", place: Int? = 3, answered: Set<String> = []) -> [String?] {
            TurnRejoin.unasked(behind, probe, jobId: job, place: place, answered: { answered.contains($0) }).map(\.card)
        }
        // The server knows what has been answered elsewhere, and what is new
        // is left to the stream.
        XCTAssertEqual(unasked(p), ["a", "b"])
        XCTAssertEqual(unasked(p, answered: ["a"]), ["b"])
        XCTAssertEqual(unasked(p, place: nil), [])
        // Nobody to ask, or a site that does not say: what the phone met itself.
        XCTAssertEqual(unasked(nil), ["a", "z"])
        XCTAssertEqual(unasked(nil, answered: ["z"]), ["a"])
        XCTAssertEqual(unasked(try XCTUnwrap(probe(#"{"jobId":"j","openGate":null}"#))), ["a", "z"])
        // The turn is over, or it is another one.
        XCTAssertEqual(unasked(p, job: "k"), [])
        XCTAssertEqual(unasked(try XCTUnwrap(probe(#"{"jobId":null}"#))), [])
    }

    func testACardAnsweredSomewhereElseIsStale() throws {
        let p = try XCTUnwrap(probe(three))
        XCTAssertFalse(TurnRejoin.isStale("a", p, jobId: "j"))
        XCTAssertTrue(TurnRejoin.isStale("z", p, jobId: "j"))
        XCTAssertFalse(TurnRejoin.isStale("z", p, jobId: "k"), "another turn's list says nothing about this card")
        XCTAssertFalse(TurnRejoin.isStale("z", try XCTUnwrap(probe(#"{"jobId":"j","openGate":null}"#)), jobId: "j"), "and nor does no list")
    }

    func testAQuestionNamesItsCard() {
        XCTAssertEqual(GateHold.card(["type": "plan", "planId": "p"]), "p")
        XCTAssertEqual(GateHold.card(["type": "confirm", "confirmId": "c"]), "c")
        XCTAssertEqual(GateHold.card(["type": "clarify", "clarifyId": "q"]), "q")
        XCTAssertEqual(GateHold.card(["type": "secret_request", "requestId": "k"]), "k")
        XCTAssertNil(GateHold.card(["type": "approval", "sessionKey": "s"]))
        XCTAssertNil(GateHold.card(["type": "token", "delta": "p"]))
    }

    func testAGateCardIsKeptOrMovedOnByTheServersAnswer() throws {
        let gated = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"gated","partialText":"","lastSeq":5},"openGate":{"kind":"plan","id":"plan:p","payload":{"type":"plan"}}}"#))
        let showing = TurnRejoin.Local(jobId: "j", gateShown: true)
        XCTAssertEqual(TurnRejoin.decide(gated, local: showing), .nothing, "the card on screen is the right one")
        // A member's answer carries no openGate, but the turn still says gated.
        let memberGated = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"gated","partialText":"","lastSeq":5}}"#))
        XCTAssertEqual(TurnRejoin.decide(memberGated, local: showing), .nothing)
        // Answered at the desk: carry on from where the phone stopped.
        let moving = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"running","partialText":"","lastSeq":8}}"#))
        XCTAssertEqual(TurnRejoin.decide(moving, local: showing), .carryOn(jobId: "j"))
        // Over, while the card was up: re-read.
        let over = try XCTUnwrap(probe(#"{"jobId":null,"turn":{"jobId":"j","status":"cancelled","partialText":"","lastSeq":8}}"#))
        XCTAssertEqual(TurnRejoin.decide(over, local: showing), .reload)
        // A gate on a turn the phone is not holding is attached with its card.
        XCTAssertEqual(TurnRejoin.decide(gated, local: .init()), .attach(jobId: "j", gate: "plan", partialText: ""))
    }

    /// `jobId` comes only from the slot that holds the job. A turn on the
    /// other slot is `turn` with `held: false`: running, never streamed.
    func testATurnHeldByTheOtherSlotIsShownRunningAndNotStreamed() throws {
        let remote = try XCTUnwrap(probe(#"{"jobId":null,"turn":{"jobId":"j","status":"running","partialText":"Half","lastSeq":3,"held":false}}"#))
        XCTAssertNil(remote.liveJob, "nothing to attach to")
        XCTAssertEqual(remote.turn?.held, false)
        XCTAssertEqual(remote.runningElsewhere?.jobId, "j")
        XCTAssertTrue(remote.isRunning, "the dot stays on")
        XCTAssertEqual(TurnRejoin.decide(remote, local: .init()), .elsewhere(status: "running", partialText: "Half"))
        XCTAssertEqual(TurnRejoin.decide(remote, local: .init(hint: "j")), .elsewhere(status: "running", partialText: "Half"),
                       "the phone's hint is not a reason to re-read while it runs")
        XCTAssertEqual(TurnRejoin.decide(remote, local: .init(busy: true)), .nothing)
        let gated = try XCTUnwrap(probe(#"{"jobId":null,"turn":{"jobId":"j","status":"gated","partialText":"","held":false}}"#))
        XCTAssertEqual(TurnRejoin.decide(gated, local: .init()), .elsewhere(status: "gated", partialText: ""))
        XCTAssertTrue(ElsewhereTurn(status: "gated", partialText: "").line.hasPrefix("Waiting on you in another session"))
        XCTAssertTrue(ElsewhereTurn(status: "running", partialText: "").line.hasPrefix("Still working in another session"))

        // It ends: re-read the thread, which holds what it saved.
        let ended = try XCTUnwrap(probe(#"{"jobId":null,"turn":{"jobId":"j","status":"done","partialText":"","held":false}}"#))
        XCTAssertNil(ended.runningElsewhere)
        XCTAssertFalse(ended.isRunning)
        XCTAssertEqual(TurnRejoin.decide(ended, local: .init(elsewhere: true)), .reload)
        XCTAssertEqual(TurnRejoin.decide(ended, local: .init()), .nothing)

        // A slot that holds it answers: attach as usual.
        let held = try XCTUnwrap(probe(#"{"jobId":"j","turn":{"jobId":"j","status":"running","partialText":"More","lastSeq":9,"held":true}}"#))
        XCTAssertNil(held.runningElsewhere)
        XCTAssertEqual(TurnRejoin.decide(held, local: .init(elsewhere: true)), .attach(jobId: "j", gate: nil, partialText: "More"))
    }

    /// Before `held`, a live turn with no `jobId` was one this slot could not
    /// see either: not shown as elsewhere.
    func testALiveTurnWithoutHeldIsNotElsewhere() throws {
        let older = try XCTUnwrap(probe(#"{"jobId":null,"turn":{"jobId":"j","status":"running","partialText":""}}"#))
        XCTAssertNil(older.runningElsewhere)
        XCTAssertFalse(older.isRunning)
    }

    func testElsewhereIsAskedAgainLessOftenTheLongerItRuns() {
        var poll = ElsewherePoll()
        let waits = (0..<7).map { _ in poll.next() }
        XCTAssertEqual(waits, [3, 4, 6, 10, 15, 15, 15])
    }

    func testTheRunningListCountsTurnsOnEitherSlot() throws {
        let list = try XCTUnwrap(ActiveTurnList.read(Data("""
        {"jobs":[{"conversationId":"a","jobId":"1","status":"running","held":true},
                 {"conversationId":"b","jobId":"2","status":"gated","held":false}]}
        """.utf8)))
        XCTAssertEqual(list.running, ["a": "running", "b": "gated"])
    }

    func testTheRunningListKeepsOnlyLiveTurns() throws {
        let list = try XCTUnwrap(ActiveTurnList.read(Data("""
        {"jobs":[{"conversationId":"a","jobId":"1","status":"running"},{"conversationId":"b","jobId":"2","status":"gated"},
                 {"conversationId":"c","jobId":"3","status":"done"},{"jobId":"4","status":"running"}],
         "features":{"events":true}}
        """.utf8)))
        XCTAssertEqual(list.running, ["a": "running", "b": "gated"])
        XCTAssertEqual(list.features, JkaiFeatures(events: true))
    }
}

/// "Try again" after a `pending` (409) answer: re-read the thread, re-send at
/// most once under a fresh id, then stop with a plain error.
final class PendingSendTests: XCTestCase {
    private let first = ISO8601DateFormatter().date(from: "2026-10-28T10:00:00Z")!
    private let request = TurnRequest(message: "  Book the 9:40  ", conversationId: "c1", attachmentIds: nil)

    func testNoSavedRowMeansOneResendUnderAFreshId() {
        let thread = [PendingSend.Row(role: "assistant", content: "Book the 9:40", createdAt: "2026-10-28T10:00:05Z")]
        guard case .resend(let fresh) = PendingSend.decide(request: request, firstTriedAt: first, freshRetriesUsed: 0, thread: thread) else {
            return XCTFail("expected a re-send")
        }
        XCTAssertNotEqual(fresh.requestId, request.requestId)
        XCTAssertEqual(fresh.message, request.message)
        XCTAssertEqual(fresh.conversationId, request.conversationId)
    }

    func testASavedUserRowSinceTheFirstAttemptMeansItArrived() {
        let thread = [PendingSend.Row(role: "user", content: "Book the 9:40", createdAt: "2026-10-28T10:00:01.250Z")]
        XCTAssertEqual(PendingSend.decide(request: request, firstTriedAt: first, freshRetriesUsed: 0, thread: thread), .arrived)
        XCTAssertEqual(PendingSend.decide(request: request, firstTriedAt: first, freshRetriesUsed: 1, thread: thread), .arrived)
    }

    func testTheSameWordsSentLongBeforeAreNotThisSend() {
        let thread = [PendingSend.Row(role: "user", content: "Book the 9:40", createdAt: "2026-10-27T09:00:00Z")]
        if case .resend = PendingSend.decide(request: request, firstTriedAt: first, freshRetriesUsed: 0, thread: thread) { return }
        XCTFail("an old identical message is not proof this one arrived")
    }

    func testAnUndatedIdenticalRowCountsAsArrived() {
        let thread = [PendingSend.Row(role: "user", content: "Book the 9:40", createdAt: nil)]
        XCTAssertEqual(PendingSend.decide(request: request, firstTriedAt: first, freshRetriesUsed: 0, thread: thread), .arrived)
    }

    func testAfterTheCapItIsAPlainErrorNotAnotherLoop() {
        XCTAssertEqual(PendingSend.freshRetryCap, 1)
        XCTAssertEqual(PendingSend.decide(request: request, firstTriedAt: first, freshRetriesUsed: 1, thread: []),
                       .giveUp(PendingSend.giveUpMessage))
    }

    func testAFreshRequestIsADifferentBodyOnlyByItsId() throws {
        let fresh = request.withFreshRequestId()
        let a = try JSONSerialization.jsonObject(with: request.body()) as! [String: Any]
        let b = try JSONSerialization.jsonObject(with: fresh.body()) as! [String: Any]
        XCTAssertNotEqual(a["requestId"] as? String, b["requestId"] as? String)
        XCTAssertEqual(a["message"] as? String, b["message"] as? String)
        XCTAssertEqual(Set(a.keys), Set(b.keys))
    }
}
