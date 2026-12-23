import XCTest
@testable import SRAppleApp

/// What an approval shows, and what an Approve pressed on a notification may do.
final class ApprovalTests: XCTestCase {
    private func gate(_ json: [String: Any]) throws -> ApprovalGate { try XCTUnwrap(ApprovalGate(json)) }

    func testTheCardIsTheSitesOwnWords() throws {
        let card = try gate([
            "type": "confirm", "confirmId": "c1", "prompt": "Send email to sam@example.com?",
            "card": [
                "title": "Send this email?",
                "rows": [["label": "To", "value": "sam@example.com"], ["label": "Message", "value": "See you at 7.\n\nJ"]],
                "note": "It goes as soon as you say yes.",
            ],
        ])
        XCTAssertEqual(card.title, "Send this email?")
        XCTAssertEqual(card.rows.map(\.label), ["To", "Message"])
        XCTAssertEqual(card.rows[1].value, "See you at 7.\n\nJ")
        XCTAssertEqual(card.note, "It goes as soon as you say yes.")
    }

    func testAnOlderSitesPromptIsStillShown() throws {
        let card = try gate(["confirmId": "c1", "prompt": "Delete record \"n1\"?"])
        XCTAssertEqual(card.note, "Delete record \"n1\"?")
        XCTAssertTrue(card.rows.isEmpty)
        XCTAssertFalse(card.title.isEmpty)
    }

    func testACardWithNoIdCannotBeAnswered() {
        XCTAssertNil(ApprovalGate(["prompt": "Delete it?"]))
        XCTAssertNil(ApprovalGate(["confirmId": "", "prompt": "Delete it?"]))
    }

    func testShortFactsSitBesideTheirLabelAndLongOnesUnderIt() {
        XCTAssertFalse(ApprovalGate.Row(label: "To", value: "sam@example.com").isLong)
        XCTAssertTrue(ApprovalGate.Row(label: "Message", value: "a\nb").isLong)
        XCTAssertTrue(ApprovalGate.Row(label: "Subject", value: "Dinner on Friday at seven, the usual place").isLong)
        XCTAssertTrue(ApprovalGate.Row(label: "Where each of the links goes", value: "example.com/a").isLong)
    }

    // MARK: - Approve, on a notification

    private let pressed: [AnyHashable: Any] = [
        "gate": "confirm", "jobId": "job-1", "confirmId": "c1", "conversationId": "conv-1", "whole": "1",
    ]

    func testAShortCardGoesStraightToFaceID() throws {
        let link = try XCTUnwrap(ApproveLink(userInfo: pressed))
        XCTAssertEqual(link.conversationId, "conv-1")
        XCTAssertTrue(link.atOnce)
        var arrival = ApprovalArrival()
        arrival.arrived(link)
        XCTAssertFalse(arrival.take("another card"))
        XCTAssertTrue(arrival.take("c1"))
        XCTAssertFalse(arrival.take("c1"), "one press, one yes")
    }

    func testACardThatWasCutShortOrHiddenIsReadFirst() throws {
        for change: [AnyHashable: Any?] in [["whole": nil], ["hidden": "1"]] {
            var info = pressed
            for (key, value) in change { info[key] = value }
            let link = try XCTUnwrap(ApproveLink(userInfo: info))
            XCTAssertFalse(link.atOnce)
            var arrival = ApprovalArrival()
            arrival.arrived(link)
            XCTAssertFalse(arrival.take("c1"))
        }
    }

    func testAPressIsNotGoodForLong() throws {
        let link = try XCTUnwrap(ApproveLink(userInfo: pressed))
        let now = Date()
        var arrival = ApprovalArrival()
        arrival.arrived(link, now: now)
        XCTAssertFalse(arrival.take("c1", now: now.addingTimeInterval(ApprovalArrival.goodFor + 1)))
        // Nor does a later, unread card inherit an earlier press.
        var info = pressed
        info["whole"] = nil
        arrival.arrived(link, now: now)
        arrival.arrived(try XCTUnwrap(ApproveLink(userInfo: info)), now: now)
        XCTAssertFalse(arrival.take("c1", now: now))
    }

    /// A turn can be stopped at several: the one that was pressed goes first,
    /// even when it has to be read before it is approved.
    func testThePressedCardIsKnownWhateverIsUp() throws {
        var info = pressed
        info["whole"] = nil
        let now = Date()
        var arrival = ApprovalArrival()
        XCTAssertNil(arrival.pressed(now: now))
        arrival.arrived(try XCTUnwrap(ApproveLink(userInfo: info)), now: now)
        XCTAssertEqual(arrival.pressed(now: now), "c1")
        XCTAssertFalse(arrival.take("c1", now: now))
        XCTAssertEqual(arrival.pressed(now: now), "c1")
        XCTAssertNil(arrival.pressed(now: now.addingTimeInterval(ApprovalArrival.goodFor + 1)))
    }

    func testATapPutsItsCardFirstAndApprovesNothing() throws {
        let now = Date()
        var arrival = ApprovalArrival()
        arrival.arrived(try XCTUnwrap(ApproveLink(userInfo: pressed)), now: now)
        arrival.tapped("c2", now: now)
        XCTAssertEqual(arrival.pressed(now: now), "c2")
        XCTAssertFalse(arrival.take("c2", now: now))
        XCTAssertFalse(arrival.take("c1", now: now), "he has gone to look at another one")
    }

    func testOnlyAConfirmationIsApprovedThisWay() {
        for (key, value) in [("gate", "plan"), ("jobId", ""), ("confirmId", "")] {
            var info = pressed
            info[key] = value
            XCTAssertNil(ApproveLink(userInfo: info), key)
        }
    }
}
