import XCTest
@testable import SRAppleApp

/// Home's tail: your body, under the day.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class HomeBodyTests: XCTestCase {

    private func figure(_ key: String, _ value: Double, _ shown: String, _ delta: Double? = nil, series: [Double] = []) -> HomeBody.Figure {
        .init(key: key, value: value, shown: shown, delta: delta, series: series)
    }

    private func ring(_ key: String, _ value: Double, _ goal: Double, _ unit: String) -> HomeBriefing.Ring {
        .init(key: key, label: key.capitalized, value: value, goal: goal, unit: unit)
    }

    private func stop(_ kind: HomeBody.Stop.Kind, _ facts: HomeBody.Facts) -> HomeBody.Stop? {
        HomeBody.stops(facts).first { $0.kind == kind }
    }

    /// The owner's, as the site really sends it: sleep and heart rate compared
    /// for us, recovery not, and a day with the strap off as nought.
    private var owners: HomeBody.Facts {
        var f = HomeBody.Facts()
        f.figures = [
            figure("recovery", 68, "68%", series: [60, 0, 64, 62, 58, 68]),
            figure("hrv", 64, "64 ms", 5),
            figure("rhr", 52, "52 bpm", -2, series: [54, 53, 0, 53, 52]),
            figure("sleep", 7.4, "7h 24m", 0.3, series: [6.9, 7.1, 7.4]),
        ]
        f.rings = [ring("move", 412, 600, "kcal"), ring("exercise", 30, 30, "min"), ring("stand", 9, 12, "h")]
        f.steps = [.init(name: "Sam", steps: 11_204, me: false), .init(name: "Alex", steps: 9_120, me: true)]
        f.stepDays = [8_300, 11_250, 7_400, 8_800, 12_100, 6_900]
        f.week = .init(activities: 5, distanceKm: 42.1, minutes: 268)
        f.weekDays = [8.2, 0, 10, 0, 21.1, 0, 2.8]
        return f
    }

    func testTheOwnersTailRunsFromLastNightToTheWeek() {
        let stops = HomeBody.stops(owners)
        XCTAssertEqual(stops.map(\.kind), [.sleep, .recovery, .heart, .rings, .steps, .week])
        XCTAssertEqual(stops.map(\.spoken), [
            "Last night, 7h 24m. 18m more than your normal",
            "Recovery, 68%. 7 above your normal",
            "Resting heart rate, 52 bpm. 2 below your normal",
            "Today’s rings, 1 of 3. 188 kcal and 3 h to go",
            "Steps so far, 9,120. 2,084 behind Sam",
            "This week’s training, 42.1 km. 5 activities · 4h 28m",
        ])
        XCTAssertTrue(stops.allSatisfy { $0.trend?.drawable == true }, "every stop has its picture")
    }

    func testANightTheStrapWasOffIsNotAReading() {
        var f = owners
        XCTAssertEqual(f.figures[0].days, [60, 64, 62, 58, 68])
        f.figures[3] = figure("sleep", 0, "—", nil, series: [6.9, 7.1, 0])
        XCTAssertNil(stop(.sleep, f), "nought hours is not a night")
    }

    func testNoNormalIsMadeUp() {
        XCTAssertNil(stop(.recovery, .init(figures: [figure("recovery", 68, "68%", series: [60, 68])]))?.detail)
        XCTAssertEqual(stop(.heart, .init(figures: [figure("rhr", 52, "52 bpm", 0.4)]))?.detail, "About your normal")
        XCTAssertNil(stop(.heart, .init(figures: [figure("rhr", 52, "52 bpm", 1)]))?.trend, "one day is not a trend")
    }

    func testABadMorningIsColoured() {
        XCTAssertEqual(stop(.recovery, .init(figures: [figure("recovery", 28, "28%")]))?.tone, .bad)
        XCTAssertEqual(stop(.heart, .init(figures: [figure("rhr", 58, "58 bpm", 6)]))?.tone, .warn)
        XCTAssertEqual(stop(.sleep, .init(figures: [figure("sleep", 5.2, "5h 12m", -1.8)]))?.tone, .warn)
        XCTAssertEqual(stop(.sleep, .init(figures: [figure("sleep", 5.2, "5h 12m", -1.8)]))?.detail, "1h 48m less than your normal")
        XCTAssertTrue(HomeBody.stops(owners).allSatisfy { $0.tone == .plain }, "an ordinary day is not")
    }

    func testRingsAllClosed() {
        let rings = HomeBody.Facts(rings: [ring("move", 640, 600, "kcal"), ring("exercise", 31, 30, "min"), ring("stand", 12, 12, "h")])
        XCTAssertEqual(stop(.rings, rings)?.spoken, "Today’s rings, Closed. Move, Exercise and Stand")
        XCTAssertEqual(stop(.rings, rings)?.tone, .good)
    }

    func testAMembersPhoneHasRingsAndSteps() {
        let f = HomeBody.Facts(rings: [ring("move", 300, 600, "kcal")], steps: [.init(name: "Sam", steps: 6_020, me: true)], stepDays: [5_000, 7_100])
        XCTAssertEqual(HomeBody.stops(f).map(\.spoken), ["Today’s rings, 0 of 1. 300 kcal to go", "Steps so far, 6,020. 7,100 yesterday"])
        XCTAssertEqual(HomeBody.stops(f).last?.trend, .bars([5_000, 7_100, 6_020]))
    }

    func testStepsSayWhereYouAre() {
        func detail(_ mine: Int, _ sams: Int) -> String? {
            stop(.steps, .init(steps: [.init(name: "Sam", steps: sams, me: false), .init(name: "Alex", steps: mine, me: true)]))?.detail
        }
        XCTAssertEqual(detail(9_000, 8_000), "Ahead of everyone")
        XCTAssertEqual(detail(8_000, 8_000), "Level with Sam")
        XCTAssertNil(stop(.steps, .init(steps: [.init(name: "Alex", steps: 0, me: true)])), "a phone just picked up")
    }

    func testAWeekInTheGymIsMeasuredInTime() {
        XCTAssertEqual(stop(.week, .init(week: .init(activities: 1, distanceKm: 0, minutes: 50), weekDays: [0, 0, 0, 0, 0, 0, 0]))?.spoken,
                       "This week’s training, 50m. 1 activity")
        XCTAssertNil(stop(.week, .init(week: .init(activities: 1, distanceKm: 0, minutes: 50), weekDays: [0, 0]))?.trend)
        XCTAssertEqual(stop(.week, .init(week: .init(activities: 0, distanceKm: 0, minutes: 0)))?.spoken, "This week’s training, 0 km. Nothing recorded yet")
    }

    func testSettingsSwitchesTakeStopsOff() {
        let kinds = HomeBody.stops(owners, shows: { $0 == .steps }).map(\.kind)
        XCTAssertEqual(kinds, [.steps])
        XCTAssertEqual(HomeBody.stops(.init()), [])
    }

    // MARK: - The shared shape

    func testATrendFillsItsBox() {
        let size = CGSize(width: 56, height: 15)
        let line = LineTrend.points([1, 3, 2], in: size, inset: 2)
        XCTAssertEqual(line, [CGPoint(x: 2, y: 13), CGPoint(x: 28, y: 2), CGPoint(x: 54, y: 7.5)])
        XCTAssertEqual(LineTrend.points([4, 4], in: size, inset: 2).map(\.y), [7.5, 7.5], "a flat run is a flat line")
        XCTAssertEqual(LineTrend.points([4], in: size, inset: 2), [])
        let bars = LineTrend.bars([0, 5, 10], in: size)
        XCTAssertEqual(bars.map(\.height), [2, 7.5, 15])
        XCTAssertEqual(bars.last!.maxX, 56, accuracy: 0.01)
        XCTAssertTrue(bars.allSatisfy { abs($0.maxY - 15) < 0.01 })
        XCTAssertFalse(LineTrend.bars([0, 0]).drawable)
        XCTAssertFalse(LineTrend.days([3]).drawable)
    }

    func testRowsOfTheLineMeet() {
        let run = LineSpan.run(later: [false, false, true])
        XCTAssertEqual(run.map(\.above), [.none, .solid, .dotted])
        XCTAssertEqual(run.map(\.below), [.solid, .dotted, .none])
        XCTAssertEqual(run.map(\.index), [0, 1, 2])
        XCTAssertEqual(LineSpan.run(later: []), [])
    }
}
