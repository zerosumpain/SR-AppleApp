import XCTest
@testable import SRAppleApp

/// The goals the Town screen shows and the moves that came with them. No bundle
/// is read here, so `scripts/home-check.sh` runs these on Linux too.
final class HometownsGuideTests: XCTestCase {
    func testGoalsFollowTheBitsOfTheMemo() throws {
        // Bits 1 and 2: the market and the school.
        let goals = try XCTUnwrap(HometownsGoals.of(tier: 0, population: 186, check: HometownsCheck(tier: 1, met: 6, items: 5)))
        XCTAssertEqual(goals.items.map(\.id), ["water90", "market", "school", "green70", "approval50"])
        XCTAssertEqual(goals.items.filter(\.done).map(\.id), ["market", "school"])
        XCTAssertEqual(goals.total, 6, "the head-count is a goal too")
        XCTAssertEqual(goals.done, 2)
        XCTAssertEqual(goals.peopleNeeded, 300)
        XCTAssertFalse(goals.enoughPeople)
        XCTAssertEqual(goals.items[1].ask, "check:market")
    }

    func testAMemoForAnotherTierTicksNothing() throws {
        let goals = try XCTUnwrap(HometownsGoals.of(tier: 1, population: 320, check: HometownsCheck(tier: 1, met: 31, items: 5)))
        XCTAssertTrue(goals.items.allSatisfy { !$0.done })
        let longer = try XCTUnwrap(HometownsGoals.of(tier: 0, population: 1, check: HometownsCheck(tier: 1, met: 63, items: 6)))
        XCTAssertTrue(longer.items.allSatisfy { !$0.done })
        XCTAssertEqual(try XCTUnwrap(HometownsGoals.of(tier: 0, population: 1, check: nil)).done, 0)
    }

    func testTheMetropolisHasOneGoalAndNoHeadCount() throws {
        let goals = try XCTUnwrap(HometownsGoals.of(tier: 4, population: 90_000, check: HometownsCheck(tier: 5, met: 1, items: 1)))
        XCTAssertTrue(goals.allDone)
        XCTAssertEqual(goals.total, 1)
        XCTAssertNil(HometownsGoals.of(tier: 5, population: 90_000, check: nil))
    }

    func testTheNewMoves() throws {
        let skip = HometownsMove.skip()
        XCTAssertNotNil(skip.clientId)
        XCTAssertFalse(skip.isPending, "no frame lists a skip, so it must not be posted again")
        let policy = HometownsMove.policy("farmersMarket", on: true)
        XCTAssertTrue(policy.isPending)
        XCTAssertEqual(policy.fields["card"] as? String, "farmersMarket")
        XCTAssertEqual(policy.fields["on"] as? Bool, true)
    }

    func testToolsThePageCanChooseASpotFor() {
        XCTAssertEqual(HometownsTool(kind: "zone", variant: "homes").ask, "zone:homes")
        XCTAssertEqual(HometownsTool(kind: "place", id: "well", rot: 0).ask, "build:well")
        XCTAssertNil(HometownsTool(kind: "road", variant: "lane").ask)
        XCTAssertNil(HometownsTool.none.ask)
    }

    func testTheTileMenuClearsOnlyWhatCanBeCleared() throws {
        func card(_ kind: String, _ title: String, level: Int? = nil) throws -> HometownsInspect {
            var body: [String: Any] = ["kind": kind, "title": title]
            if let level { body["level"] = level }
            return try XCTUnwrap(HometownsInspect(["tile": 130, "card": body]))
        }
        let house = try XCTUnwrap(try card("zone", "Homes, level 2", level: 2).clearPlan?.first as? [String: Any])
        XCTAssertEqual(house["op"] as? String, "bulldoze")
        XCTAssertEqual(house["rect"] as? [Int], [2, 2, 1, 1])
        let lot = try XCTUnwrap(try card("zone", "Homes lot", level: 0).clearPlan?.first as? [String: Any])
        XCTAssertEqual(lot["op"] as? String, "dezone")
        XCTAssertNil(try card("land", "Open land").clearPlan)
        XCTAssertNil(try card("building", "Town Hall").clearPlan)
        XCTAssertNil(try card("road", "County road").clearPlan)
        XCTAssertTrue(HometownsPlan.clears([house]))
        XCTAssertFalse(HometownsPlan.clears([house, ["op": "zone"]]))
        XCTAssertFalse(HometownsPlan.clears([]))
    }
}
