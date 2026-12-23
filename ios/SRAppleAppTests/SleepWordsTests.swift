import XCTest
@testable import SRAppleApp

final class SleepWordsTests: XCTestCase {
    func testTheHubsHoursAreSpacedLikeTheRest() {
        XCTAssertEqual(SleepWords.spaced("7h24m"), "7h 24m")
        XCTAssertEqual(SleepWords.spaced("3h08m"), "3h 8m")
        XCTAssertEqual(SleepWords.spaced("8h00m"), "8h 0m")
        XCTAssertEqual(SleepWords.spaced("40m"), "40m")
        XCTAssertEqual(SleepWords.spaced("7h 24m"), "7h 24m")
        XCTAssertEqual(SleepWords.spaced("7h"), "7h")
        XCTAssertEqual(SleepWords.spaced("—"), "—")
    }

    func testANightAndAWeek() {
        XCTAssertEqual(SleepWords.day("2026-12-23"), "Wed 23 Dec")
        XCTAssertEqual(SleepWords.day("last week"), "last week")
        XCTAssertEqual(SleepWords.hours(7.08), "7h 5m")
        XCTAssertEqual(SleepWords.hours(nil), "—")
        XCTAssertEqual(SleepWords.hours(0), "—")
        XCTAssertEqual(SleepWords.night("2026-12-23", score: 78, watch: "5h 27m"), "Wed 23 Dec. Scored 78%. The Watch had 5h 27m")
        XCTAssertEqual(SleepWords.night("2026-12-23", score: nil, watch: nil), "Wed 23 Dec. Nothing from the Watch")
        XCTAssertEqual(SleepWords.row("2026-12-23", strap: 7.4, watch: 7.25, score: 86), "Wed 23 Dec. Strap 7h 24m, Watch 7h 15m, scored 86 percent")
        XCTAssertEqual(SleepWords.row("2026-12-20", strap: 7, watch: nil, score: nil), "Sun 20 Dec. Strap 7h, Watch nothing")
    }

    func testTheSentenceWithoutTheMeasure() {
        XCTAssertEqual(SleepWords.lastNight("5h36m", score: 78).spoken, "You slept 5h 36m last night, scored 78%.")
        XCTAssertEqual(SleepWords.lastNight("5h36m", score: nil).spoken, "You slept 5h 36m last night.")
        XCTAssertEqual(SleepWords.lastNight(nil, score: nil).spoken, "No night yet. One appears here once the strap or the Watch has synced it.")
    }

    func testAPairAloud() {
        XCTAssertEqual(SleepWords.vital("Resting HR", strap: "52 bpm, vs 52 baseline", watch: nil, words: "Usually level"),
                       "Resting HR. Strap, 52 bpm, vs 52 baseline. Watch, no reading. Usually level")
    }
}
