import XCTest
@testable import SRAppleApp

/// The private form: read as the site writes it, answered as the site takes
/// it, and nothing typed into it anywhere else.
final class KeyAskTests: XCTestCase {

    /// As SR-Main writes them (`formForRequest`, `fixFor`).
    private let tides = """
    {"requestId": "r-1", "provider": "custom", "type": "secret_request", "title": "Tide tables",
     "ask": {"kind": "create"}, "destination": {"handle": "tides", "hosts": ["api.example.com"]},
     "form": {"id": "r-1", "why": "To look up high tide on Saturday.", "requestId": "r-1", "jobId": "job-1",
              "title": "Key for Tide tables",
              "fields": [
                {"name": "api_key", "label": "API key", "secret": true, "hint": "On your account page, under API keys."},
                {"name": "bind:host", "label": "Only ever send it to", "secret": false,
                 "hint": "Check this is the service's own address. The key cannot go anywhere else.", "value": "api.example.com"}
              ],
              "note": "jkai can use it to read at the address below, and never sees it."}}
    """

    private let calendar = """
    {"form": {"id": "integration:apple-calendar:3", "title": "New Apple Calendar password",
              "why": "Apple has stopped accepting the password the site reads your calendars with.",
              "where": "caldav.icloud.com",
              "fields": [
                {"name": "password", "label": "App-specific password", "secret": true, "hint": "Sixteen letters in four groups. Not your normal Apple password."},
                {"name": "username", "label": "Apple ID", "secret": false, "hint": "Leave empty to keep the one it uses now.", "optional": true}
              ],
              "note": "It is tried with Apple before it is saved.",
              "link": "https://support.apple.com/en-us/102654", "connection": "integration:apple-calendar:3"}}
    """

    private func object(_ json: String) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    private func request() throws -> KeyAsk { try XCTUnwrap(KeyAsk(frame: try object(tides))) }

    private func repair() throws -> KeyAsk {
        try XCTUnwrap(try JSONDecoder().decode(ConnectionRepair.self, from: Data(calendar.utf8)).form)
    }

    private func sent(_ answer: KeyAnswer) throws -> [String: Any] {
        try object(String(decoding: try JSONEncoder().encode(answer), as: UTF8.self))
    }

    private let proof = PresenceProof(at: 1_766_400_000_000, sig: "c2ln")

    // MARK: - Reading it

    func testAFormJkaiAskedFor() throws {
        let ask = try request()
        XCTAssertEqual(ask.title, "Key for Tide tables")
        XCTAssertEqual(ask.why, "To look up high tide on Saturday.")
        XCTAssertNil(ask.where, "an address still to be checked is a box, not a fact")
        XCTAssertEqual(ask.fields.map(\.name), ["api_key", "bind:host"])
        XCTAssertEqual(ask.fields.map(\.secret), [true, false])
        XCTAssertTrue(ask.isRequest)
        XCTAssertEqual(ask.subject, "job-1:r-1")
        XCTAssertEqual(ask.starting, ["bind:host": "api.example.com"])
    }

    func testAFormForAConnection() throws {
        let ask = try repair()
        XCTAssertEqual(ask.where, "caldav.icloud.com")
        XCTAssertFalse(ask.isRequest, "nobody is waiting on it, so there is nobody to tell no")
        XCTAssertEqual(ask.subject, "integration:apple-calendar:3")
        XCTAssertEqual(ask.page?.host, "support.apple.com")
    }

    func testAFrameThePhoneCannotAnswerIsLeftToTheWebsite() throws {
        // An older site sends the request with no form in it.
        var older = try object(tides)
        older["form"] = nil
        XCTAssertNil(KeyAsk(frame: older))
        // A form with no turn, or one whose boxes this build cannot read.
        for (part, value) in [("jobId", nil), ("requestId", ""), ("fields", "soon"), ("title", nil)] as [(String, Any?)] {
            var json = try object(tides), form = try XCTUnwrap(json["form"] as? [String: Any])
            form[part] = value
            json["form"] = form
            XCTAssertNil(KeyAsk(frame: json), part)
        }
    }

    func testWhatFaceIDSignsIsWhatTheSiteChecks() throws {
        for ask in [try request(), try repair()] {
            let subject = try XCTUnwrap(ask.subject)
            XCTAssertEqual(PresenceStatement.text(action: KeyAsk.signedAs, subject: subject, at: 1_766_400_000_000),
                           "sr-presence-v1\nkey\n\(subject)\n1766400000000")
        }
    }

    func testOnlyASafePageIsOffered() throws {
        for link in ["http://example.com/keys", "javascript:alert(1)", "/admin/connections", ""] {
            var ask = try repair()
            ask.link = link
            XCTAssertNil(ask.page, link)
        }
    }

    // MARK: - Filling it in

    func testASecretBoxNeverStartsWithAnythingInIt() {
        let ask = KeyAsk(id: "x", title: "Key", fields: [.init(name: "k", label: "Key", secret: true, value: "sent by mistake")], connection: "x")
        XCTAssertEqual(ask.starting, [:])
    }

    func testItCanBeSavedOnceTheNeededBoxesAreFilled() throws {
        let ask = try repair()
        XCTAssertFalse(ask.isReady([:]))
        XCTAssertFalse(ask.isReady(["password": "  \n"]))
        XCTAssertFalse(ask.isReady(["username": "sam@example.com"]))
        XCTAssertTrue(ask.isReady(["password": "abcd"]), "the Apple ID may stay as it is")
    }

    func testAChangeToWhereAKeyMayGoIsNotAKey() throws {
        XCTAssertFalse(try request().changesReach)
        XCTAssertFalse(try repair().changesReach)
        var change = KeyAsk(id: "r", title: "Change what the Tide tables key can reach", fields: [], jobId: "j", requestId: "r")
        XCTAssertTrue(change.changesReach)
        XCTAssertTrue(change.isReady([:]), "nothing to type is still something to say yes to")
        // An address nobody has checked has to be typed, or it is left out.
        change = KeyAsk(id: "r", title: change.title, fields: [.init(name: "allow:api.example.net", label: "Type api.example.net to allow it", secret: false, optional: true)],
                        jobId: "j", requestId: "r")
        XCTAssertTrue(change.changesReach)
        XCTAssertTrue(change.isReady([:]))
    }

    func testOnlyTheFormsOwnBoxesAreSentAndEmptyOnesAreNot() throws {
        let typed = ["password": " abcd-efgh\n", "username": "  ", "left over": "from another form"]
        XCTAssertEqual(try repair().filled(typed), ["password": "abcd-efgh"])
    }

    // MARK: - Sending it back

    func testTheAnswerHoldsThePartsTheSiteTakesAndNoOthers() throws {
        let key = try sent(.saving(try request(), ["api_key": "PLANTED", "bind:host": "api.example.com"], proof))
        XCTAssertEqual(Set(key.keys), ["jobId", "requestId", "fields", "presence"])
        XCTAssertEqual(key["fields"] as? [String: String], ["api_key": "PLANTED", "bind:host": "api.example.com"])
        XCTAssertEqual((key["presence"] as? [String: Any])?["sig"] as? String, "c2ln")

        let password = try sent(.saving(try repair(), ["password": "PLANTED"], proof))
        XCTAssertEqual(Set(password.keys), ["connection", "fields", "presence"])
        XCTAssertEqual(password["connection"] as? String, "integration:apple-calendar:3")
    }

    func testANoCarriesNothingTyped() throws {
        let no = try sent(.refusing(try request()))
        XCTAssertEqual(Set(no.keys), ["jobId", "requestId", "refuse"])
        XCTAssertEqual(no["refuse"] as? Bool, true)
    }

    func testWhatIsTypedIsNotInTheFormOrTheOutcome() throws {
        let ask = try request()
        _ = KeyAnswer.saving(ask, ["api_key": "PLANTED"], proof)
        XCTAssertFalse("\(ask) \(KeyOutcome.saved("Saved. jkai is carrying on."))".contains("PLANTED"))
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(ask), as: UTF8.self).contains("PLANTED"))
    }

    func testTheSitesSentenceStaysUpLongEnoughToRead() {
        XCTAssertEqual(KeyOutcome.readingTime(""), 1.6)
        XCTAssertLessThan(KeyOutcome.readingTime("Saved. jkai is carrying on."), 2)
        XCTAssertGreaterThan(KeyOutcome.readingTime("Saved, but that chat had already finished. Ask jkai again and it can use it."), 4)
        XCTAssertEqual(KeyOutcome.readingTime(String(repeating: "a", count: 900)), 7)
    }

    // MARK: - From a notification

    func testATapFindsItsForm() throws {
        let push: [AnyHashable: Any] = [
            "id": "a1", "category": "chat", "url": "/jkai?c=conv-1", "gate": "secret", "jobId": "job-1", "requestId": "r-1", "conversationId": "conv-1",
        ]
        let link = try XCTUnwrap(KeyLink(userInfo: push))
        XCTAssertEqual(link.requestId, "r-1")
        XCTAssertEqual(link.jobId, push["jobId"] as? String)
        XCTAssertNotNil(link.jobId)
        XCTAssertEqual(link.conversationId, "conv-1")
        // A phone that hides notification details is sent only the thread.
        XCTAssertNil(KeyLink(userInfo: ["category": "chat", "url": "/jkai?c=conv-1"]))
        XCTAssertNil(KeyLink(userInfo: ["gate": "confirm", "jobId": "job-1", "confirmId": "c1"]))
        XCTAssertNil(KeyLink(userInfo: ["gate": "secret", "requestId": ""]))
    }

    // MARK: - How a connection is repaired

    func testAPageOrASentenceInsteadOfAForm() throws {
        let google = try JSONDecoder().decode(ConnectionRepair.self, from: Data("""
        {"web": {"url": "https://strangeramblings.com/api/gmail/connect", "label": "Sign in to Google"}, "note": "Sign in with the same address."}
        """.utf8))
        XCTAssertEqual(google.web?.label, "Sign in to Google")
        XCTAssertNil(google.form)
        let nothing = try JSONDecoder().decode(ConnectionRepair.self, from: Data(#"{"note": "It clears by itself."}"#.utf8))
        XCTAssertNil(nothing.web)
        XCTAssertEqual(nothing.note, "It clears by itself.")
    }

    func testAFormThisBuildCannotReadIsNotTakenForNothingToPress() {
        XCTAssertThrowsError(try JSONDecoder().decode(ConnectionRepair.self, from: Data(#"{"form": {"id": "x"}, "note": "n"}"#.utf8)))
    }

    /// The list is kept on the phone between launches, form and all.
    func testARepairSurvivesBeingSaved() throws {
        let one = ConnectionRepair(form: try repair(), note: "n")
        XCTAssertEqual(try JSONDecoder().decode(ConnectionRepair.self, from: JSONEncoder().encode(one)), one)
    }
}
