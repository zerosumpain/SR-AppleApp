import XCTest
@testable import SRAppleApp

/// Family's sentence, its places, and what happens next.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class FamilyLineTests: XCTestCase {

    private func person(_ name: String, me: Bool = false, moving: String? = nil, seen: String? = nil, battery: Int? = nil,
                        lost: Bool = false) -> FamilyLine.Person {
        .init(subject: name.lowercased(), name: name, me: me, moving: moving, seen: seen, battery: battery, lost: lost)
    }

    private func place(_ name: String, _ kind: FamilyLine.Place.Kind, _ people: [FamilyLine.Person]) -> FamilyLine.Place {
        .init(name: name, kind: kind, people: people)
    }

    private func place(_ name: String, _ people: [FamilyLine.Person]) -> FamilyLine.Place { place(name, .at, people) }

    private func said(_ places: [FamilyLine.Place]) -> String { FamilyLine.sentence(places).spoken }

    private var you: FamilyLine.Person { person("Alex", me: true) }
    private var hidden: FamilyLine.Place { place("Not sharing", .absent, [person("Kit")]) }

    // MARK: - The sentence

    func testEveryoneHome() {
        XCTAssertEqual(said([place("Home", .home, [you, person("Sam")])]), "Everyone is home.")
        XCTAssertEqual(said([place("Home", .home, [you])]), "You’re home.")
        XCTAssertEqual(said([place("Home", .home, [person("Sam")])]), "Sam is home.")
    }

    /// Nobody speaks for somebody who is not sharing.
    func testSomebodyNotSharingIsNeverSaidToBeHome() {
        XCTAssertEqual(said([place("Home", .home, [you, person("Sam")]), hidden]), "Everyone sharing is home.")
        XCTAssertEqual(said([place("Home", .home, [you, person("Jo")]), place("School", [person("Sam")]), hidden]),
                       "Sam is at School. You and Jo are home.")
    }

    func testWhoIsOutAndWhere() {
        let home = place("Home", .home, [you, person("Jo")])
        XCTAssertEqual(said([home, place("School", [person("Sam")])]), "Sam is at School. Everyone else is home.")
        XCTAssertEqual(said([home, place("School", [person("Sam")]), place("Station Road", .near, [person("Robin", moving: "travelling")])]),
                       "Sam is at School and Robin is travelling. Everyone else is home.")
        XCTAssertEqual(said([place("Home", .home, [you]), place("Station Road", .near, [person("Sam"), person("Robin")])]),
                       "Sam and Robin are near Station Road. You’re home.")
    }

    func testThreePlacesAreNamesAndNotAList() {
        let out = [place("School", [person("Sam")]), place("Pool", [person("Robin")]), place("Out", .out, [person("Jo")])]
        XCTAssertEqual(said([place("Home", .home, [you])] + out), "Sam, Robin and Jo are out. You’re home.")
        XCTAssertEqual(said(out + [place("Office", [you, person("Casey")])]), "5 people are out.")
    }

    func testEveryoneTogetherSomewhereElse() {
        XCTAssertEqual(said([place("The Reservoir", [you, person("Sam"), person("Jo")])]), "Everyone is at The Reservoir.")
        XCTAssertEqual(said([place("The Reservoir", [you, person("Sam")]), hidden]), "You and Sam are at The Reservoir.")
        XCTAssertEqual(said([place("Leeds", [you])]), "You’re at Leeds.")
    }

    func testWhereSomebodyWasLastIsSaidAsThat() {
        XCTAssertEqual(said([place("Home", .home, [you, person("Jo")]), place("The Reservoir", .last, [person("Kit")])]),
                       "Kit was last at The Reservoir. Everyone else is home.")
    }

    /// With others out, somebody last seen two hours ago is left to their
    /// stop: not said to be out, and nobody says the rest are all home.
    func testSomebodyLostIsNotSaidToBeOut() {
        let lost = place("The Reservoir", .last, [person("Kit")])
        XCTAssertEqual(said([place("Home", .home, [person("Robin")]), place("Bethesda Terrace", .near, [person("Alex", me: true, moving: "walking")]),
                             place("School", [person("Sam")]), lost, place("Not sharing", .absent, [person("Pat")])]),
                       "You’re walking and Sam is at School. Robin is home.")
        XCTAssertEqual(said([place("Home", .home, [you, person("Jo")]), place("School", [person("Sam")]), lost]),
                       "Sam is at School. You and Jo are home.")
        XCTAssertEqual(said([place("School", [person("Sam"), person("Jo")]), lost]), "Sam and Jo are at School.")
    }

    /// The last word from a phone at home is where it was, not where it is.
    func testEveryoneHomeIsNeverHoursOld() {
        let kit = person("Kit", lost: true), robin = person("Robin", lost: true)
        XCTAssertEqual(said([place("Home", .home, [you, person("Sam"), kit])]), "Kit was last at home. Everyone else is home.")
        XCTAssertEqual(said([place("Home", .home, [you, robin, kit])]), "Robin and Kit were last at home. You’re home.")
        XCTAssertEqual(said([place("Home", .home, [person("Alex", me: true, lost: true), kit])]), "Everyone was last at home.")
        XCTAssertEqual(said([place("Home", .home, [you, person("Jo"), kit]), place("School", [person("Sam")])]),
                       "Sam is at School. You and Jo are home.", "with somebody out, Kit is left to the stop")
        XCTAssertEqual(said([place("School", [person("Sam"), kit]), place("Home", .home, [you])]), "Sam is at School. You’re home.")
    }

    /// Lost in three places is not out in three places.
    func testSeveralLostAreNotSaidToBeOut() {
        let lost = ["Sam", "Robin", "Kit"].map { place("\($0)’s", .last, [person($0, lost: true)]) }
        XCTAssertEqual(said([place("Home", .home, [you])] + lost), "Sam, Robin and Kit have been quiet for a while. You’re home.")
    }

    /// The site has no name for most of the places people go: it says how far
    /// from home they are.
    func testADistanceIsNotAPlace() {
        XCTAssertEqual(said([place("Home", .home, [you]), place("2.5 km from home", .near, [person("Sam")])]), "Sam is 2.5 km from home. You’re home.")
        XCTAssertEqual(said([place("Home", .home, [you]), place("4 km from home", .last, [person("Kit", lost: true)])]),
                       "Kit was last 4 km from home. You’re home.")
        XCTAssertEqual(said([place("12 km from home", .near, [you, person("Sam")])]), "Everyone is 12 km from home.")
    }

    func testNobodyPlaced() {
        XCTAssertEqual(said([]), "Nobody is sharing a place yet.")
        XCTAssertEqual(said([hidden]), "Nobody is sharing a place yet.")
    }

    // MARK: - A place

    func testAPlaceSaysWhoAndOnePersonSaysHow() {
        XCTAssertEqual(FamilyLine.detail(place("Home", .home, [you, person("Jo"), person("Casey")])), "You, Jo and Casey")
        XCTAssertEqual(FamilyLine.detail(place("School", [person("Sam", seen: "seen 3m ago", battery: 64)])), "Sam, seen 3m ago")
        XCTAssertEqual(FamilyLine.detail(place("Town", [person("Robin", moving: "walking", seen: "seen now", battery: 8)])),
                       "Robin, walking, seen now, 8% battery")
    }

    func testTheSitesLocationIsASighting() {
        XCTAssertEqual(FamilyLine.seen("Location 12m ago"), "seen 12m ago")
        XCTAssertEqual(FamilyLine.seen("Location just now"), "seen just now")
        XCTAssertEqual(FamilyLine.seen("Seen 6m ago"), "seen 6m ago")
        XCTAssertNil(FamilyLine.seen(nil))
    }

    func testAPlaceKeepsItsNameWhoeverIsInIt() {
        XCTAssertEqual(place("Leisure Centre", []).id, "leisure centre")
        XCTAssertEqual(hidden.id, "absent")
    }

    // MARK: - What happens next

    private func move(_ name: String, to: String, me: Bool = false, arriving: Bool = false, due: Bool = false,
                      stands: String = "11 of 18 weekdays") -> FamilyLine.Words {
        FamilyLine.words(.init(name: name, me: me, to: to, arriving: arriving, leave: "15:40", from: "16:02", until: "16:10", due: due, stands: stands))
    }

    func testAMoveSaysWhenAndWhatTheGuessStandsOn() {
        XCTAssertEqual(move("Sam", to: "Home"), .init(title: "Sam heads home", detail: "Back 16:02 to 16:10, as on 11 of 18 weekdays", figure: "15:40"))
        XCTAssertEqual(move("Sam", to: "School").title, "Sam leaves for School")
        XCTAssertEqual(move("Alex", to: "Office", me: true).title, "You leave for Office")
    }

    func testAMoveUnderWaySaysWhenItEnds() {
        XCTAssertEqual(move("Alex", to: "Office", arriving: true, stands: "4 similar trips"),
                       .init(title: "Alex gets to Office", detail: "On the way. There by 16:10, from 4 similar trips", figure: "16:02"))
        XCTAssertEqual(move("Sam", to: "Home", arriving: true).title, "Sam gets home")
    }

    func testAMoveThatHasNotHappenedIsDue() {
        XCTAssertEqual(move("Sam", to: "School", due: true),
                       .init(title: "Sam leaves for School", detail: "Usually 15:40, as on 11 of 18 weekdays", figure: "Due", tone: .warn))
    }

    func testTheDiarySaysWhoWhereAndWhen() {
        XCTAssertEqual(FamilyLine.diary(who: ["Robin"], place: "Leisure Centre", starts: "16:45"), "Robin at Leisure Centre, starts 16:45")
        XCTAssertEqual(FamilyLine.diary(who: [], place: "Leisure Centre", starts: "16:45"), "Leisure Centre, starts 16:45")
        XCTAssertEqual(FamilyLine.diary(who: ["Sam", "Robin"], place: "", starts: "16:45"), "Sam and Robin, starts 16:45")
        XCTAssertEqual(FamilyLine.diary(who: [], place: "", starts: "16:45"), "Starts 16:45")
    }
}
