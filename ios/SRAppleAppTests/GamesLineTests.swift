import XCTest
@testable import SRAppleApp

/// Games' sentence, and what an invitation and a game in progress say.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class GamesLineTests: XCTestCase {

    private func said(invites: [GamesLine.Invite] = [], rooms: [GamesLine.Room] = [], known: Bool = true) -> String {
        GamesLine.sentence(known: known, invites: invites, rooms: rooms).spoken
    }

    private func invite(_ game: String, from host: String) -> GamesLine.Invite { .init(game: game, host: host) }
    private func move(_ game: String) -> GamesLine.Room { .init(game: game, host: "Sam", mine: true) }

    // MARK: - The sentence

    func testSomebodyAsking() {
        XCTAssertEqual(said(invites: [invite("Quiz Night", from: "Sam")]), "Sam has asked you to play Quiz Night.")
        XCTAssertEqual(said(invites: [invite("Quiz Night", from: "Sam"), invite("Tile Table", from: "Sam")]), "Sam has asked you to play Quiz Night and Tile Table.")
        XCTAssertEqual(said(invites: [invite("Tile Table", from: "Sam"), invite("Tile Table", from: "Sam")]), "Sam has asked you to play Tile Table.")
        XCTAssertEqual(said(invites: [invite("Quiz Night", from: "Sam"), invite("Tile Table", from: "Robin")]), "Sam and Robin have asked you to play.")
        XCTAssertEqual(said(invites: [invite("A", from: "Sam"), invite("B", from: "Sam"), invite("C", from: "Sam")]), "You have 3 invitations.")
    }

    func testYourMove() {
        XCTAssertEqual(said(rooms: [move("Homestead")]), "It’s your move in Homestead.")
        XCTAssertEqual(said(rooms: [move("Homestead"), move("Chess")]), "It’s your move in Homestead and Chess.")
        XCTAssertEqual(said(rooms: [move("Homestead"), move("Chess"), move("Chess")]), "It’s your move in 3 games.")
        XCTAssertEqual(said(invites: [invite("Quiz Night", from: "Sam")], rooms: [move("Homestead")]),
                       "Sam has asked you to play Quiz Night, and it’s your move in Homestead.")
    }

    /// A county has no turns: it has things waiting in it.
    func testACountyIsNeverYourMove() {
        let county = GamesLine.Room(game: "Hometowns", host: "Alex", mine: true, county: true)
        XCTAssertEqual(said(rooms: [county]), "Something is waiting in Hometowns.")
        XCTAssertEqual(said(rooms: [county, move("Chess")]), "It’s your move in Chess.")
    }

    func testNobodyWaitingOnYou() {
        XCTAssertEqual(said(rooms: [.init(game: "Homestead", host: "Sam", waitingFor: ["Robin"])]),
                       "Homestead is on the go, and nobody is waiting on you.")
        XCTAssertEqual(said(rooms: [.init(game: "Homestead", host: "Sam"), .init(game: "Tile Table", host: "Sam", stage: .lobby)]),
                       "2 games are on the go, and nobody is waiting on you.")
        XCTAssertEqual(said(), "No games on the go. Pick one and ask somebody in.")
    }

    /// The site says whose move it is only in a game played over days.
    func testAGameThatDoesNotSayWhoseMoveItIsIsNotSaidToWaitForNobody() {
        XCTAssertEqual(said(rooms: [.init(game: "Chess", host: "Sam", tells: false)]), "Chess is on the go.")
        XCTAssertEqual(said(rooms: [.init(game: "Homestead", host: "Sam"), .init(game: "Tile Table", host: "Sam", stage: .lobby, tells: false)]),
                       "2 games are on the go.")
    }

    func testAFinishedGameIsNotOnTheGo() {
        XCTAssertEqual(said(rooms: [.init(game: "Tile Table", host: "Sam", stage: .finished), .init(game: "Tile Table", host: "Sam", stage: .closed, mine: true)]),
                       "No games on the go. Pick one and ask somebody in.")
    }

    /// Before the site has answered nobody knows who is asking.
    func testBeforeTheLobbyAnswers() {
        XCTAssertEqual(said(known: false), "Pick a game to play.")
    }

    // MARK: - Stops

    func testAnInvitationSaysWhoAndWhoElse() {
        XCTAssertEqual(GamesLine.detail(.init(game: "Quiz Night", host: "Sam", players: ["Sam"], difficulty: "Medium")), "Sam asked you. Medium.")
        XCTAssertEqual(GamesLine.detail(.init(game: "Quiz Night", host: "Sam", players: ["Sam", "Robin"])), "Sam asked you, and Robin is in.")
        XCTAssertEqual(GamesLine.detail(.init(game: "Quiz Night", host: "Sam", players: ["Sam", "Robin", "Jo"], difficulty: "Hard")),
                       "Sam asked you, and Robin and Jo are in. Hard.")
    }

    func testAGameSaysWhoseMoveAndHowLongIsLeft() {
        XCTAssertEqual(GamesLine.words(.init(game: "Homestead", host: "Sam", mine: true, left: "21 h left")),
                       .init(detail: "21 h left, hosted by Sam", figure: "Your move", mine: true))
        XCTAssertEqual(GamesLine.words(.init(game: "Homestead", host: "Sam", mine: true)),
                       .init(detail: "Hosted by Sam", figure: "Your move", mine: true), "no clock yet: no promise of time")
        XCTAssertEqual(GamesLine.words(.init(game: "Homestead", host: "Sam", waitingFor: ["Rory", "Katie", "Sam"])),
                       .init(detail: "Waiting for Rory, Katie and Sam", figure: "Playing"))
        XCTAssertEqual(GamesLine.words(.init(game: "Tap Duel", host: "Alex", stage: .lobby)), .init(detail: "Hosted by Alex", figure: "Lobby"))
        XCTAssertEqual(GamesLine.words(.init(game: "Chess", host: "Alex", stage: .finished)).figure, "Finished")
    }

    func testACountySaysHowTheTownIsDoing() {
        XCTAssertEqual(GamesLine.words(.init(game: "Hometowns", host: "Alex", mine: true, county: true, left: "2 h left", summary: "Sunnyvale · Town")),
                       .init(detail: "Sunnyvale · Town", figure: "Waiting", mine: true), "a county never runs out of time")
        XCTAssertEqual(GamesLine.words(.init(game: "Hometowns", host: "Alex", county: true)), .init(detail: "Your county, hosted by Alex"))
    }
}
