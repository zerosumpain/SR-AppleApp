import XCTest
@testable import SRAppleApp

/// Health's sentence and the ways on from it.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class HealthLineTests: XCTestCase {

    private func figure(_ key: String, _ value: Double, _ delta: Double? = nil, series: [Double] = []) -> HomeBody.Figure {
        .init(key: key, value: value, shown: "\(value)", delta: delta, series: series)
    }

    private func said(_ readiness: Double, label: String = "Steady", _ figures: [HomeBody.Figure]) -> String {
        var f = HealthLine.Facts()
        f.readiness = .init(score: readiness, label: label, recommendation: "")
        f.body.figures = figures
        return HealthLine.sentence(f).spoken
    }

    private let ordinary: [(String, Double, Double)] = [("sleep", 7.4, 0.3), ("rhr", 52, -2)]

    // MARK: - The sentence

    func testAnOrdinaryDaySaysSo() {
        let figures = ordinary.map { figure($0.0, $0.1, $0.2) }
        XCTAssertEqual(said(72, label: "Primed", figures), "You’re primed at 72 today. Nothing is far from your normal.")
        XCTAssertEqual(said(58, figures), "Readiness is 58 today. Nothing is far from your normal.")
    }

    func testWhatIsFurthestFromNormalIsTheReason() {
        XCTAssertEqual(said(34, [figure("sleep", 5.6, -1.8), figure("rhr", 58, 6)]),
                       "Readiness is 34 today. You slept 1h 48m less than usual and your resting heart rate is 6 above normal.")
        XCTAssertEqual(said(81, label: "Primed", [figure("sleep", 8.6, 1.1), figure("rhr", 52, -1)]),
                       "You’re primed at 81 today. You slept 1h 6m more than usual.")
    }

    func testTheBadNewsComesFirstAndTheGoodIsABut() {
        let hrv = figure("hrv", 80, 12, series: [60, 60, 60, 60, 80])
        XCTAssertEqual(said(60, [figure("sleep", 6, -0.8), hrv]),
                       "Readiness is 60 today. You slept 48m less than usual, but your HRV is 20 above normal.")
    }

    func testOnlyTwoThingsAreEverSaid() {
        let all = [figure("sleep", 5, -2), figure("rhr", 60, 8), figure("hrv", 30, nil, series: [60, 60, 60, 60, 30])]
        XCTAssertEqual(said(20, all), "Readiness is 20 today. You slept 2h less than usual and your HRV is 30 below normal.")
    }

    /// Its stop is coloured, so the sentence over it cannot say all is well.
    func testALowRecoveryIsFarFromNormal() {
        let usual = [60.0, 66, 64, 62], ordinary = figure("sleep", 7.4, 0.3)
        XCTAssertEqual(said(45, [ordinary, .init(key: "recovery", value: 31, shown: "31%", delta: nil, series: usual + [31])]),
                       "Readiness is 45 today. Your recovery is only 31%.")
        XCTAssertEqual(said(45, [ordinary, .init(key: "recovery", value: 31, shown: "31%", delta: nil)]),
                       "Readiness is 45 today. Your recovery is only 31%.", "red is red with nothing to hold it against")
        XCTAssertEqual(said(58, [ordinary, figure("recovery", 48, nil, series: usual + [48])]), "Readiness is 58 today. Your recovery is 15 below normal.")
        XCTAssertEqual(said(58, [ordinary, figure("recovery", 70, nil, series: usual + [70])]), "Readiness is 58 today. Nothing is far from your normal.")
    }

    /// HRV is most of what recovery is made of.
    func testRecoveryAndHRVAreNotTwoPiecesOfNews() {
        let low = figure("hrv", 30, nil, series: [60, 60, 60, 60, 30])
        XCTAssertEqual(said(40, [figure("recovery", 40, nil, series: [66, 64, 62, 60, 40]), low]), "Readiness is 40 today. Your recovery is 23 below normal.")
        XCTAssertEqual(said(40, [figure("recovery", 60, nil, series: [66, 64, 62, 60, 60]), low]), "Readiness is 40 today. Your HRV is 30 below normal.")
    }

    /// The site's change in HRV is a per cent against yesterday: 5 of those is
    /// not 5 milliseconds against your normal.
    func testHRVIsHeldAgainstItsOwnDays() {
        let hrv = figure("hrv", 64, 40, series: [60, 62, 58, 60, 64])
        XCTAssertEqual(hrv.against ?? 0, 4, accuracy: 0.001)
        XCTAssertEqual(said(58, [hrv]), "Readiness is 58 today. Nothing is far from your normal.")
        XCTAssertNil(figure("hrv", 64, 40).against, "and with no days behind it, against nothing")
    }

    func testNothingComparedClaimsNothing() {
        XCTAssertEqual(said(58, [figure("rhr", 52)]), "Readiness is 58 today.")
        XCTAssertEqual(said(58, []), "Readiness is 58 today.")
    }

    func testAPhoneWithNoSiteSaysWhatItKnows() {
        var f = HealthLine.Facts()
        XCTAssertEqual(HealthLine.sentence(f).spoken, "Nothing from Apple Health yet today.")
        f.body.rings = [.init(key: "move", label: "Move", value: 384, goal: 600, unit: "kcal")]
        XCTAssertEqual(HealthLine.sentence(f).spoken, "Your Move ring is 64% there.")
        f.body.steps = [.init(name: "Robin", steps: 9_120, me: true)]
        XCTAssertEqual(HealthLine.sentence(f).spoken, "You’ve walked 9,120 steps so far and your Move ring is 64% there.")
    }

    func testSilenceAndMadeUpFiguresAreOwnedUpTo() {
        var f = HealthLine.Facts(readiness: .init(score: 72, label: "Primed", recommendation: ""))
        f.mock = true
        XCTAssertTrue(HealthLine.sentence(f).spoken.hasPrefix("These figures are made up."))
        XCTAssertFalse(HealthLine.sentence(f).spoken.contains("72"), "and nothing is claimed about you")
        XCTAssertTrue(HealthLine.sentence(.init(silent: true)).spoken.hasPrefix("Health is not answering."))
    }

    // MARK: - The stops

    func testTheHeartRateDayGoesBetweenTheNightAndTheDay() {
        var f = HomeBody.Facts()
        f.figures = [figure("recovery", 68), figure("hrv", 64), figure("rhr", 52), figure("sleep", 7.4)]
        f.steps = [.init(name: "Robin", steps: 9_120, me: true)]
        f.week = .init(activities: 5, distanceKm: 42.1, minutes: 268)
        f.rings = [.init(key: "move", label: "Move", value: 384, goal: 600, unit: "kcal")]
        let stops = HealthLine.stops(f)
        XCTAssertEqual(stops.night.map(\.kind), [.sleep, .recovery, .hrv, .heart])
        XCTAssertEqual(stops.day.map(\.kind), [.steps, .week], "the rings are the top of the page, not a stop on it")
        XCTAssertFalse(HomeBody.stops(f).contains { $0.kind == .hrv }, "Home's tail is no longer than it was")
    }

    func testTheTwoDevicesDisagreeingIsSaidOnTheNight() {
        let f = HomeBody.Facts(figures: [figure("sleep", 7.4, 0.3), figure("rhr", 52, -2)])
        XCTAssertEqual(HealthLine.stops(f, apart: "SpO₂ apart").night.map(\.detail),
                       ["18m more than your normal · Watch and strap differ on SpO₂", "2 below your normal"])
        XCTAssertEqual(HealthLine.stops(.init(figures: [figure("sleep", 7.4)]), apart: "SpO₂ apart").night.first?.detail, "Watch and strap differ on SpO₂")
        XCTAssertEqual(HealthLine.differ("Breathing apart"), "Watch and strap differ on breathing")
        XCTAssertEqual(HealthLine.differ("4 readings apart"), "Watch and strap differ on 4 readings")
        XCTAssertEqual(HealthLine.differ("Devices agree"), "Devices agree", "words this phone does not know are the site's own")
    }

    // MARK: - The ways on

    func testEveryPageHasExactlyOneWayIn() {
        XCTAssertEqual(HealthLine.doors(.init(), stops: [.sleep, .heart, .week]).map(\.kind), [.goals, .insights, .routes, .segments])
        XCTAssertEqual(HealthLine.doors(.init(), stops: [.heart]).map(\.kind), HealthLine.Door.Kind.allCases)
    }

    func testInsightsSaysTheMostPressingThingBehindIt() {
        func insights(_ b: HealthLine.Behind) -> HealthLine.Door? { HealthLine.doors(b, stops: []).first { $0.kind == .insights } }
        var b = HealthLine.Behind()
        XCTAssertEqual(insights(b)?.detail, "The read, forecasts and the verdict")
        b.watching = true
        XCTAssertEqual(insights(b)?.detail, "Nothing has tripped")
        b.noticed = 1
        XCTAssertEqual(insights(b)?.detail, "1 thing noticed")
        b.close = ["ACWR"]
        XCTAssertEqual(insights(b)?.spoken, "Insights, Close. ACWR")
        b.tripped = ["Sleep balance"]
        XCTAssertEqual(insights(b)?.spoken, "Insights, Tripped. Sleep balance")
        XCTAssertEqual(insights(b)?.tone, .bad)
    }

    func testGoalsSaysWhatIsBeingTrainedFor() {
        XCTAssertEqual(HealthLine.doors(.init(), stops: []).first?.spoken, "Goals. Set one, and see what is within reach")
        XCTAssertEqual(HealthLine.doors(.init(aim: "10 km in 48:00", aimed: "In reach"), stops: []).first?.spoken, "Goals, In reach. 10 km in 48:00")
    }

    func testSegmentsSaysTheBestInReach() {
        func segments(_ b: HealthLine.Behind) -> String? { HealthLine.doors(b, stops: []).last?.detail }
        XCTAssertEqual(segments(.init()), "Your efforts, compared")
        XCTAssertEqual(segments(.init(improving: 2, slipping: 4, compared: true)), "2 improving, 4 slipping")
        XCTAssertEqual(segments(.init(nearest: "Sandhill climb", compared: true)), "Best in reach: Sandhill climb")
    }
}
