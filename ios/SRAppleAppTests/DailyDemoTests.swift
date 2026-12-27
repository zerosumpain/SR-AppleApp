import XCTest
@testable import SRAppleApp

final class DailyDemoTests: XCTestCase {
    func testTheDemoMarksALetterOnlyAsOftenAsItIsThere() {
        XCTAssertEqual(DailyDemo.marks("plant", answer: "plant"), Array(repeating: "correct", count: 5))
        XCTAssertEqual(DailyDemo.marks("allay", answer: "plant"), ["present", "correct", "absent", "absent", "absent"])
    }

    func testTheDemoDayDecodesBeforeAndAfter() throws {
        let demo = DailyDemo()
        let before = try JSONDecoder().decode(DailyGame.self, from: Data(try XCTUnwrap(demo.route(method: "GET", body: nil, date: Date())).utf8))
        XCTAssertFalse(before.word.done)
        XCTAssertNil(before.others[0].marks)
        _ = demo.route(method: "POST", body: Data(#"{"action": "vote", "for": "p_sam"}"#.utf8), date: Date())
        let after = try JSONDecoder().decode(DailyGame.self, from: Data(try XCTUnwrap(
            demo.route(method: "POST", body: Data(#"{"action": "guess", "word": "plant"}"#.utf8), date: Date())).utf8))
        XCTAssertTrue(after.word.solved)
        XCTAssertEqual(after.others[0].marks?.count, 3)
        XCTAssertEqual(after.question.tally?.first?.votes, 3)
    }
}
