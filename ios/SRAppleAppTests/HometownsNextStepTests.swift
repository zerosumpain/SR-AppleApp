import XCTest
@testable import SRAppleApp

/// The one next step, in the words this build ships, and the demo town that shows it.
final class HometownsNextStepTests: XCTestCase {
    private let copy = HometownsCopy.shared

    func testEveryGoalAndPolicyHasWords() {
        for id in HometownsGoals.lists.joined() { XCTAssertTrue(copy.has("check.\(id)"), id) }
        for card in HometownsPolicies.cards {
            XCTAssertTrue(copy.has("policyName.\(card.id)"), card.id)
            XCTAssertTrue(copy.has("policy.\(card.id)"), card.id)
        }
        XCTAssertEqual(HometownsPolicies.open(tier: 0), [])
        XCTAssertEqual(HometownsPolicies.open(tier: 1).count, 4)
    }

    func testTheNextStepIsAnAdvisorsThenAGoal() throws {
        let goals = try XCTUnwrap(HometownsGoals.of(tier: 0, population: 186, check: HometownsCheck(tier: 1, met: 1, items: 5)))
        let card = HometownsAdvisorCard(advisor: "bramble", key: "bramble.shops", data: ["action": .text("zone:shops")])
        let first = try XCTUnwrap(HometownsNextStep.of(advisors: [card], goals: goals, copy: copy, level: .kid))
        XCTAssertEqual(first.action, "zone:shops")
        // A card this build has no words for is passed over, never shown raw.
        let newer = HometownsAdvisorCard(advisor: "mo", key: "mo.fromTheFuture", data: ["action": .text("zone:shops")])
        let next = try XCTUnwrap(HometownsNextStep.of(advisors: [newer], goals: goals, copy: copy, level: .kid))
        XCTAssertEqual(next.action, "check:market")
        XCTAssertTrue(next.line.contains("Six shops"))
        let people = try XCTUnwrap(HometownsGoals.of(tier: 0, population: 186, check: HometownsCheck(tier: 1, met: 31, items: 5)))
        XCTAssertEqual(HometownsNextStep.of(advisors: [], goals: people, copy: copy, level: .adult)?.action, "check:people")
        let ready = try XCTUnwrap(HometownsGoals.of(tier: 0, population: 400, check: HometownsCheck(tier: 1, met: 31, items: 5)))
        XCTAssertNil(HometownsNextStep.of(advisors: [], goals: ready, copy: copy, level: .adult))
    }

    func testTheDemoTownHasGoalsAndMonthsToSkip() throws {
        let clock = SRDemoFixtures.DemoClock(now: Date())
        let json = try XCTUnwrap(SRDemoFixtures.hometownsRoom(id: SRDemoFixtures.demoHometownsRoom, clock: clock))
        let w = try JSONDecoder().decode(HometownsWire.self, from: Data(json.utf8))
        XCTAssertEqual(w.me?.skips, 5)
        let goals = try XCTUnwrap(w.town.flatMap { HometownsGoals.of($0) })
        XCTAssertEqual(goals.items.filter(\.done).map(\.id), ["water90", "approval50"])
    }
}
