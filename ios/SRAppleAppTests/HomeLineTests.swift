import XCTest
@testable import SRAppleApp

/// Home's sentence, and the stops the day's line runs through.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class HomeLineTests: XCTestCase {

    private let london = TimeZone(identifier: "Europe/London")!
    /// Tuesday 27 October 2026, 15:00 in London (GMT).
    private let three = Date(timeIntervalSince1970: 1_793_113_200)

    private func facts(hour: Int = 15) -> HomeBriefing.Facts {
        HomeBriefing.Facts(now: three.addingTimeInterval(Double(hour - 15) * 3600), zone: london)
    }

    private func minutes(_ m: Double) -> Date { three.addingTimeInterval(m * 60) }

    private func sleep(_ hours: Double = 7.4, _ shown: String = "7h 24m") -> HomeBriefing.Vital {
        .init(key: "sleep", label: "Sleep", value: hours, shown: shown, delta: nil, deltaDisplay: nil, improving: nil)
    }

    private func ring(_ key: String, _ value: Double) -> HomeBriefing.Ring {
        .init(key: key, label: key.capitalized, value: value, goal: 100, unit: "")
    }

    // MARK: - The sentence

    func testTheOwnersAfternoon() {
        var f = facts()
        f.readiness = .init(score: 72, label: "Primed", recommendation: "")
        f.vitals = [sleep()]
        f.steps = [.init(name: "Sam", steps: 11_204, me: false), .init(name: "Alex", steps: 8_412, me: true)]
        let line = HomeLine.sentence(f, name: "Alex Kelly", household: nil, quiet: false)
        XCTAssertEqual(line.spoken, "Good afternoon, Alex. You’re primed at 72 after 7h 24m asleep, with 8,412 steps so far.")
        XCTAssertEqual(line.runs.first { $0.text == "primed at 72" }?.weight, .good)
    }

    func testAnyOtherReadinessIsSaidAsANumber() {
        var f = facts()
        f.readiness = .init(score: 31, label: "Run down", recommendation: "")
        let line = HomeLine.sentence(f, name: "Alex", household: nil, quiet: false)
        XCTAssertEqual(line.spoken, "Good afternoon, Alex. Readiness is 31.")
        XCTAssertEqual(line.runs.first { $0.text == "31" }?.weight, .bad)
    }

    func testAFewStepsAreNotWorthSaying() {
        var f = facts(hour: 8)
        f.vitals = [sleep()]
        f.steps = [.init(name: "Alex", steps: 120, me: true)]
        XCTAssertEqual(HomeLine.sentence(f, name: "Alex", household: nil, quiet: false).spoken, "Good morning, Alex. You slept 7h 24m.")
    }

    func testAMembersPhoneSaysStepsAndRing() {
        var f = facts()
        f.steps = [.init(name: "Sam", steps: 6_020, me: true)]
        f.rings = [ring("move", 64)]
        XCTAssertEqual(HomeLine.sentence(f, name: "Sam", household: nil, quiet: false).spoken,
                       "Good afternoon, Sam. You’ve walked 6,020 steps so far and your Move ring is 64% there.")
        f.steps = []
        XCTAssertEqual(HomeLine.sentence(f, name: "Sam", household: nil, quiet: false).spoken,
                       "Good afternoon, Sam. Your Move ring is 64% there.")
    }

    func testNothingKnownIsAGreeting() {
        XCTAssertEqual(HomeLine.sentence(facts(), name: nil, household: nil, quiet: true).spoken, "Good afternoon.")
    }

    func testSwitchedOffIsNotSaid() {
        var f = facts()
        f.readiness = .init(score: 72, label: "Primed", recommendation: "")
        f.vitals = [sleep()]
        f.steps = [.init(name: "Alex", steps: 8_412, me: true)]
        let hidden: Set<HomeInsight.Source> = [.readiness, .sleep, .rings]
        XCTAssertEqual(HomeLine.sentence(f, name: "Alex", household: nil, quiet: false) { !hidden.contains($0) }.spoken,
                       "Good afternoon, Alex. You’ve walked 8,412 steps so far.")
    }

    func testAQuietEvening() {
        var f = facts(hour: 20)
        f.rings = [ring("move", 120), ring("exercise", 100)]
        var house = HomeLine.Household(sharing: 4, home: 4, missing: 0)
        XCTAssertEqual(HomeLine.sentence(f, name: "Alex", household: house, quiet: true).spoken,
                       "Good evening, Alex. Everyone is home, nothing needs you, and your rings are closed.")
        house.missing = 1
        f.rings = []
        XCTAssertEqual(HomeLine.sentence(f, name: "Alex", household: house, quiet: true).spoken,
                       "Good evening, Alex. Everyone sharing is home and nothing needs you.",
                       "it never speaks for somebody who is not sharing")
        house.home = 3
        XCTAssertEqual(HomeLine.sentence(f, name: "Alex", household: house, quiet: true).spoken, "Good evening, Alex.")
    }

    func testWithNothingAboutYouItSaysWhoIsOut() {
        let house = HomeLine.Household(sharing: 3, home: 2, missing: 0, out: ["Sam"])
        XCTAssertEqual(HomeLine.sentence(facts(), name: "Alex", household: house, quiet: false).spoken, "Good afternoon, Alex. Sam is out.")
    }

    // MARK: - The stops

    /// The day in the design: late bins, Sam home, swimming, then Rome.
    private func busy() -> HomeBriefing.Facts {
        var f = facts()
        f.tasks = .init(toDo: 4, overdue: 1, awaiting: 0, parent: true, owedPence: 0, overdueTitle: "Put the bins out",
                        nextTitle: "Put the bins out", nextDue: "Overdue · Mon 26 Oct", overdueSince: "Mon 26 Oct")
        f.moves = [
            .init(name: "Alex", isSelf: true, to: "Office", leaveAt: minutes(-12), arriving: true, arriveFrom: minutes(9), subject: "alex"),
            .init(name: "Sam", isSelf: false, to: "Home", leaveAt: minutes(40), arriving: false, arriveFrom: minutes(65), subject: "sam"),
            .init(name: "Robin", isSelf: false, to: "Leisure Centre", leaveAt: minutes(85), arriving: false, arriveFrom: minutes(94), subject: "robin"),
        ]
        f.diary = [
            .init(title: "Swimming", start: minutes(105), leaveBy: minutes(92), place: "Leisure Centre", subject: "robin", who: "Robin"),
            .init(title: "Dentist", start: minutes(1_500), leaveBy: minutes(1_482), place: "Castle Clinic", subject: "sam", who: "Sam"),
        ]
        f.trip = .init(place: "Rome", days: 5, questions: 2, nextStop: nil, leaveInMinutes: nil)
        return f
    }

    func testTheDayRunsInOrder() {
        let stops = HomeLine.stops(busy())
        XCTAssertEqual(stops.map(\.title), ["Put the bins out", "Sam heads home", "Leave for Swimming", "Rome"])
        XCTAssertEqual(stops.map(\.trailing), ["Late", "15:40", "16:32", "5 days"])
        XCTAssertEqual(stops.map(\.detail), ["Was due Mon 26 Oct", "Back around 16:05", "Robin starts at 16:45", "2 quick questions first"])
        XCTAssertEqual(stops.map(\.subject), [nil, "sam", "robin", nil])
        XCTAssertEqual(stops.map(\.later), [false, false, false, true])
    }

    func testAMoveTheDiaryHasIsSaidOnce() {
        XCTAssertFalse(HomeLine.stops(busy(), limit: 10).contains { $0.id == "moves-robin" })
        let noDiary = HomeLine.stops(busy(), limit: 10) { $0 != .diary }
        XCTAssertTrue(noDiary.contains { $0.id == "moves-robin" }, "with the diary off, the move is the only word of it")
    }

    func testYourOwnJourneyIsNotNewsToYou() {
        XCTAssertFalse(HomeLine.stops(busy(), limit: 10).contains { $0.id == "moves-alex" })
    }

    func testNeverMoreThanFourAndEachOnce() {
        var f = busy()
        f.failingFlows = ["Nightly backup"]
        f.toDecide = 3
        f.turns = [.init(game: "Chess", with: "Sam")]
        f.mentions = [.init(from: "Sam", at: minutes(-20))]
        let stops = HomeLine.stops(f, report: true)
        XCTAssertEqual(stops.count, 4)
        XCTAssertEqual(Set(stops.map(\.id)).count, 4)
        XCTAssertEqual(stops.first?.title, "Morning report")
        let all = HomeLine.stops(f, limit: 20)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count, "ids are unique, or the list draws one twice")
    }

    /// jkai holding for an answer comes before a late task, and after a family
    /// alert. Something that gave up earlier does not jump the day.
    func testWhatIsWaitingOnYouIsAStop() {
        var f = busy()
        f.waiting = .init(title: "3 things need you", detail: "Send this email?", holding: true, count: 3)
        f.watch = [.init(title: "Sam is somewhere new", detail: "Since 14:10.", alert: true)]
        let stops = HomeLine.stops(f, limit: 2)
        XCTAssertEqual(stops.map(\.id), ["watch", "waiting"])
        XCTAssertEqual(stops[1].title, "3 things need you")
        XCTAssertEqual(stops[1].trailing, "3")
        XCTAssertEqual(stops[1].tone, .bad)

        f.waiting = .init(title: "Heating alarm", detail: "Which room?", holding: false, count: 1)
        XCTAssertFalse(HomeLine.stops(f).contains { $0.id == "waiting" }, "the day has four things sooner than a build that paused")
        let quiet = HomeLine.stops({ var q = facts(); q.waiting = f.waiting; return q }())
        XCTAssertEqual(quiet.map(\.title), ["Heating alarm"])
        XCTAssertNil(quiet[0].trailing)
        XCTAssertEqual(quiet[0].tone, .plain)
    }

    func testResearchIsAStopOnlyWhenSomethingIsNew() {
        var f = facts()
        XCTAssertFalse(HomeLine.stops(f).contains { $0.id == "research" })
        f.research = .init(title: "Something new in your research", detail: "Trains: a new timetable", runId: "R1")
        let stop = HomeLine.stops(f).first { $0.id == "research" }
        XCTAssertEqual(stop?.title, "Something new in your research")
        XCTAssertEqual(stop?.source, .research)
    }

    func testAQuietDayHasNoStops() {
        var f = facts()
        f.tasks = .init(toDo: 3, overdue: 0, awaiting: 0, parent: true, owedPence: 500, overdueTitle: nil, nextTitle: "Wash the car", nextDue: nil)
        f.steps = [.init(name: "Sam", steps: 11_000, me: false), .init(name: "Alex", steps: 8_000, me: true)]
        f.newsUnseen = 9
        f.message = .init(line: "Sam: Back at six", at: minutes(-3), mine: false)
        f.watch = [.init(title: "No location from Kit for 3 h", detail: "A flat battery.", alert: false)]
        XCTAssertEqual(HomeLine.stops(f), [], "the race, the news, plain messages and undated jobs are a tap away, not on the line")
    }

    func testOverdueIsLateAndSaysHowManyMore() {
        var f = facts()
        f.tasks = .init(toDo: 3, overdue: 3, awaiting: 0, parent: true, owedPence: 0, overdueTitle: "Bins", nextTitle: "Bins", nextDue: nil)
        let stop = HomeLine.stops(f)[0]
        XCTAssertEqual(stop.detail, "And 2 more late")
        XCTAssertEqual(stop.tone, .bad)
    }

    func testOnlyAParentIsAskedToConfirm() {
        var f = facts()
        f.tasks = .init(toDo: 0, overdue: 0, awaiting: 2, parent: true, owedPence: 0, overdueTitle: nil, nextTitle: nil, nextDue: nil)
        XCTAssertEqual(HomeLine.stops(f).map(\.title), ["2 tasks to confirm"])
        f.tasks?.parent = false
        XCTAssertEqual(HomeLine.stops(f), [])
    }

    func testTimeToGoIsNow() {
        var f = facts()
        f.diary = [.init(title: "Dentist", start: minutes(12), leaveBy: minutes(-2), place: "Clinic")]
        let stop = HomeLine.stops(f)[0]
        XCTAssertEqual(stop.trailing, "Now")
        XCTAssertEqual(stop.when, .now)
        XCTAssertEqual(stop.tone, .warn)
    }

    func testWhatHasStartedIsOver() {
        var f = facts()
        f.diary = [.init(title: "Standup", start: minutes(-5), leaveBy: nil, place: nil)]
        XCTAssertEqual(HomeLine.stops(f), [])
    }

    func testTomorrowsFirstEntryIsLater() {
        var f = facts(hour: 20)
        f.diary = [.init(title: "Dentist", start: minutes(1_500), leaveBy: nil, place: "Castle Clinic", subject: "sam", who: "Sam")]
        let stop = HomeLine.stops(f)[0]
        XCTAssertTrue(stop.later)
        XCTAssertEqual(stop.detail, "Tomorrow · Sam · Castle Clinic")
        XCTAssertEqual(stop.trailing, "16:00")
    }

    func testARunningTripIsItsNextStop() {
        var f = facts()
        f.trip = .init(place: "Rome", days: nil, questions: 0, nextStop: "Colosseum", leaveInMinutes: 25, stopsDone: 2, stopsTotal: 5)
        let stop = HomeLine.stops(f)[0]
        XCTAssertEqual(stop.title, "Leave for Colosseum")
        XCTAssertEqual(stop.trailing, "25 min")
        XCTAssertFalse(stop.later)
    }

    func testATripMonthsAwayIsNotOnTheLine() {
        var f = facts()
        f.trip = .init(place: "Rome", days: 60, questions: 2, nextStop: nil, leaveInMinutes: nil)
        XCTAssertEqual(HomeLine.stops(f), [])
    }

    func testSpoken() {
        XCTAssertEqual(HomeLine.stops(busy())[2].spoken, "Leave for Swimming, 16:32. Robin starts at 16:45")
    }

    // MARK: - The report, and ages

    func testTheReportWaitsThroughTheMorning() {
        let at = { (hour: Int) in self.facts(hour: hour).now }
        XCTAssertFalse(HomeLine.reportWaiting(now: at(6), zone: london, read: ""))
        XCTAssertTrue(HomeLine.reportWaiting(now: at(8), zone: london, read: "2026-10-26"))
        XCTAssertFalse(HomeLine.reportWaiting(now: at(8), zone: london, read: "2026-10-27"), "read once, it is done")
        XCTAssertFalse(HomeLine.reportWaiting(now: at(13), zone: london, read: ""))
    }

    // MARK: - Words

    /// Drawn, a figure keeps its unit whatever the width of the page.
    func testAFigureIsNotPartedFromItsUnit() {
        XCTAssertEqual("1:07:30 at 28.6 km/h".heldTogether, "1:07:30 at 28.6\u{00A0}km\u{2060}/\u{2060}h")
        XCTAssertEqual("41:10 at 5:33 /km. Then home".heldTogether, "41:10 at 5:33\u{00A0}\u{2060}/\u{2060}km. Then home")
        XCTAssertEqual("1,278 km · 27.4 km/h, lately".heldTogether, "1,278\u{00A0}km · 27.4\u{00A0}km\u{2060}/\u{2060}h, lately")
        XCTAssertEqual("10 m to the kilometre".heldTogether, "10\u{00A0}m to the kilometre")
        // Only a unit, and only after a figure.
        for plain in ["", "One long easy day", "I am 40 minutes away", "Go and/or stay by 9", "the 7 maids", "a km or so"] { XCTAssertEqual(plain.heldTogether, plain) }
    }

    /// Nor hours from their minutes, nor a day from its month: "7h" was ending
    /// one line and "30m or more" starting the next.
    func testATimeAndADateAreEachOneThing() {
        XCTAssertEqual("7 above after 7h 30m or more".heldTogether, "7 above after 7h\u{00A0}30m or more")
        XCTAssertEqual("Strap 7h 3m, Watch 6h 57m, scored 82%".heldTogether, "Strap 7h\u{00A0}3m, Watch 6h\u{00A0}57m, scored 82%")
        XCTAssertEqual("The site allows 1h 42m.".heldTogether, "The site allows 1h\u{00A0}42m.")
        XCTAssertEqual("Saved on 28 September 2026".heldTogether, "Saved on 28\u{00A0}September 2026")
        XCTAssertEqual("Wed 23 Dec. 41:10 at 5:33 /km".heldTogether, "Wed 23\u{00A0}Dec. 41:10 at 5:33\u{00A0}\u{2060}/\u{2060}km")
        for plain in ["7h asleep or less, 7 above", "57m and 59m", "Best in 2026 May or June", "a month 30m long", "28 to September", "In March 9 of them"] {
            XCTAssertEqual(plain.heldTogether, plain)
        }
    }

    func testAges() {
        XCTAssertEqual([20, 720, 7_500, 90_000, 200_000].map { HomeLine.ago($0) },
                       ["Now", "12 min ago", "2 h ago", "1 day ago", "2 days ago"])
    }
}
