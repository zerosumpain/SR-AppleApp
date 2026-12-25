import XCTest
@testable import SRAppleApp

final class ComposerRulesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private func rules(_ sent: String) -> ComposerRules {
        var rules = ComposerRules()
        rules.didSend(sent, at: now)
        return rules
    }

    func testWhatTheKeyboardHandsBackAfterASendIsTurnedAway() {
        let r = rules("Find a walk near home.")
        for late in ["Find a walk near home.", "find a walk near home", "home", " home. ", "near home"] {
            XCTAssertTrue(r.isLeftover(late, before: "", now: now.addingTimeInterval(0.3)), late)
        }
    }

    func testTypingStraightAfterASendIsKept() {
        let r = rules("Find a walk near home")
        XCTAssertFalse(r.isLeftover("F", before: "", now: now.addingTimeInterval(0.2)), "one letter is somebody typing")
        XCTAssertFalse(r.isLeftover("Fi", before: "F", now: now.addingTimeInterval(0.4)))
        XCTAssertFalse(r.isLeftover("And lunch", before: "", now: now.addingTimeInterval(0.4)), "a different message, pasted or swiped")
        XCTAssertFalse(r.isLeftover("Find a", before: "", now: now.addingTimeInterval(0.4)), "the start is not the tail")
    }

    func testItIsOnlyForAMomentAndOnlyAfterASend() {
        XCTAssertFalse(rules("home").isLeftover("home", before: "", now: now.addingTimeInterval(2)))
        XCTAssertFalse(ComposerRules().isLeftover("home", before: "", now: now))
    }
}
