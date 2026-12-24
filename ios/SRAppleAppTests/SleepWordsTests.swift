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
        // And in the middle of what the site says.
        XCTAssertEqual(SleepWords.spaced("Average actual sleep 7h14m against 7h50m fresh need; 6 of 7 nights below it."),
                       "Average actual sleep 7h 14m against 7h 50m fresh need; 6 of 7 nights below it.")
        XCTAssertEqual(SleepWords.spaced("the sleep midpoint has slid 1h01m later."), "the sleep midpoint has slid 1h 1m later.")
        XCTAssertEqual(SleepWords.spaced("circadian drift +1.0h → under 1h, 15h10min"), "circadian drift +1.0h → under 1h, 15h10min")
    }

    func testANightAndAWeek() {
        XCTAssertEqual(SleepWords.day("2026-12-23"), "Wed 23 Dec")
        XCTAssertEqual(SleepWords.day("last week"), "last week")
        XCTAssertEqual(SleepWords.hours(7.08), "7h 5m")
        XCTAssertEqual(SleepWords.hours(nil), "—")
        XCTAssertEqual(SleepWords.hours(0), "—")
        XCTAssertEqual(SleepWords.night("2026-12-23", score: 78, watch: "5h 27m"), "Wed 23 Dec. Scored 78%. The Watch had 5h 27m")
        XCTAssertEqual(SleepWords.night("2026-12-23", score: nil, watch: nil), "Wed 23 Dec. Nothing from the Watch")
        XCTAssertEqual(SleepWords.row("2026-12-23", strap: 7.4, watch: 7.25, score: 86), "Wed 23 Dec. Strap 7h 24m, Watch 7h 15m, scored 86%")
        XCTAssertEqual(SleepWords.row("2026-12-20", strap: 7, watch: nil, score: nil), "Sun 20 Dec. Strap 7h, Watch nothing")
    }

    func testTheSentenceWithoutTheMeasure() {
        let today = ReadWords.Day(year: 2026, month: 12, day: 23)
        XCTAssertEqual(SleepWords.lastNight("5h36m", on: "2026-12-23", score: 78, today: today).spoken, "You slept 5h 36m last night, scored 78%.")
        XCTAssertEqual(SleepWords.lastNight("5h36m", on: nil, score: nil, today: today).spoken, "You slept 5h 36m last night.")
        XCTAssertEqual(SleepWords.lastNight("7h24m", on: "2026-12-22", score: 86, today: today).spoken, "You slept 7h 24m on the night to Tue 22 Dec, scored 86%.")
        XCTAssertEqual(SleepWords.lastNight(nil, on: nil, score: nil, today: today).spoken, "No night yet. One appears here once the strap or the Watch has synced it.")
    }

    /// Before the strap has synced, the newest night is not last night.
    func testWhichNightItWas() {
        let today = ReadWords.Day(year: 2027, month: 1, day: 1)
        XCTAssertEqual(SleepWords.title("2027-01-01", today: today), "Last night")
        XCTAssertEqual(SleepWords.title("2026-12-31", today: today), "Yesterday morning")
        XCTAssertEqual(SleepWords.title("2026-12-29", today: today), "3 days ago")
        XCTAssertEqual(SleepWords.title("", today: today), "Last night")
    }

    func testAPairAloud() {
        XCTAssertEqual(SleepWords.vital("Resting HR", strap: "52 bpm, vs 52 baseline", watch: nil, words: "Usually level"),
                       "Resting HR. Strap, 52 bpm, vs 52 baseline. Watch, no reading. Usually level")
    }

    /// At the largest text a night's hours are never left on one line with
    /// their minutes on the next.
    func testANightKeepsItsHoursWithTheirMinutes() {
        XCTAssertEqual(SleepWords.had(strap: 7.4, watch: 7.25, score: 86).heldTogether,
                       "Strap 7h\u{00A0}24m, Watch 7h\u{00A0}15m, scored 86%")
        XCTAssertEqual(SleepWords.had(strap: 7, watch: nil, score: nil).heldTogether, "Strap 7h, Watch nothing")
    }
}
