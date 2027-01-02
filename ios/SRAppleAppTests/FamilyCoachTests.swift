import XCTest
@testable import SRAppleApp

/// Invented figures, all of them.
final class FamilyCoachTests: XCTestCase {
    private var london: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/London")!; return c }
    private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    func testANightIsCountedOnceAndFiledUnderItsMorning() {
        let asleep = [
            (start: at("2030-06-10T21:30:00Z"), end: at("2030-06-10T22:30:00Z")),   // before midnight, still tomorrow's
            (start: at("2030-06-10T22:00:00Z"), end: at("2030-06-11T05:30:00Z")),   // the Watch, over the top of it
            (start: at("2030-06-08T23:00:00Z"), end: at("2030-06-09T06:00:00Z")),
            (start: at("2030-05-01T23:00:00Z"), end: at("2030-05-02T06:00:00Z")),   // too long ago
        ]
        XCTAssertEqual(FamilyCoachSums.nights(asleep, days: 4, now: at("2030-06-12T09:00:00Z"), calendar: london), [7, nil, 8, nil])
    }

    func testSayingItAgainKeepsTheRestAndNeverLowersAFlag() {
        var kept = FamilyCoachKept(profile: CoachProfile(cleared: "2030-06-01"))
        var first = CoachLog.morning
        (first.energy, first.pain, first.limp, first.flag) = (2, 4, true, true)
        kept.say(first, day: "2030-06-12")
        XCTAssertNil(kept.profile?.cleared, "a new flag takes back any clearing")
        var second = CoachLog.morning
        (second.legs, second.flag) = (5, false)
        kept.say(second, day: "2030-06-12")
        XCTAssertEqual(kept.logs.count, 1)
        XCTAssertEqual(kept.logs[0].log.energy, 2)
        XCTAssertEqual(kept.logs[0].log.legs, 5)
        XCTAssertEqual(kept.logs[0].log.limp, true)
        XCTAssertEqual(kept.logs[0].log.flag, true)
        kept.say(second, day: "2030-06-13")
        XCTAssertEqual(kept.logs.count, 2)
    }

    func testACheckInIsInTheSitesShape() throws {
        var log = CoachLog.morning
        log.energy = 4
        let one = FamilyCoachLog(day: "2030-06-12", log: log), data = try JSONEncoder().encode(one)
        let plain = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(plain["day"] as? String, "2030-06-12")
        XCTAssertEqual(plain["kind"] as? String, "morning")
        XCTAssertEqual(plain["energy"] as? Int, 4)
        XCTAssertEqual(try JSONDecoder().decode(FamilyCoachLog.self, from: data), one)
    }

    func testAMissingDayIsSentAsOne() throws {
        let sent = FamilyCoachSent(today: "2030-06-12", columns: ["steps": [1, nil, 3]])
        XCTAssertTrue(String(decoding: try JSONEncoder().encode(sent), as: UTF8.self).contains("[1,null,3]"))
    }

    // MARK: Against last year

    /// Two years of days: 8,000 every day last year and `now` every day this.
    private func days(upTo today: ReadWords.Day, now: Double, from: Int = 760) -> [Double?] {
        (1...from).reversed().map { ReadWords.Day(number: today.number - $0).year == today.year ? now : 8000 }
    }

    func testTheTargetIsLastYearsMonthAndAShareOnTop() throws {
        let today = ReadWords.Day(year: 2030, month: 6, day: 12), year = try XCTUnwrap(StepsYear(days(upTo: today, now: 8800), today: today, percent: 5))
        XCTAssertEqual(year.target, 8400)
        XCTAssertEqual(year.now, 8800)
        XCTAssertEqual(year.ahead ?? 0, 800 * 162, accuracy: 1)
        XCTAssertEqual(year.today(5000).detail, "3,400 to go")
        XCTAssertEqual(year.today(9000).detail, "Done, with 600 over")
        XCTAssertEqual(year.soFar?.detail, "10% up on last June, when you averaged 8,000")
        XCTAssertEqual(year.why(5), "Last June you averaged 8,000 a day. You\u{2019}re aiming for 5% more.")
        XCTAssertEqual(StepsYear(days(upTo: today, now: 8800), today: today, percent: 0)?.target, 8000)
    }

    func testTheFirstOfJanuaryHasATargetAndNothingToCompare() throws {
        let today = ReadWords.Day(year: 2030, month: 1, day: 1), year = try XCTUnwrap(StepsYear(days(upTo: today, now: 1), today: today, percent: 5))
        XCTAssertEqual(year.target, 8400)
        XCTAssertNil(year.now)
        XCTAssertNil(year.ahead)
    }

    func testAPhoneThatWasNotCountingLastYearHasNone() {
        let today = ReadWords.Day(year: 2030, month: 6, day: 12)
        XCTAssertNil(StepsYear(days(upTo: today, now: 9000, from: 200), today: today, percent: 5))
        XCTAssertNil(StepsYear([], today: today, percent: 5))
    }
}
