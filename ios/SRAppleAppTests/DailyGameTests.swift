import XCTest
@testable import SRAppleApp

final class DailyGameTests: XCTestCase {
    private func day(guesses: String = "[]", done: Bool = false, solved: Bool = false, answer: String = "null",
                     others: String = "[]", mine: String = "null", tally: String = "null") throws -> DailyGame {
        let json = """
        {"date": "2026-12-27", "meId": "p_a",
         "word": {"length": 5, "max": 6, "guesses": \(guesses), "done": \(done), "solved": \(solved), "answer": \(answer)},
         "others": \(others),
         "question": {"text": "Who snores?", "people": [{"id": "p_a", "name": "Alex"}], "mine": \(mine), "tally": \(tally), "answered": 1},
         "yesterday": null, "streak": 0, "week": [], "serverNow": 1}
        """
        return try JSONDecoder().decode(DailyGame.self, from: Data(json.utf8))
    }

    private let row = #"{"word": "crane", "marks": ["absent","present","correct","absent","absent"]}"#

    func testTheCardSaysWhatIsLeftToDo() throws {
        XCTAssertEqual(DailyWords.card(try day()), "One word and one question. Nobody has played yet.")
        let sam = #"[{"id": "p_s", "name": "Sam", "done": true, "solved": null, "marks": null}]"#
        XCTAssertEqual(DailyWords.card(try day(others: sam)), "Sam has played. Your turn.")
        XCTAssertEqual(DailyWords.card(try day(guesses: "[\(row)]", others: sam)), "5 guesses left.")
        XCTAssertEqual(DailyWords.card(try day(guesses: "[\(row)]", done: true, solved: true, answer: #""crane""#)),
                       "Word done. Now the question: Who snores?")
        let finished = try day(guesses: "[\(row)]", done: true, solved: true, answer: #""crane""#, mine: #""p_a""#, tally: "[]")
        XCTAssertEqual(DailyWords.card(finished), "Got it first time! A new one tomorrow.")
        XCTAssertTrue(finished.finished)
    }

    func testOthersStayHiddenUntilTheSiteShowsThem() throws {
        let sam = #"[{"id": "p_s", "name": "Sam", "done": true, "solved": null, "marks": null}]"#
        XCTAssertEqual(DailyWords.other(try day(others: sam).others[0]), "Finished")
        let shown = #"[{"id": "p_s", "name": "Sam", "done": true, "solved": true, "marks": [["absent"],["correct"]]}]"#
        XCTAssertEqual(DailyWords.other(try day(others: shown).others[0]), "Got it in 2")
    }

    func testTheVerdict() {
        func v(_ id: String, _ n: Int) -> DailyGame.Votes { DailyGame.Votes(id: id, name: id, votes: n) }
        XCTAssertNil(DailyWords.verdict([]))
        XCTAssertEqual(DailyWords.verdict([v("Sam", 1)]), "One answer so far.")
        XCTAssertEqual(DailyWords.verdict([v("Sam", 3)]), "Everyone says Sam.")
        XCTAssertEqual(DailyWords.verdict([v("Sam", 2), v("Kit", 1)]), "Sam, with 2 of 3.")
        XCTAssertEqual(DailyWords.verdict([v("Kit", 1), v("Sam", 1)]), "Kit and Sam are level.")
    }

    // MARK: - Who to ask

    private func memory(_ name: String = #function) -> GameInviteMemory {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return GameInviteMemory(defaults: defaults)
    }

    func testTheSamePeopleAreAskedAgain() {
        let m = memory()
        XCTAssertEqual(m.suggestion(game: "azul", people: ["a", "b"], fewest: 2, most: 4), [])
        m.remember(game: "azul", invited: ["a", "b"])
        XCTAssertEqual(m.suggestion(game: "azul", people: ["a", "b", "c"], fewest: 2, most: 4), ["a", "b"])
        // Somebody no longer in the family is not asked.
        XCTAssertEqual(m.suggestion(game: "azul", people: ["b"], fewest: 2, most: 4), ["b"])
        // A new game that needs company offers the last company kept…
        XCTAssertEqual(m.suggestion(game: "homestead", people: ["a", "b"], fewest: 3, most: 5), ["a", "b"])
        // …unless it does not fit, or the game can be played alone.
        XCTAssertEqual(m.suggestion(game: "chess", people: ["a", "b"], fewest: 2, most: 2), [])
        XCTAssertEqual(m.suggestion(game: "boggle", people: ["a", "b"], fewest: 1, most: nil), [])
    }

    func testAGamePlayedAloneStaysAlone() {
        let m = memory()
        m.remember(game: "azul", invited: ["a"])
        m.remember(game: "boggle", invited: [])
        XCTAssertEqual(m.suggestion(game: "boggle", people: ["a"], fewest: 1, most: nil), [])
        XCTAssertEqual(m.suggestion(game: "azul", people: ["a"], fewest: 2, most: 4), ["a"])
    }

    func testChessWithOneOtherPersonNeedsNoPicking() {
        XCTAssertEqual(memory().suggestion(game: "chess", people: ["a"], fewest: 2, most: 2), ["a"])
    }

    // MARK: - Family bests

    func testAPhonesBestsAreReadFromTheGames() {
        let name = #function
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        XCTAssertEqual(FamilyBests.onPhone(defaults: defaults), [])
        var snake = SnakeRecords()
        snake.bests = ["classic": SnakeBest(score: 90, length: 9, games: 1), "maze.pillars": SnakeBest(score: 120, length: 12, games: 1)]
        SnakeRecordStore(defaults: defaults).save(snake)
        var merge = Merge2048Book()
        merge.note(size: Merge2048Size.allCases[0], score: 400, biggest: 64)
        Merge2048Store(defaults: defaults).saveBook(merge)
        var hops = SkyHopRecords()
        _ = hops.record(mode: .endless, day: "2026-12-27", score: 80, metres: 70, stars: 2, zapped: false)
        _ = hops.record(mode: .today, day: "2026-12-27", score: 95, metres: 90, stars: 1, zapped: false)
        SkyHopRecordStore(defaults: defaults).save(hops)
        let every = FamilyBests.onPhone(defaults: defaults)
        XCTAssertEqual(every.first, PhoneBest(game: "sky-hop", title: "Sky Hop", score: 95, detail: "90 m"))
        let bests = Array(every.dropFirst())
        XCTAssertEqual(bests.map(\.game), ["snake", "merge-2048"])
        XCTAssertEqual(bests[0].score, 120)
        XCTAssertEqual(bests[0].detail, "Maze")
        XCTAssertEqual(FamilyBests.unsent(bests, sent: ["snake": 120]).map(\.game), ["merge-2048"])
        XCTAssertEqual(FamilyBests.unsent(bests, sent: ["snake": 90, "merge-2048": 400]).map(\.game), ["snake"])
    }

    func testTheCards() {
        let row = FamilyBests.Row.init
        let cards = FamilyBests.cards(
            boards: ["snake": [row("p_s", "Sam", 240), row("p_a", "Alex", 100)], "pinball": [row("p_s", "Sam", 48250)],
                     "merge-2048": [row("p_a", "Alex", 900)], "chess": [row("p_s", "Sam", 1)]],
            meId: "p_a", onPhone: [PhoneBest(game: "snake", title: "Snake", score: 300, detail: nil)])
        XCTAssertEqual(cards.map(\.game), ["snake", "merge-2048", "pinball"])
        // This phone's figure counts before the site has it.
        XCTAssertEqual(cards[0], FamilyBests.Card(game: "snake", leader: "You 300", me: "Sam has 240", leading: true))
        XCTAssertEqual(cards[1].me, "Nobody else has tried")
        XCTAssertEqual(cards[2], FamilyBests.Card(game: "pinball", leader: "Sam 48,250", me: "You haven’t played", leading: false))
        XCTAssertEqual(FamilyBests.figure(1_234_567), "1,234,567")
    }
}
