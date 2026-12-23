import XCTest
@testable import SRAppleApp

/// What Landgrab says on the line: the top of its map, a person's week beside
/// their face, and an outing's. People and places are made up.
final class LandgrabLineTests: XCTestCase {
    private func explored(total: Int = 9_000, today: Int = 0, week: Int = 0) -> LandgrabExplored {
        func figure(_ cells: Int) -> LandgrabFigure { LandgrabFigure(cells: cells, km2: Double(cells) * 0.002) }
        return LandgrabExplored(family: "The Lees", today: "2026-10-27", total: figure(total), todayNew: figure(today), weekNew: figure(week))
    }

    private func week(_ owners: [String?], truncated: Bool = false) -> LandgrabChanges {
        let square = [LandgrabPoint(lat: 40, lon: -73), LandgrabPoint(lat: 40.1, lon: -73), LandgrabPoint(lat: 40.1, lon: -73.1)]
        return LandgrabChanges(week: LandgrabWeekRange(start: "2026-10-26", end: "2026-11-01"), people: [],
                               hexes: owners.enumerated().map { LandgrabHex(id: $0.offset, polygon: square, owner: $0.element) }, changes: [], truncated: truncated)
    }

    private func said(_ changes: LandgrabChanges, _ label: String = "This week") -> String {
        Landgrab.lead(changes, weekLabel: label) { $0 == "me" ? "you" : ($0 ?? "nobody") }.spoken
    }

    // MARK: The family's ground

    func testTheTopOfTheFamilyMap() {
        XCTAssertEqual(Landgrab.lead(explored(today: 655, week: 1_000)).spoken, "The Lees have explored 18.0 km², 1.3 km² of it new today.")
        XCTAssertEqual(Landgrab.lead(explored(week: 1_000)).spoken, "The Lees have explored 18.0 km², 2.0 km² of it new this week.")
        XCTAssertEqual(Landgrab.lead(explored()).spoken, "The Lees have explored 18.0 km².")
        XCTAssertEqual(Landgrab.lead(explored(total: 0)).spoken, "The Lees haven't explored anywhere yet.")
    }

    func testWhatIsNewOfIt() {
        XCTAssertEqual(Landgrab.news(explored(today: 655, week: 1_000)), "1.3 km² new today, 2.0 km² this week")
        // On a Monday the week is the day.
        XCTAssertEqual(Landgrab.news(explored(today: 655, week: 655)), "1.3 km² new today")
        XCTAssertEqual(Landgrab.news(explored(week: 1_000)), "2.0 km² new this week")
        XCTAssertEqual(Landgrab.news(explored()), "Nothing new this week yet")
    }

    func testAHexOrTwoIsNotNone() {
        XCTAssertEqual(Landgrab.area(0.002), "<0.01 km²")
        XCTAssertEqual(Landgrab.area(0.006), "0.01 km²")
        XCTAssertEqual(Landgrab.area(0), "0 km²")
        XCTAssertEqual(Landgrab.news(explored(today: 1, week: 1)), "<0.01 km² new today")
    }

    // MARK: The week

    func testTheTopOfTheWeeksMap() {
        XCTAssertEqual(said(week(["Sam", "Sam", "me"])), "3 hexes changed hands this week, and Sam won the most.")
        XCTAssertEqual(said(week(["Sam", "me", "me"]), "Last week"), "3 hexes changed hands last week, and you won the most.")
        XCTAssertEqual(said(week(["Sam", "Sam"]), "Week of 14 Sep"), "2 hexes changed hands in the week of 14 Sep, all won by Sam.")
        XCTAssertEqual(said(week(["me"])), "1 hex changed hands this week, won by you.")
        // Nobody is ahead, so nobody is named.
        XCTAssertEqual(said(week(["Sam", "me"])), "2 hexes changed hands this week.")
        XCTAssertEqual(said(week([])), "No ground changed hands this week.")
        XCTAssertEqual(said(week([nil])), "1 hex changed hands this week.")
        // The site left the smallest out, so it was more than this.
        XCTAssertEqual(said(week(["Sam", "Sam", "me"], truncated: true)), "At least 3 hexes changed hands this week, and Sam won the most.")
    }

    func testAPersonsWeek() {
        let people = Landgrab.ranked([LandgrabPerson(id: "a", name: "Ann", won: 41, lost: 3, net: 38), LandgrabPerson(id: "b", name: "Bo", won: 19, lost: 0, net: 19),
                                      LandgrabPerson(id: "c", name: "Cy", won: 0, lost: 1_204, net: -1_204), LandgrabPerson(id: "d", name: "Di", won: 19, lost: 0, net: 19)])
        XCTAssertEqual(people.map { Landgrab.standing($0, tied: Landgrab.tied($0, in: people)) },
                       ["1st, won 41 hexes, lost 3", "Joint 2nd, won 19 hexes, lost none", "Joint 2nd, won 19 hexes, lost none", "4th, won none, lost 1,204"])
        XCTAssertEqual(people.map { Landgrab.share($0, in: people) }, [1, 0.5, 0.5, 0])
        // Nobody is up: no bar measures anything.
        XCTAssertEqual(Landgrab.share(people[3], in: [people[3]]), 0)
    }

    func testAnOuting() throws {
        let walk = LandgrabChange(id: "1", personId: "s", at: "2026-10-31T09:12:00Z", won: 18, from: [LandgrabSource(id: "j", hexes: 9), LandgrabSource(id: nil, hexes: 9)])
        XCTAssertEqual(Landgrab.outing(walk) { _ in "John" }, "Sat 09:12, 9 from John")
        XCTAssertEqual(Landgrab.wonLine(walk) { _ in "John" }, "won 18 hexes, 9 from John")
        let quiet = LandgrabChange(id: "2", personId: nil, won: 4)
        XCTAssertNil(Landgrab.outing(quiet) { _ in "John" })
        XCTAssertEqual(Landgrab.wonLine(quiet) { _ in "John" }, "won 4 hexes")
        // An older site counted what was taken and not whose it was.
        XCTAssertEqual(Landgrab.taken(LandgrabChange(id: "3", personId: "s", won: 6, taken: 2)) { _ in "John" }, "2 from others")
    }
}
