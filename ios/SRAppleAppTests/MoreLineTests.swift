import XCTest
@testable import SRAppleApp

/// What More says is waiting behind its doors.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class MoreLineTests: XCTestCase {

    private func said(_ f: MoreLine.Facts) -> String { MoreLine.sentence(MoreLine.waiting(f)).spoken }

    func testNothingWaiting() {
        XCTAssertEqual(said(.init()), "Nothing is waiting on you here.")
        XCTAssertTrue(MoreLine.waiting(.init()).isEmpty)
        XCTAssertEqual(MoreLine.sentence([], known: false).spoken, "Everything else is here.", "not until it has all been read")
    }

    func testOneThingAndTwo() {
        XCTAssertEqual(said(.init(ideas: 2)), "You have 2 ideas to decide.")
        XCTAssertEqual(said(.init(toConfirm: 1, ideas: 2)), "You have 1 task to confirm and 2 ideas to decide.")
        XCTAssertEqual(said(.init(questions: ["Book the Vatican?"], trip: "Rome")), "You have 1 question about Rome.")
        XCTAssertEqual(said(.init(asking: ["Morning brief"])), "You have 1 flow with a question.")
    }

    func testMoreThanTwoIsACountAndTheStopsSayWhat() {
        let f = MoreLine.Facts(failing: ["Steps report"], toConfirm: 1, ideas: 2, forMe: 3)
        XCTAssertEqual(said(f), "7 things are waiting on you.")
        XCTAssertEqual(MoreLine.waiting(f).map(\.id), ["failing", "confirm", "ideas", "for-me"])
    }

    func testWhatJkaiNeedsComesFirst() {
        var f = MoreLine.Facts(toConfirm: 1)
        f.jkai = .init(title: "3 things need you", detail: "Send this email?", holding: true, count: 3)
        XCTAssertEqual(said(f), "You have 3 things to answer and 1 task to confirm.")
        let first = MoreLine.waiting(f)[0]
        XCTAssertEqual(first.title, "3 things need you")
        XCTAssertEqual(first.door, "waiting")
        XCTAssertEqual(first.figure, "3")
        XCTAssertEqual(MoreLine.counts(MoreLine.waiting(f)), ["waiting": 3, "tasks": 1])
        f.toConfirm = 0
        f.jkai = .init(title: "Send this email?", detail: "jkai is holding for your answer", holding: true, count: 1)
        XCTAssertEqual(said(f), "You have 1 thing to answer.")
    }

    /// The figures on the stops, and what the last row says is on the doors,
    /// add up to the sentence's count.
    func testTheStopsAndTheDoorsAddUpToTheCount() {
        let four = MoreLine.waiting(.init(failing: ["Steps report"], toConfirm: 1, ideas: 2, forMe: 3))
        XCTAssertEqual(MoreLine.shown(four).map(\.id), ["failing", "confirm", "ideas", "for-me"])
        XCTAssertNil(MoreLine.rest(four))
        let six = MoreLine.waiting(.init(asking: ["Jokes"], failing: ["Steps report"], toConfirm: 1, ideas: 2, followUps: 1, forMe: 3))
        XCTAssertEqual(MoreLine.sentence(six).spoken, "9 things are waiting on you.")
        XCTAssertEqual(MoreLine.shown(six).map(\.id), ["asking", "failing", "confirm"])
        XCTAssertEqual(MoreLine.shown(six).map(\.figure), ["1", "1", "1"])
        XCTAssertEqual(MoreLine.rest(six), "6 more on the doors below")
        XCTAssertNil(MoreLine.rest([]))
    }

    /// The badges on the doors add up to it too: a small door has no other
    /// way to say what it is holding.
    func testTheBadgesOnTheDoorsAddUpToTheCount() {
        let waiting = MoreLine.waiting(.init(recording: true, asking: ["Jokes"], failing: ["Steps report"], toConfirm: 2,
                                             questions: ["Which bus?", "Which bed?"], trip: "Rome", ideas: 1, followUps: 3, unsent: 1, forMe: 1))
        let badges = MoreLine.counts(waiting)
        XCTAssertEqual(badges, ["flows": 2, "tasks": 2, "trips": 2, "daydream": 1, "captures": 3, "backlog": 1])
        XCTAssertEqual(MoreLine.sentence(waiting).spoken, "\(badges.values.reduce(0, +)) things are waiting on you.")
        XCTAssertEqual(MoreLine.counts([]), [:])
    }

    /// A recording has a stop but is not one of the things counted.
    func testWhatIsGoingOnIsNotOneOfTheMore() {
        let stops = MoreLine.waiting(.init(recording: true, failing: ["Steps report"], toConfirm: 1, ideas: 2, unsent: 1, forMe: 3))
        XCTAssertEqual(MoreLine.sentence(stops).spoken, "7 things are waiting on you.")
        XCTAssertEqual(MoreLine.shown(stops).map(\.id), ["recording", "failing", "confirm"])
        XCTAssertEqual(MoreLine.shown(stops).map(\.figure), ["Now", "1", "1"])
        XCTAssertEqual(MoreLine.rest(stops), "5 more on the doors below")
    }

    /// Recording, and what has not been sent yet, are going on: nobody has to
    /// do anything about them.
    func testWhatIsGoingOnIsNotWaitingOnYou() {
        let f = MoreLine.Facts(recording: true, unsent: 2)
        XCTAssertEqual(said(f), "Nothing is waiting on you here.")
        XCTAssertEqual(MoreLine.waiting(f).map(\.title), ["Recording", "Recordings to send"])
        XCTAssertEqual(MoreLine.waiting(f).map(\.door), ["captures", "captures"])
    }

    func testAStopSaysTheThingItself() {
        let f = MoreLine.Facts(asking: ["Morning brief"], failing: ["A", "B", "C", "D"], questions: ["Book the Vatican?", "Which hotel?"], trip: "Rome")
        let stops = MoreLine.waiting(f)
        XCTAssertEqual(stops.map(\.title), ["A flow has a question", "Flows failing", "Rome has questions"])
        XCTAssertEqual(stops.map(\.detail), ["Morning brief", "A, B and 2 more", "Book the Vatican?"])
        XCTAssertEqual(stops.map(\.figure), ["1", "4", "2"])
        XCTAssertEqual(stops.map(\.door), ["flows", "flows", "trips"])
    }

    func testYourOwnTasksSayTheNextOne() {
        XCTAssertEqual(MoreLine.waiting(.init(toDo: 3, nextTask: "Bins out")).first?.detail, "Next: Bins out")
        XCTAssertEqual(said(.init(toDo: 1)), "You have 1 task to do.")
    }
}
