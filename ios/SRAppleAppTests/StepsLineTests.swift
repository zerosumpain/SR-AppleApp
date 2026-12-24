import XCTest
@testable import SRAppleApp

/// The Steps page in words, and the sums behind the day's climb.
final class StepsLineTests: XCTestCase {
    private func person(_ name: String, _ steps: Int, me: Bool = false, at: String? = nil, live: Bool = false) -> FamilyStepsPerson {
        FamilyStepsPerson(id: "f_\(name.lowercased())", name: name, steps: steps, rank: 0, me: me, updatedAt: at, live: live)
    }

    private func board(_ people: [FamilyStepsPerson], yesterday: FamilyStepsYesterday? = nil) -> FamilyStepsBoard {
        FamilyStepsBoard(day: "2026-12-23", people: FamilySteps.ranked(people), yesterday: yesterday)
    }

    private func said(_ people: [FamilyStepsPerson]) -> String { StepsLine.sentence(board(people)).spoken }

    // MARK: - The sentence

    func testItSaysWhereYouStandAndHowFarOff() {
        XCTAssertEqual(said([person("Sam", 11_204), person("Alex", 9_120, me: true), person("Kit", 3_020)]),
                       "You\u{2019}re 2nd of 3 with 9,120 steps, 2,084 behind Sam.")
        XCTAssertEqual(said([person("Sam", 11_204), person("Alex", 12_400, me: true)]), "You\u{2019}re in front with 12,400 steps, 1,196 ahead of Sam.")
    }

    func testLevelIsNeitherAheadNorBehind() {
        XCTAssertEqual(said([person("Sam", 9_120), person("Alex", 9_120, me: true), person("Kit", 10)]), "You\u{2019}re level with Sam in front, on 9,120 steps.")
        XCTAssertEqual(said([person("Sam", 11_204), person("Kit", 6_530), person("Alex", 6_530, me: true)]), "You\u{2019}re level with Kit in 2nd, on 6,530 steps.")
    }

    func testItNeverPraisesABoardWithNothingOnIt() {
        XCTAssertEqual(StepsLine.sentence(nil).spoken, "No steps on the board yet today. It fills in from each phone\u{2019}s Apple Health.")
        XCTAssertEqual(said([person("Sam", 0), person("Alex", 0, me: true)]), "Nobody has any steps on the board yet today.")
        XCTAssertEqual(said([person("Sam", 1_204), person("Alex", 0, me: true)]), "No steps yet today. Sam is in front with 1,204.")
        XCTAssertEqual(said([person("Alex", 1, me: true)]), "You\u{2019}ve walked 1 step so far today. Nobody else is on the board yet.")
        XCTAssertEqual(said([person("Sam", 1_204), person("Kit", 900)]), "Sam is in front with 1,204 steps. You\u{2019}re not on the board yet.")
    }

    // MARK: - The race

    func testEveryoneIsHeldAgainstTheLeader() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "UTC")), now = try XCTUnwrap(StepsLine.date("2026-12-23T14:24:00Z"))
        let race = StepsLine.race(board([person("Sam", 10_000, at: "2026-12-23T14:20:00.000Z"), person("Alex", 5_000, me: true, at: "2026-12-23T09:00:00Z", live: true),
                                         person("Robin", 2_500, at: "2026-12-23T09:12:00.000Z"), person("Kit", 2_500), person("Pat", 0)]), now: now, zone: zone)
        XCTAssertEqual(race.map(\.title), ["Sam", "You", "Robin", "Kit", "Pat"])
        XCTAssertEqual(race.map(\.share), [1, 0.5, 0.25, 0.25, 0])
        // An old count says when it is from; a live one never does.
        XCTAssertEqual(race.map(\.detail), ["1st", "2nd, live from this iPhone", "Joint 3rd, as of 09:12", "Joint 3rd", "Nothing yet"])
        XCTAssertEqual(race[2].spoken, "Robin, 2,500 steps. Joint 3rd, as of 09:12")
    }

    func testYesterdaysWinnerIsHeldAgainstYourOwnDay() {
        let sam = board([person("Sam", 10), person("Alex", 5, me: true)], yesterday: .init(leaderName: "Sam", steps: 14_210))
        XCTAssertEqual(StepsLine.yesterday(sam, mine: 9_120), .init(title: "Sam won yesterday", detail: "5,090 more than you", figure: "14,210"))
        // Their phone's day and this one's need not agree about who won.
        XCTAssertEqual(StepsLine.yesterday(sam, mine: 15_000)?.detail, nil)
        XCTAssertEqual(StepsLine.yesterday(sam, mine: nil)?.detail, nil)
        let mine = board([person("Sam", 10), person("Alex", 5, me: true)], yesterday: .init(leaderName: "Alex", steps: 14_210))
        XCTAssertEqual(StepsLine.yesterday(mine, mine: 9_120), .init(title: "You won yesterday", detail: nil, figure: "14,210"))
        XCTAssertNil(StepsLine.yesterday(board([]), mine: 9_120))
    }

    // MARK: - Lately

    /// A Wednesday.
    private let today = ReadWords.Day(year: 2026, month: 12, day: 23)

    /// Ninety days that go 9,000, 10,000, 11,000 and round again.
    private func quiet(_ last: [Double]) -> [Double?] {
        let before = (0..<(90 - last.count)).map { (i: Int) -> Double in 9_000 + Double(i % 3) * 1_000 }
        return StepsLine.days(before + last)
    }

    func testAWeekLikeTheOnesBeforeItIsLevel() throws {
        let stops = StepsLine.lately(quiet([]), today: today)
        XCTAssertEqual(stops.map(\.key), ["latest", "week", "ends"])
        let week = try XCTUnwrap(stops.first { $0.key == "week" })
        XCTAssertTrue(week.detail?.hasPrefix("Level with the four weeks before, ") ?? false, week.detail ?? "nothing")
        XCTAssertEqual(week.tone, .plain)
        XCTAssertEqual(week.trend?.values.count, 7)
    }

    func testABetterWeekSaysByHowMuchAndABadOneIsWatched() throws {
        let up = try XCTUnwrap(StepsLine.lately(quiet([Double](repeating: 14_000, count: 7)), today: today).first { $0.key == "week" })
        XCTAssertEqual(up.figure, "14,000")
        XCTAssertTrue(up.detail?.hasSuffix("more than the four weeks before") ?? false, up.detail ?? "nothing")
        XCTAssertEqual(up.tone, .good)
        let down = try XCTUnwrap(StepsLine.lately(quiet([Double](repeating: 4_000, count: 7)), today: today).first { $0.key == "week" })
        XCTAssertTrue(down.detail?.hasSuffix("fewer than the four weeks before") ?? false, down.detail ?? "nothing")
        XCTAssertEqual(down.tone, .watch)
    }

    func testADayWithNoStepsIsAPhoneLeftAtHome() throws {
        XCTAssertEqual(StepsLine.days([0, 5]).map { $0 ?? -1 }, [-1, 5])
        // Yesterday had none: it is not said to have been nothing.
        XCTAssertFalse(StepsLine.lately(quiet([9_000, 9_000, 0]), today: today).contains { $0.key == "latest" })
        XCTAssertTrue(StepsLine.lately([], today: today).isEmpty)
        XCTAssertTrue(StepsLine.lately([nil, nil, nil], today: today).isEmpty)
        // Three days in: yesterday, and nothing to hold it against.
        XCTAssertEqual(StepsLine.lately([8_000, 9_000, 7_500], today: today), [ReadStop(key: "latest", title: "Yesterday", figure: "7,500")])
    }

    func testTheFortnightsEndsAreNamedByDay() throws {
        let ends = try XCTUnwrap(StepsLine.lately(quiet([2_100, 9_500, 9_500, 9_500, 9_500, 9_500, 9_500, 9_500, 16_500, 9_500]), today: today).first { $0.key == "ends" })
        XCTAssertEqual(ends.detail, "16,500 on Monday, 2,100 on 13 December")
    }

    func testMonthsStartWhereThePhoneDoes() throws {
        let days: [Double?] = [Double?](repeating: nil, count: 300) + [Double?](repeating: 8_000, count: 65)
        let months = StepsLine.months(days, today: today)
        XCTAssertEqual(months.map(\.month), ["2026-10", "2026-11", "2026-12"])
        XCTAssertEqual(months.map(\.days), [13, 30, 22])
        XCTAssertEqual(months.last?.value, 8_000)
        XCTAssertNil(StepsLine.ends(months))
    }

    func testAWeekdayNeedsTwelveOfItself() {
        XCTAssertTrue(StepsLine.weekdays([Double?](repeating: 8_000, count: 80), today: today).isEmpty)
        // The day before a Wednesday is a Tuesday.
        let days: [Double?] = (0..<84).map { ($0 - 83) % 7 == 0 ? 12_000 : 8_000 }
        let week = StepsLine.weekdays(days, today: today)
        XCTAssertEqual(week.map(\.day), ReadWords.weekdays)
        XCTAssertEqual(week.map(\.value), [8_000, 12_000, 8_000, 8_000, 8_000, 8_000, 8_000])
        XCTAssertEqual(StepsLine.ends(week), "Most on Tuesdays at 12,000, fewest on Mondays at 8,000")
    }

    // MARK: - The climb

    /// 100 an hour from eight in the morning to eight at night, times `by`.
    private func day(_ by: Double = 1) -> [Double] { (0..<24).map { (8..<20).contains($0) ? 100 * by : 0 } }

    /// The same, with nothing yet in the hours from `hour` on.
    private func soFar(_ hour: Int, _ by: Double = 1) -> [Double] { day(by).enumerated().map { $0.offset < hour ? $0.element : 0 } }

    func testTheDayClimbsAndNeverComesDown() {
        let climb = StepsClimb(today: day(), at: 14.5, count: 0, past: [])
        XCTAssertEqual(climb.now.first, .init(hour: 0, value: 0))
        XCTAssertEqual(climb.now.map(\.value), climb.now.map(\.value).sorted())
        // Six whole hours, and the one running as the phone has it so far.
        XCTAssertEqual(climb.reached, 700)
        XCTAssertEqual(climb.at, 14.5)
        XCTAssertTrue(climb.usual.isEmpty)
        XCTAssertNil(climb.ahead)
        XCTAssertNil(climb.stop)
        XCTAssertNil(climb.against)
    }

    func testThePageHasOneFigureForToday() {
        // The board, or the Watch, knows of more than the hours do.
        XCTAssertEqual(StepsClimb(today: soFar(14), at: 14, count: 812, past: []).reached, 812)
        XCTAssertEqual(StepsClimb(today: soFar(14), at: 14, count: 12, past: []).reached, 600)
    }

    func testMidnightIsNowAndWhatIsUsuallyLeft() throws {
        let past = (0..<20).map { day(1 + Double($0 % 5) * 0.1) }, climb = StepsClimb(today: soFar(14, 2), at: 14, count: 0, past: past)
        let ahead = try XCTUnwrap(climb.ahead)
        XCTAssertEqual(climb.reached, 1_200)
        // Six hours left of a day that is usually 120 an hour, 100 to 140.
        XCTAssertEqual(ahead.value, 1_920, accuracy: 0.001)
        XCTAssertEqual(ahead.low, 1_800, accuracy: 0.001)
        XCTAssertEqual(ahead.high, 2_040, accuracy: 0.001)
        XCTAssertEqual(climb.against, "480 more than usual by this time")
        XCTAssertEqual(climb.stop?.detail, "Between 1,800 and 2,000, if the rest of today goes as your last 20 days have")
        XCTAssertEqual(climb.stop?.figure, "1,900")
        XCTAssertEqual(StepsClimb(today: soFar(14, 1.2), at: 14, count: 0, past: past).against, "About your usual by this time")
    }

    /// To the nearest hundred, but nobody ends a day with fewer than they have.
    func testMidnightIsNeverFewerThanNow() {
        // Half of them with nothing after eight, and half with a late walk home.
        let past = (0..<20).map { index in day().enumerated().map { $0.offset == 23 && index % 2 == 0 ? 400 : $0.element } }
        let late = StepsClimb(today: soFar(23), at: 22.9, count: 9_140, past: past)
        XCTAssertEqual(late.reached, 9_140)
        XCTAssertEqual(late.stop?.figure, "9,300")
        XCTAssertEqual(late.stop?.detail, "Between 9,140 and 9,500, if the rest of today goes as your last 20 days have")
        // And where there is never anything left to add, it says so.
        let done = StepsClimb(today: soFar(23), at: 22.9, count: 9_140, past: (0..<20).map { _ in day() })
        XCTAssertEqual(done.stop?.figure, "9,140")
        XCTAssertEqual(done.stop?.detail, "About what you have now, if the rest of today goes as your last 20 days have")
    }

    func testAFewDaysAreNotAUsual() {
        XCTAssertNil(StepsClimb(today: day(), at: 14, count: 0, past: [[Double]](repeating: day(), count: 13)).ahead)
        XCTAssertNotNil(StepsClimb(today: day(), at: 14, count: 0, past: [[Double]](repeating: day(), count: 14)).ahead)
        // A day nobody carried the phone is not one of them.
        let left = [[Double]](repeating: day(), count: 13) + [[Double](repeating: 0, count: 24)]
        XCTAssertNil(StepsClimb(today: day(), at: 14, count: 0, past: left).ahead)
    }

    func testTheEndsOfADayHoldUp() {
        let past = [[Double]](repeating: day(), count: 60)
        let start = StepsClimb(today: [], at: 0, count: 0, past: past)
        XCTAssertEqual(start.now, [.init(hour: 0, value: 0)])
        XCTAssertEqual(start.ahead?.value, 1_200)
        XCTAssertTrue(start.drawable)
        XCTAssertEqual(start.days, 56)
        let end = StepsClimb(today: day(), at: 24, count: 0, past: past)
        XCTAssertEqual(end.reached, 1_200)
        XCTAssertNil(end.ahead)
        XCTAssertEqual(end.across, 1)
        XCTAssertFalse(StepsClimb(today: [], at: 9, count: 0, past: []).drawable)
    }

    func testAFingerReadsTodayAndThenTheUsual() {
        let climb = StepsClimb(today: soFar(14, 2), at: 14, count: 0, past: [[Double]](repeating: day(), count: 60))
        XCTAssertEqual(climb.reading(nil), .init(figure: "1,200", when: "so far today", note: "600 more than usual by this time"))
        XCTAssertEqual(climb.reading(10.04), .init(figure: "400", when: "by 10:00", note: "Usually 200 by then"))
        XCTAssertEqual(climb.reading(9.5), .init(figure: "300", when: "by 09:30", note: "Usually 150 by then"))
        XCTAssertEqual(climb.reading(18), .init(figure: "1,000", when: "by 18:00, usually"))
        XCTAssertEqual(climb.reading(30), .init(figure: "1,200", when: "by midnight, usually"))
        XCTAssertEqual(climb.spoken, "1,200 steps by 14:00. 600 more than usual by this time. By midnight, 1,800. "
            + "If the rest of today goes as your last eight weeks have")
    }

    // MARK: - The demo's

    func testTheDemosHoursComeToItsDay() {
        for seed in 0..<20 {
            let hours = ReadDemo.hours(9_120, seed: seed)
            XCTAssertEqual(hours.count, 24)
            XCTAssertEqual(hours.reduce(0, +), 9_120, accuracy: 0.01)
        }
        let soFar = ReadDemo.hours(9_120, seed: 7, until: 13.5)
        XCTAssertEqual(soFar.reduce(0, +), 9_120, accuracy: 0.01)
        XCTAssertEqual(soFar.suffix(10), ArraySlice([Double](repeating: 0, count: 10)))
        XCTAssertEqual(ReadDemo.hours(9_120, seed: 7, until: 2.5).prefix(4).map { $0.rounded() }, [3_040, 3_040, 3_040, 0])
    }
}
