import XCTest
@testable import SRAppleApp

/// The pages about outings and segments, from what this phone already has.
/// Every figure here is made up.
final class OutingLineTests: XCTestCase {
    private var run: OutingLine.Outing {
        .init(sport: "run", metres: 7423, seconds: 2470, pace: 332.7, day: "Tue 22 Dec")
    }

    // MARK: - Words

    func testOneOutingInASentence() {
        XCTAssertEqual(OutingLine.sentence(run).spoken, "A 7.42 km run in 41:10, at 5:33 /km.")
        var ride = OutingLine.Outing(sport: "ride", metres: 32_180, seconds: 4050, pace: 125.9, paced: false)
        XCTAssertEqual(OutingLine.sentence(ride).spoken, "A 32.2 km ride in 1:07:30, at 28.6 km/h.")
        ride.note = "Longest this month"
        XCTAssertEqual(OutingLine.sentence(ride).runs.last, .init(" Longest this month.", .good))
        XCTAssertEqual(OutingLine.sentence(.init(sport: "yoga", seconds: 1800)).spoken, "An outing of 30:00.")
    }

    func testARowInTheLog() {
        XCTAssertEqual(OutingLine.detail(run), "Tue 22 Dec. 41:10 at 5:33 /km")
        XCTAssertEqual(OutingLine.figure(run), "7.42 km")
        let still = OutingLine.Outing(sport: "swim", seconds: 1800, day: "Mon 21 Dec")
        XCTAssertEqual(OutingLine.detail(still), "Mon 21 Dec", "how long is already at the right")
        XCTAssertEqual(OutingLine.figure(still), "30:00")
    }

    func testAWeekAndAMonth() {
        XCTAssertEqual(OutingLine.week(outings: 5, km: 42.1, minutes: 268).spoken, "Five outings this week, 42.1 km in 4h 28m.")
        XCTAssertEqual(OutingLine.week(outings: 0, km: 0, minutes: 0).spoken, "Nothing recorded in the last seven days.")
        XCTAssertEqual(OutingLine.week(outings: 1, km: 0, minutes: 30).spoken, "One outing this week in 30m.")
        XCTAssertEqual(OutingLine.log(month: "December", tally: .init(outings: 12, km: 84.2), whole: true).spoken, "12 outings in December, 84.2 km.")
        XCTAssertEqual(OutingLine.log(month: "December", tally: .init(outings: 1, km: 7.423, furthest: run), whole: true, sport: "run").spoken,
                       "One run in December, 7.4 km.", "one is its own furthest")
        // Older pages are still to come: a half-loaded total would be wrong.
        XCTAssertEqual(OutingLine.log(month: "December", tally: .init(outings: 30, km: 200), whole: false).spoken, "Every outing, newest first.")
    }

    /// The Activities page adds up what was recorded, so the log does too: one
    /// month with two totals would look like a mistake in one of them.
    func testWhatThePhoneCaughtIsInTheListAndNotTheTotal() {
        let ride = OutingLine.Outing(sport: "ride", metres: 40_100, seconds: 5156), stray = OutingLine.Outing(sport: "walk", metres: 90_000, seconds: 900)
        let tally = OutingLine.tally([(run, false), (ride, false), (stray, true)])
        XCTAssertEqual(tally.outings, 2)
        XCTAssertEqual(tally.km, 47.523, accuracy: 0.001)
        XCTAssertEqual(tally.furthest, ride)
        XCTAssertEqual(tally.caught, 1)
        XCTAssertEqual(OutingLine.log(month: "December", tally: tally, whole: true).spoken, "Two outings in December, 47.5 km. The furthest was a ride of 40.1 km.")
        XCTAssertEqual(OutingLine.log(month: "December", tally: OutingLine.tally([(run, false), (run, false)]), whole: true, sport: "run").spoken,
                       "Two runs in December, 14.8 km. The furthest was 7.42 km.")
        XCTAssertEqual(OutingLine.heading("December 2026", tally), "December 2026, two outings, 47.5 km, and 1 the phone caught by itself")
        XCTAssertEqual(OutingLine.heading("December 2026", .init(outings: 12, km: 84.2)), "December 2026, 12 outings, 84.2 km")
        XCTAssertEqual(OutingLine.heading("December 2026", OutingLine.tally([(stray, true), (stray, true)])), "December 2026, 2 the phone caught by itself")
    }

    func testABestIsNamedLikeEverythingElse() {
        XCTAssertEqual(OutingLine.record("Longest Run"), "Longest run")
        XCTAssertEqual(OutingLine.record("Fastest 5K"), "Fastest 5K")
        XCTAssertEqual(OutingLine.record("Most Elevation"), "Most elevation")
    }

    func testWhatItIsWorthElsewhere() throws {
        let worth = try JSONDecoder().decode([OutingRead.Worth].self, from: Data(#"""
        [{"title":"5 km","figure":"24:10"},{"title":"10 km","figure":"50:21"},{"title":"Half marathon","figure":"1:51:10"}]
        """#.utf8))
        XCTAssertEqual(OutingLine.worth(worth), "The same effort is worth 24:10 over 5 km, 50:21 over 10 km and 1:51:10 over a half marathon.")
        XCTAssertNil(OutingLine.worth([]))
        XCTAssertEqual(OutingLine.day("2026-08-03"), "3 August 2026")
    }

    // MARK: - Segments

    func testWhatIsSaidOfSegmentsWithoutTheSite() {
        XCTAssertEqual(OutingLine.segments(quicker: 12, slower: 9, of: 100).spoken, "Of your last 100 segments, 12 are getting quicker and 9 slower.")
        XCTAssertEqual(OutingLine.segments(quicker: 1, slower: 0, of: 5).spoken, "Of your last 5 segments, 1 is getting quicker and 0 slower.")
        XCTAssertEqual(OutingLine.segments(quicker: 0, slower: 0, of: 5).spoken, "None of your last 5 segments is moving either way.")
        XCTAssertTrue(OutingLine.segments(quicker: 0, slower: 0, of: 0).spoken.hasPrefix("No segments yet"))
        XCTAssertEqual(OutingLine.segment(goes: 15, best: 172).spoken, "Covered 15 times, with a best of 2:52.")
        XCTAssertEqual(OutingLine.segment(goes: 1, best: 172).spoken, "Covered once, in 2:52.")
        XCTAssertEqual(OutingLine.segment(goes: 0, best: nil).spoken, "Nothing timed on this one yet.")
    }

    func testABestWithinReach() {
        XCTAssertEqual(OutingLine.reach("pb 36d \u{00B7} 7 efforts", best: 172), "Your best is 2:52, set 36 days ago, 7 goes")
        XCTAssertEqual(OutingLine.reach("pb 0d \u{00B7} 1 effort", best: nil), "Set today, 1 go")
        XCTAssertEqual(OutingLine.reach("a hill", best: nil), "A hill", "words this build has not met are kept as they are")
        XCTAssertNil(OutingLine.reach(nil, best: nil))
    }

    func testAYearOfGoesIsQuickerUpwards() throws {
        let years = try JSONDecoder().decode([SegmentRead.Year].self, from: Data(#"""
        [{"year":"2024","best":180,"middle":200,"efforts":9},{"year":"2025","best":172,"middle":190.4,"efforts":1}]
        """#.utf8))
        let columns = OutingLine.years(years)
        XCTAssertGreaterThan(columns.columns[1].value ?? 0, columns.columns[0].value ?? 0)
        XCTAssertEqual(columns.spoken(columns.columns[0]), "2024, 9 goes, 3:20 in the middle and 3:00 at best")
        XCTAssertEqual(columns.columns[1].short, "3:10")
        XCTAssertEqual(columns.columns[1].name, "2025, one go")
    }

    // MARK: - Zones

    func testTheRingIsAllTheTimeThereWas() {
        let parts = OutingZones.parts([(zone: 3, seconds: 1200), (zone: 1, seconds: 300), (zone: 4, seconds: 480), (zone: 5, seconds: 0), (zone: 2, seconds: 5)])
        XCTAssertEqual(parts.map(\.zone), [1, 2, 3, 4], "easiest first, and none that was not there")
        XCTAssertEqual(parts.first?.from, 0)
        XCTAssertLessThanOrEqual(parts.last?.to ?? 2, 1)
        for (a, b) in zip(parts, parts.dropFirst()) { XCTAssertGreaterThan(b.from, a.to) }
        XCTAssertGreaterThan(parts[1].to - parts[1].from, 0.01, "five seconds still show")
        XCTAssertEqual(OutingZones.words(parts), "Mostly steady, with 8m hard or harder")
        XCTAssertEqual(OutingZones.words(OutingZones.parts([(zone: 2, seconds: 900)])), "Mostly easy")
        XCTAssertTrue(OutingZones.parts([(zone: 2, seconds: 0)]).isEmpty)
        XCTAssertNil(OutingZones.words([]))
    }

    // MARK: - Splits

    func testSplitsAreQuickerUpwards() {
        let columns = OutingSplits.columns([
            .init(metres: 1000, pace: 340, climb: 4), .init(metres: 1000, pace: 312, climb: 0),
            .init(metres: 1000, pace: nil, climb: nil), .init(metres: 420, pace: 300, climb: 1), .init(metres: 90, pace: 280, climb: 0),
        ], paced: true)
        XCTAssertEqual(columns.columns.map(\.id), ["1", "2", "4"], "a scrap at the end has no pace worth drawing")
        XCTAssertGreaterThan(columns.columns[1].value ?? 0, columns.columns[0].value ?? 0)
        XCTAssertEqual(columns.columns.map(\.lit), [false, true, false], "quickest of the whole ones")
        XCTAssertEqual(OutingSplits.words(columns), "Quickest was the 2nd, at 5:12")
        XCTAssertEqual(columns.spoken(columns.columns[2]), "The last 420 m, 5:00")
        XCTAssertEqual(OutingSplits.columns([.init(metres: 1000, pace: 120, climb: nil)], paced: false).columns.first?.said, "30.0 km/h")
        XCTAssertEqual(OutingSplits.words(OutingSplits.columns([.init(metres: 1000, pace: 131, climb: nil), .init(metres: 1000, pace: 140, climb: nil)], paced: false)),
                       "Quickest was the 1st, at 27.5 km/h")
        XCTAssertEqual([1, 2, 3, 4, 11, 12, 21, 103].map(OutingSplits.ordinal), ["1st", "2nd", "3rd", "4th", "11th", "12th", "21st", "103rd"])
    }

    // MARK: - Along a route

    func testAFlatWalkIsNotAMountainRange() {
        let level = (0..<600).map { (i: Int) -> (x: Double, y: Double) in (x: Double(i) / 100, y: 20 + Double(i % 3)) }
        let flat = ReadTrace(level, along: .km, up: .metres, least: 40)
        XCTAssertGreaterThan(flat.y.top - flat.y.floor, 40)
        XCTAssertLessThanOrEqual(flat.dots.count, 302)
        XCTAssertEqual(flat.dots.last?.x, 5.99, "the end of the route is kept")
        XCTAssertEqual(flat.nearest(3.004)?.x ?? 0, 3, accuracy: 0.02)
        let beats = ReadTrace([(x: 0, y: 90), (x: 750, y: 148)], along: .duration, up: .bpm, level: 131)
        XCTAssertEqual(beats.spoken(beats.dots[1]), "148 bpm at 12:30")
        XCTAssertFalse(ReadTrace([], along: .km, up: .metres).drawable)
    }

    // MARK: - A segment's efforts

    private func efforts(_ seconds: [Double], every days: Int, from year: Int = 2022) -> EffortsPicture {
        let first = ReadWords.Day(year: year, month: 3, day: 1).number
        return EffortsPicture(seconds.enumerated().map { (id: $0.offset, day: ReadWords.Day(number: first + $0.offset * days), seconds: $0.element) }.shuffled())
    }

    func testTheLineIsTheBestThereHadBeen() {
        let picture = efforts([240, 250, 230, 236, 221, 229], every: 200)
        XCTAssertEqual(picture.goes.map(\.best), [240, 240, 230, 230, 221, 221])
        XCTAssertEqual(picture.goes.filter(\.record).map(\.seconds), [240, 230, 221])
        XCTAssertGreaterThan(picture.goes[4].up, picture.goes[1].up, "quicker is higher")
        XCTAssertEqual(picture.years.map(\.text), ["2023", "2024"])
        XCTAssertEqual(picture.reading(picture.goes[5]).note, "The best by then was 3:41")
        XCTAssertEqual(picture.reading(picture.goes[4]).figure, "3:41")
        XCTAssertNil(picture.note)
    }

    func testALoadIsExplainedOnce() {
        XCTAssertEqual(OutingLine.against("Against 116 runs of about this distance", load: false),
                       "Against 116 runs of about this distance. The darker stretch is the middle half of them.")
        XCTAssertTrue(OutingLine.against("Against 116 runs", load: true).hasSuffix("Load is the minutes, counting for more the harder your heart was working."))
    }

    /// Three laps on one day, and then the next week.
    func testGoesOnOneDayKeepTheirOrderAndTheirOwnPlace() {
        let day = ReadWords.Day(year: 2026, month: 12, day: 12), week = ReadWords.Day(year: 2026, month: 12, day: 19)
        let picture = EffortsPicture([(id: 1, day: day, seconds: 260), (id: 2, day: day, seconds: 250), (id: 3, day: day, seconds: 245), (id: 4, day: week, seconds: 250)])
        XCTAssertEqual(picture.goes.map(\.id), [1, 2, 3, 4])
        XCTAssertEqual(picture.goes.map(\.best), [260, 250, 245, 245])
        XCTAssertEqual(picture.goes.map { picture.nearest($0.at)?.id }, [1, 2, 3, 4], "a finger can be on each of them")
        XCTAssertEqual(Set(picture.goes.map(\.at)).count, 4)
        XCTAssertTrue(picture.goes.allSatisfy { $0.at >= Double(picture.from) && $0.at <= picture.to })
        let laps = EffortsPicture([(id: 1, day: day, seconds: 260), (id: 2, day: day, seconds: 250)])
        XCTAssertGreaterThanOrEqual(laps.to, laps.last?.at ?? .infinity, "the last of them is on the picture")
    }

    /// The site sends the last hundred of a busy one, unless it sends them all.
    func testTheLastHundredAreNotAllThereHaveBeen() {
        let first = ReadWords.Day(year: 2026, month: 1, day: 1).number
        let goes = (0..<100).map { (id: $0, day: ReadWords.Day(number: first + $0), seconds: Double(300 - $0 % 7)) }
        let some = EffortsPicture(goes, cut: 100), all = EffortsPicture(goes)
        XCTAssertEqual(all.reading(all.goes[0]).note, "The best there had been")
        XCTAssertEqual(some.reading(some.goes[0]).note, "The best of the last 100 by then")
        XCTAssertEqual(some.reading(some.goes[8]).note, "The best of the last 100 by then was 4:54")
        XCTAssertNil(OutingLine.otherBike(0))
        XCTAssertEqual(OutingLine.otherBike(1), "One more was on the other bike, and is left out here.")
        XCTAssertEqual(OutingLine.otherBike(12), "12 more were on the other bike, and are left out here.")
    }

    func testStandingAtTheLightsDoesNotSquashTheRest() {
        let picture = efforts([240, 250, 230, 236, 221, 2400], every: 20, from: 2026)
        XCTAssertEqual(picture.outside, 1)
        XCTAssertEqual(picture.note, "1 slower one falls outside the picture.")
        XCTAssertLessThan(-picture.scale.floor, 400)
        XCTAssertFalse(picture.years.isEmpty, "a segment new this year is told by its months")
        XCTAssertFalse(efforts([240], every: 1).drawable)
    }

    func testAPressOnTheRingIsForTheStretchUnderIt() throws {
        // Easy for a quarter, steady for a half, hard for a quarter, round from the top.
        let parts = OutingZones.parts([(zone: 2, seconds: 300), (zone: 3, seconds: 600), (zone: 4, seconds: 300)])
        XCTAssertEqual(OutingZones.part(atX: 0.32, y: -0.32, of: parts)?.zone, 2)
        XCTAssertEqual(OutingZones.part(atX: 0, y: 0.45, of: parts)?.zone, 3)
        XCTAssertEqual(OutingZones.part(atX: -0.32, y: -0.32, of: parts)?.zone, 4)
        XCTAssertNotNil(OutingZones.part(atX: 0.45, y: 0, of: parts), "in the gap it's one or the other")
        XCTAssertNil(OutingZones.part(atX: 0.05, y: 0.1, of: parts), "the route, and not the ring")
        XCTAssertNil(OutingZones.part(atX: 0.32, y: -0.32, of: []))
        XCTAssertEqual(OutingZones.share(parts[1], of: parts), "50% of the time")
        XCTAssertEqual(OutingZones.band(3), "70 to 80% of your top heart rate")
        XCTAssertEqual(OutingZones.band(5), "Over 90% of your top heart rate")
    }

    func testWhoElseWasOnIt() {
        func one(_ name: String, _ share: Double) -> OutingCompany.Person { .init(name: name, share: share) }
        XCTAssertNil(OutingCompany.words([]))
        XCTAssertEqual(OutingCompany.title("walk"), "A group walk")
        XCTAssertEqual(OutingCompany.words([one("Sam", 1), one("Alex", 0.9)]), "With Sam and Alex")
        XCTAssertEqual(OutingCompany.words([one("Sam", 1), one("Alex", 0.5)]), "With Sam, and Alex for part of it")
        XCTAssertEqual(OutingCompany.words([one("Alex", 0.5)]), "With Alex for part of it")
    }
}
