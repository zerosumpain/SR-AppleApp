import XCTest
@testable import SRAppleApp

final class KeynoteTalkTests: XCTestCase {
    private func decode(_ json: String) throws -> KeynoteTalk {
        try JSONDecoder().decode(KeynoteTalk.self, from: Data(json.utf8))
    }

    func testReadsALiveTalk() throws {
        let t = try decode("""
        {"live":true,"slug":"my-case","deck":"k1","title":"The talk","seq":41,"slide":4,"slides":12,"down":2,
         "proof":false,"heading":"The detail","notes":"Tell the story.","cues":["Say the number"],
         "startedAt":1796000000000,"minutes":20,"traditional":true,"canBack":true,"canNext":false}
        """)
        XCTAssertTrue(t.live)
        XCTAssertEqual(t.seq, 41)
        XCTAssertEqual(KeynoteWords.place(t), "4 / 12 · 2 down")
        XCTAssertEqual(t.cues, ["Say the number"])
        XCTAssertFalse(t.canNext)
        XCTAssertEqual(KeynoteWords.clock(t, now: Date(timeIntervalSince1970: 1_796_000_187)), "3:07 / 20:00")
        XCTAssertEqual(KeynoteWords.body(t).text, "Tell the story.")
    }

    func testNoTalkAndMissingFields() throws {
        XCTAssertFalse(try decode(#"{"live":false}"#).live)
        // Live but naming no talk can't be driven.
        XCTAssertFalse(try decode(#"{"live":true,"slide":2}"#).live)
        let t = try decode(#"{"live":true,"slug":"a","deck":"b","slide":1,"slides":3,"proof":true,"heading":"Hello","notes":"  "}"#)
        XCTAssertEqual(KeynoteWords.place(t), "1 / 3 · proof")
        XCTAssertEqual(KeynoteWords.body(t).text, "Hello")
        XCTAssertFalse(KeynoteWords.body(t).isNotes)
        XCTAssertEqual(KeynoteWords.clock(t, now: Date()), "")
        XCTAssertNil(t.minutes)
    }

    func testNotesShrinkAsTheyGrow() {
        XCTAssertGreaterThan(KeynoteWords.noteSize("Short"), KeynoteWords.noteSize(String(repeating: "word ", count: 100)))
    }
}
