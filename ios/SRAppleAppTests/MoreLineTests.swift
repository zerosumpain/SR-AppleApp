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
    }

    func testOneThingAndTwo() {
        XCTAssertEqual(said(.init(ideas: 2)), "You have 2 ideas to decide.")
        XCTAssertEqual(said(.init(toConfirm: 1, ideas: 2)), "You have 1 task to confirm and 2 ideas to decide.")
        XCTAssertEqual(said(.init(questions: ["Book the Vatican?"], trip: "Rome")), "You have 1 question about Rome.")
        XCTAssertEqual(said(.init(asking: ["Morning brief"])), "You have 1 flow with a question.")
    }

    func testMoreThanTwoIsACountAndTheStopsSayWhat() {
        let f = MoreLine.Facts(failing: ["Steps report"], toConfirm: 1, ideas: 2, forMe: 3)
        XCTAssertEqual(said(f), "4 things are waiting on you.")
        XCTAssertEqual(MoreLine.waiting(f).map(\.id), ["failing", "confirm", "ideas", "for-me"])
    }

    /// The stops, and what the last row says is on the doors, add up to the
    /// sentence's count.
    func testTheStopsAndTheDoorsAddUpToTheCount() {
        let four = MoreLine.waiting(.init(failing: ["Steps report"], toConfirm: 1, ideas: 2, forMe: 3))
        XCTAssertEqual(MoreLine.shown(four).map(\.id), ["failing", "confirm", "ideas", "for-me"])
        XCTAssertNil(MoreLine.rest(four))
        let six = MoreLine.waiting(.init(asking: ["Jokes"], failing: ["Steps report"], toConfirm: 1, ideas: 2, followUps: 1, forMe: 3))
        XCTAssertEqual(MoreLine.sentence(six).spoken, "6 things are waiting on you.")
        XCTAssertEqual(MoreLine.shown(six).map(\.id), ["asking", "failing", "confirm"])
        XCTAssertEqual(MoreLine.rest(six), "3 more on the doors below")
        XCTAssertNil(MoreLine.rest([]))
    }

    /// A recording has a stop but is not one of the things counted.
    func testWhatIsGoingOnIsNotOneOfTheMore() {
        let stops = MoreLine.waiting(.init(recording: true, failing: ["Steps report"], toConfirm: 1, ideas: 2, unsent: 1, forMe: 3))
        XCTAssertEqual(MoreLine.sentence(stops).spoken, "4 things are waiting on you.")
        XCTAssertEqual(MoreLine.shown(stops).map(\.id), ["recording", "failing", "confirm"])
        XCTAssertEqual(MoreLine.rest(stops), "2 more on the doors below")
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
