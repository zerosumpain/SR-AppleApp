import XCTest
@testable import SRAppleApp

final class ClarifyAnswerTests: XCTestCase {
    private func gate(_ questions: [[String: Any]]) throws -> ClarifyGate {
        try XCTUnwrap(ClarifyGate(["type": "clarify", "clarifyId": "c", "questions": questions]))
    }

    func testOptionsAreReadWithTheirDetail() throws {
        let q = try gate([["id": "q1", "text": "Which walk?", "kind": "choice", "choices": ["Woods", "Coast"],
                           "options": [["label": "Woods", "detail": "Dry", "recommended": true], ["label": "Coast"], ["detail": "nameless"]]]]).questions[0]
        XCTAssertEqual(q.options, [.init(label: "Woods", detail: "Dry", recommended: true), .init(label: "Coast")])
        XCTAssertFalse(q.multiple)
    }

    func testAnOlderServersChoicesStillShow() throws {
        XCTAssertEqual(try gate([["id": "q1", "text": "Which?", "kind": "choice", "choices": ["A", "B"]]]).questions[0].options.map(\.label), ["A", "B"])
        XCTAssertEqual(try gate([["id": "q1", "text": "Name?", "kind": "freeform"]]).questions[0].options, [])
    }

    func testAPressIsTheWholeAnswerOnlyForOneSingleChoice() throws {
        let one: [String: Any] = ["id": "q1", "text": "Which?", "kind": "choice", "choices": ["A", "B"]]
        XCTAssertTrue(try gate([one]).answersOnPress)
        XCTAssertFalse(try gate([one, ["id": "q2", "text": "When?", "kind": "freeform"]]).answersOnPress)
        XCTAssertFalse(try gate([one.merging(["multiple": true]) { $1 }]).answersOnPress)
    }

    func testOwnWordsReplaceOneChoiceAndJoinSeveral() {
        var single = Picked()
        single.press("A", multiple: false)
        single.type("neither", multiple: false)
        XCTAssertEqual(single.answer, "neither")
        single.press("B", multiple: false)
        XCTAssertEqual(single.answer, "B")
        var several = Picked()
        several.press("A", multiple: true)
        several.press("B", multiple: true)
        several.type(" and D ", multiple: true)
        XCTAssertEqual(several.answer, "A; B; and D")
        several.press("A", multiple: true)
        XCTAssertEqual(several.answer, "B; and D")
    }

    func testTheChecklistReadsTheSameLiveAndSaved() throws {
        let json: [String: Any] = ["approach": "Forecast first.", "steps": [["title": "Look", "status": "done"], ["title": "Book", "status": "paused"], ["title": "Tell", "status": "skipped"]]]
        let live = try XCTUnwrap(TurnChecklist(json))
        XCTAssertEqual(live, try JSONDecoder().decode(TurnChecklist.self, from: JSONSerialization.data(withJSONObject: json)))
        XCTAssertEqual(live.steps.map(\.status), [.done, .todo, .skipped])
        XCTAssertEqual(live.summary, "1 of 2 steps done, 1 skipped")
        XCTAssertNil(TurnChecklist(["steps": []]))
    }

    func testAPressSaysSoAndATypedMessageDoesNot() throws {
        func sent(_ request: TurnRequest) throws -> [String: Any]? { try JSONSerialization.jsonObject(with: request.body()) as? [String: Any] }
        let press = TurnRequest(message: "Do it", conversationId: "c", attachmentIds: nil, pressed: true)
        XCTAssertEqual(try sent(press)?["pressed"] as? Bool, true)
        XCTAssertEqual(press.withFreshRequestId().pressed, true)
        XCTAssertNil(try sent(TurnRequest(message: "Do it", conversationId: "c", attachmentIds: nil))?["pressed"])
    }
}
