import XCTest
@testable import SRAppleApp

/// What the pages about routes say, and what a route would be for you. Every
/// figure and every place here is made up.
final class RouteLineTests: XCTestCase {
    private let today = ReadWords.Day(year: 2026, month: 12, day: 23)
    private var loop: RouteLine.Route { .init(sport: "walk", metres: 8040, climb: 96, seconds: 6120) }

    private func walk(_ ago: Int, _ km: Double, _ minutes: Double, climb: Double? = nil, sport: String = "walk") -> RouteLine.Past {
        .init(id: "\(sport)-\(ago)-\(km)", sport: sport, day: .init(number: today.number - ago), metres: km * 1000, seconds: minutes * 60, climb: climb)
    }

    private func log(_ outings: [RouteLine.Past], whole: Bool = false) -> RouteLine.Log { .init(outings: outings, whole: whole, today: today) }

    /// Twelve walks of 4 km in 48 minutes, five days apart, and twelve more a
    /// little slower in the months before.
    private var steady: RouteLine.Log {
        log((0..<12).map { walk($0 * 5 + 1, 4, 48, climb: 32) } + (0..<12).map { walk($0 * 8 + 100, 5, 62.5, climb: 40) })
    }

    // MARK: - How long

    func testATimeIsYourOwnPaceOverTheDistance() throws {
        let stop = try XCTUnwrap(RouteLine.time(loop, steady))
        XCTAssertEqual(stop.title, "How long for you")
        XCTAssertEqual(stop.figure, "1h 36m", "8.04 km at twelve minutes each")
        XCTAssertEqual(stop.detail, "At 12:00 /km, your pace over 12 walks in the last three months. The site allows 1h 42m")
    }

    func testAPaceIsAllTheTimeOverAllTheDistance() throws {
        // A long quick one counts for more than a short slow one.
        let pace = try XCTUnwrap(RouteLine.pace("walk", log([walk(1, 10, 100), walk(2, 1, 20), walk(3, 1, 20), walk(4, 1, 20)])))
        XCTAssertEqual(pace.perKm, 160 * 60 / 13, accuracy: 0.01)
        XCTAssertEqual(pace.outings, 4)
        XCTAssertNil(pace.half, "four have no middle half worth giving")
    }

    func testTheMiddleHalfOfThemSaysHowFarOutItCouldBe() throws {
        let some = (0..<9).map { walk($0 + 1, 4, 40 + Double($0) * 2) }
        let stop = try XCTUnwrap(RouteLine.time(.init(metres: 8000), log(some, whole: true)))
        XCTAssertEqual(stop.figure, "1h 36m")
        XCTAssertEqual(stop.detail, "At 12:00 /km, your pace over 9 walks in the last three months. Half of them would put it between 1h 28m and 1h 44m")
        XCTAssertEqual(RouteLine.time(.init(metres: 8000), log(some))?.detail,
                       "At 12:00 /km, your pace over your last 9 walks. Half of them would put it between 1h 28m and 1h 44m",
                       "there may have been more in those three months than are here")
    }

    func testTooFewLatelyIsTheSitesTimeAndSaysSo() throws {
        let few = log([walk(1, 4, 48), walk(2, 4, 48), walk(3, 4, 48), walk(120, 4, 48), walk(4, 5, 25, sport: "run")])
        XCTAssertNil(RouteLine.pace("walk", few), "one was longer ago than that, and one was a run")
        let stop = try XCTUnwrap(RouteLine.time(loop, few))
        XCTAssertEqual(stop.title, "How long")
        XCTAssertEqual(stop.figure, "1h 42m")
        XCTAssertEqual(stop.detail, "What the site allows for it. There are too few walks in the last three months to go by your own pace")
        var lost = log([])
        lost.known = false
        XCTAssertEqual(RouteLine.time(loop, lost)?.detail, "What the site allows for it", "the log never came, so it says nothing of how many there are")
        XCTAssertNil(RouteLine.time(.init(metres: 8040), few), "nothing to go on is nothing said")
        let newest = log([walk(1, 4, 48), walk(4, 5, 25, sport: "run"), walk(6, 5, 25, sport: "run")])
        XCTAssertEqual(RouteLine.time(loop, newest)?.detail, "What the site allows for it. There are too few walks in your last 3 outings to go by your own pace",
                       "it cannot speak for three months it has not got")
    }

    func testARideGoesBySpeed() throws {
        let rides = log((1...5).map { walk($0, 20, 60, sport: "ride") })
        let stop = try XCTUnwrap(RouteLine.time(.init(sport: "ride", metres: 30_000), rides))
        XCTAssertEqual(stop.figure, "1h 30m")
        XCTAssertEqual(stop.detail, "At 20.0 km/h, your speed over your last 5 rides")
    }

    func testAPaceLatelyBesideThePaceBefore() throws {
        let stop = try XCTUnwrap(RouteLine.lately("walk", steady))
        XCTAssertEqual(stop.figure, "12:00 /km")
        XCTAssertEqual(stop.detail, "Quicker than the three months before, at 12:30 /km")
        XCTAssertEqual(stop.trend?.values.count, 12)
        // Half of the three months before is not the three months before.
        XCTAssertNil(RouteLine.lately("walk", log(steady.outings.filter { today.number - $0.day.number < 150 })))
        let level = log((0..<40).map { walk($0 * 5 + 1, 4, 48) })
        XCTAssertEqual(RouteLine.lately("walk", level)?.detail, "Level with the three months before")
        let slower = log((0..<18).map { walk($0 * 5 + 1, 4, 50) } + (0..<20).map { walk($0 * 5 + 95, 4, 48) })
        XCTAssertEqual(RouteLine.lately("walk", slower)?.detail, "Slower than the three months before, at 12:00 /km")
    }

    // MARK: - How far, beside what you do

    func testWhereItComesAmongYourOutings() throws {
        let place = try XCTUnwrap(RouteLine.place(loop, steady))
        XCTAssertEqual(place.title, "Beside your walks")
        XCTAssertEqual(place.figure, "8.04 km")
        XCTAssertEqual(place.detail, "Further than any of your last 24 walks")
        XCTAssertEqual([place.low, place.middle, place.high], ["4.0 km", "4.5 km", "5.0 km"])
        XCTAssertEqual(place.place, 1)

        XCTAssertEqual(RouteLine.place(.init(metres: 4500), steady)?.detail, "Further than 12 of your last 24 walks")
        XCTAssertEqual(RouteLine.place(.init(metres: 4500), steady)?.place, 0.5)
        XCTAssertEqual(RouteLine.place(.init(metres: 2000), steady)?.detail, "Shorter than any of your last 24 walks")
        let spread = log((1...10).map { walk($0, Double($0), Double($0) * 12) }, whole: true)
        XCTAssertEqual(RouteLine.place(.init(metres: 3500), spread)?.detail, "Shorter than 7 of your 10 walks", "all there have been, so not the last of them")
        // As far as one of them is neither side of it.
        XCTAssertEqual(try XCTUnwrap(RouteLine.place(.init(metres: 1000), spread)).place, 0.05, accuracy: 0.001)
        XCTAssertNil(RouteLine.place(loop, log([walk(1, 4, 48), walk(2, 4, 48), walk(3, 4, 48)])), "three are not a crowd to be placed in")
    }

    func testTheLastAboutThisFar() throws {
        let outings = [walk(12, 7.4, 88), walk(20, 3, 36), walk(30, 8.8, 100), walk(41, 9.4, 110), walk(55, 7, 84), walk(80, 8, 96)]
        let like = try XCTUnwrap(RouteLine.like(loop, log(outings)))
        XCTAssertEqual(like.heading, "The last about this far")
        XCTAssertEqual(like.outing, outings[0])
        XCTAssertEqual(like.words, "Five of your last 6 walks were about this far, the last of them 12 days ago. They usually took 1h 36m.")

        let one = try XCTUnwrap(RouteLine.like(loop, log([walk(1, 3, 36), walk(2, 3, 36), walk(3, 3, 36), walk(60, 8, 96)])))
        XCTAssertEqual(one.outing.metres, 8000)
        XCTAssertEqual(one.words, "One of your last 4 walks was about this far, 2 months ago.")
        // Two outings are not enough to say how many of them were, but one is
        // still the last that was.
        XCTAssertEqual(RouteLine.like(loop, log([walk(1, 8, 96), walk(2, 3, 36)]))?.words, "That was yesterday.")
    }

    func testNoneOfThemWasAboutThisFar() throws {
        let like = try XCTUnwrap(RouteLine.like(loop, steady))
        XCTAssertEqual(like.heading, "The nearest to it")
        XCTAssertEqual(like.outing.metres, 5000)
        XCTAssertEqual(like.words, "None of your last 24 walks was about this far.")
        XCTAssertEqual(steady.ago(like.outing), 100, "the newest of the ones as near")
        XCTAssertNil(RouteLine.like(loop, log([walk(1, 3, 36)])))
        XCTAssertNil(RouteLine.like(loop, log([])))
    }

    func testHowLongAgo() {
        let said = [0, 1, 2, 13, 14, 45, 60, 364, 730, 1200].map { RouteLine.ago($0) }
        XCTAssertEqual(said, ["today", "yesterday", "2 days ago", "13 days ago", "2 weeks ago", "6 weeks ago", "2 months ago", "12 months ago", "2 years ago", "3 years ago"])
    }

    // MARK: - The ground

    func testClimbToTheKilometreInWords() throws {
        XCTAssertEqual(RouteLine.ground(.init(metres: 10_000, climb: 60)), .flat)
        XCTAssertEqual(RouteLine.ground(loop), .rolling)
        XCTAssertEqual(RouteLine.ground(.init(metres: 5000, climb: 160)), .hilly)
        XCTAssertNil(RouteLine.ground(.init(metres: 5000)), "a height nobody measured is not flat")

        let stop = try XCTUnwrap(RouteLine.climb(loop, steady))
        XCTAssertEqual(stop.figure, "96 m")
        XCTAssertEqual(stop.detail, "Rolling ground, 12 m to the kilometre. Your walks lately have had 8, so this is hillier than usual")
        XCTAssertEqual(RouteLine.climb(.init(metres: 8000, climb: 72), steady)?.detail,
                       "Flat ground, 9 m to the kilometre. Your walks lately have had 8, so this is much as usual")
        XCTAssertEqual(RouteLine.climb(.init(metres: 8000, climb: 8), steady)?.detail,
                       "Flat ground, 1 m to the kilometre. Your walks lately have had 8, so this is flatter than usual")
        // The outings the phone caught by itself have no heights.
        XCTAssertEqual(RouteLine.climb(loop, log((1...6).map { walk($0, 4, 48) }))?.detail, "Rolling ground, 12 m to the kilometre")
        XCTAssertNil(RouteLine.climb(.init(metres: 8000), steady))
    }

    /// The page has opened on its climb, and says that only once.
    func testUnderItsClimbIsOnlyHowThatIsBesideYours() throws {
        let stop = try XCTUnwrap(RouteLine.climb(loop, steady, headed: true))
        XCTAssertEqual(stop.title, "Hillier than usual")
        XCTAssertEqual(stop.detail, "12 m of climb to the kilometre, and your walks lately have had 8")
        XCTAssertNil(stop.figure)
        XCTAssertEqual(RouteLine.climb(.init(metres: 8000, climb: 72), steady, headed: true)?.title, "As much climb as usual")
        XCTAssertEqual(RouteLine.climb(.init(metres: 8000, climb: 8), steady, headed: true)?.title, "Flatter than usual")
        XCTAssertNil(RouteLine.climb(loop, log((1...6).map { walk($0, 4, 48) }), headed: true), "nothing to put it beside is nothing to add")
    }

    // MARK: - The week it would make

    func testWhatItWouldBringTheWeekTo() throws {
        let weeks = (1...60).map { walk($0 * 3, 4, 48) }
        let stop = try XCTUnwrap(RouteLine.week(loop, log(weeks)))
        XCTAssertEqual(stop.figure, "16.0 km")
        XCTAssertEqual(stop.detail, "On top of 8.0 km of walks in the last seven days. Your walks have averaged 9.0 km a week lately, and nothing since June has come to as much")
        let once = log(weeks + [walk(80, 9, 110)])
        XCTAssertEqual(RouteLine.week(loop, once)?.detail,
                       "On top of 8.0 km of walks in the last seven days. Your walks have averaged 9.0 km a week lately, and you last did as much in the week to 10 Oct")
        let long = log(weeks + [walk(400, 20, 240)])
        XCTAssertEqual(RouteLine.week(loop, long)?.detail,
                       "On top of 8.0 km of walks in the last seven days. Your walks have averaged 9.0 km a week lately, and you last did as much in the week to 24 Nov 2025")
        XCTAssertEqual(RouteLine.week(loop, log(weeks, whole: true))?.detail,
                       "On top of 8.0 km of walks in the last seven days. Your walks have averaged 9.0 km a week lately, so this would be your biggest yet")
    }

    func testAWeekWithNoneInItAndAWeekThereIsTooLittleToSayAbout() throws {
        let rested = log((3...60).map { walk($0 * 3, 4, 48) })
        XCTAssertEqual(RouteLine.week(.init(metres: 4000), rested)?.figure, "4.0 km")
        XCTAssertTrue(try XCTUnwrap(RouteLine.week(.init(metres: 4000), rested)?.detail).hasPrefix("With no walks in the last seven days. Your walks have averaged"))
        XCTAssertNil(RouteLine.week(loop, log((1...10).map { walk($0 * 3, 4, 48) })), "the log does not go back two months")
        XCTAssertNil(RouteLine.week(loop, log([walk(1, 4, 48), walk(90, 4, 48)])), "nothing in those two months to average")
    }

    // MARK: - The light

    func testTheLatestToSetOff() throws {
        let stop = try XCTUnwrap(RouteLine.light(sunset: 15.77, hours: 7.5, takes: 5760, loop: true))
        XCTAssertEqual(stop.figure, "14:10", "14:10 and a half, given to the five minutes before")
        XCTAssertEqual(stop.detail, "The latest to set off and be back by sunset, which is 15:46")
        XCTAssertEqual(RouteLine.light(sunset: 15.77, hours: 7.5, takes: 5760, loop: false)?.detail, "The latest to set off and be there by sunset, which is 15:46")
        let long = try XCTUnwrap(RouteLine.light(sunset: 15.77, hours: 7.5, takes: 30_000, loop: true))
        XCTAssertNil(long.figure)
        XCTAssertEqual(long.detail, "There is 7h 30m of daylight today, and this would take longer")
        // Too late to be back today is about tomorrow.
        let later = try XCTUnwrap(RouteLine.light(sunset: 15.77, hours: 7.5, takes: 5760, loop: true, tomorrow: true))
        XCTAssertEqual(later.title, "Before dark tomorrow")
        XCTAssertEqual(later.figure, "14:10")
        XCTAssertEqual(RouteLine.light(sunset: 15.77, hours: 7.5, takes: 30_000, loop: true, tomorrow: true)?.detail, "There is 7h 30m of daylight, and this would take longer")
    }

    // MARK: - Sentences

    func testOneRouteInASentence() {
        XCTAssertEqual(RouteLine.one(loop, steady).spoken, "A rolling 8.04 km walk, about 1h 36m at your pace. Further than you usually go.",
                       "how many of them is for the stop under it, not for both")
        XCTAssertEqual(RouteLine.one(.init(metres: 2000), steady).spoken, "A 2.00 km walk, about 24m at your pace. Shorter than you usually go.")
        XCTAssertEqual(RouteLine.one(.init(metres: 4500), steady).spoken, "A 4.50 km walk, about 54m at your pace. About as far as you usually go.")
        XCTAssertEqual(RouteLine.one(loop, log([])).spoken, "A rolling 8.04 km walk, about 1h 42m.")
        XCTAssertEqual(RouteLine.one(.init(sport: "ride", metres: 80_000), log([])).spoken, "An 80.0 km ride.")
        XCTAssertEqual(RouteLine.one(.init(sport: "ride", metres: 40_000), log((1...5).map { walk($0, 20, 60, sport: "ride") })).spoken,
                       "A 40.0 km ride, about 2h at your speed. Further than you usually go.")
        var all = steady
        all.whole = true
        XCTAssertEqual(RouteLine.one(loop, all).spoken, "A rolling 8.04 km walk, about 1h 36m at your pace. It would be your furthest walk yet.")
    }

    func testAnBeforeANumberThatSoundsLikeOne() {
        XCTAssertEqual(["8.04 km walk", "11.2 km walk", "18.0 km run", "80.0 km ride", "1.80 km walk", "110 km ride", "hilly 8 km walk", "outing"].map { RouteLine.article($0) },
                       ["An", "An", "An", "An", "A", "A", "A", "An"])
    }

    func testTheSavedOnes() {
        XCTAssertEqual(RouteLine.saved([], offline: 0).spoken, "No routes saved yet. Plan one, or keep one that is already waymarked near you.")
        XCTAssertEqual(RouteLine.saved([loop], offline: 0).spoken, "One route saved, an 8.04 km walk.")
        XCTAssertEqual(RouteLine.saved([loop], offline: 1).spoken, "One route saved, an 8.04 km walk. It works with no signal.")
        let two = [loop, RouteLine.Route(sport: "run", metres: 9820)]
        XCTAssertEqual(RouteLine.saved(two, offline: 0).spoken, "Two routes saved, the longest 9.82 km.")
        XCTAssertEqual(RouteLine.saved(two, offline: 1).spoken, "Two routes saved, the longest 9.82 km. One of them works with no signal.")
        XCTAssertEqual(RouteLine.saved(two, offline: 2).spoken, "Two routes saved, the longest 9.82 km. They all work with no signal.")
        XCTAssertEqual(RouteLine.saved(two + two, offline: 3).spoken, "Four routes saved, the longest 9.82 km. Three of them work with no signal.")
    }

    func testASavedOneInTheList() {
        XCTAssertEqual(RouteLine.row(loop, steady, published: false, offline: false), "Walk, 96 m up, about 1h 36m at your pace")
        XCTAssertEqual(RouteLine.row(loop, log([]), published: true, offline: true), "Walk, 96 m up, about 1h 42m. Published route. Works with no signal")
        XCTAssertEqual(RouteLine.row(.init(sport: "ride", metres: 30_000), log([]), published: false, offline: false), "Ride")
    }

    func testTheSavedOnesWithoutTheSite() {
        XCTAssertEqual(RouteLine.unanswered(offline: 0).spoken, "Your routes didn\u{2019}t come. Nothing is lost. Try again in a moment.")
        XCTAssertEqual(RouteLine.unanswered(offline: 1).spoken, "Your routes didn\u{2019}t come. The one with its map on this iPhone still opens.")
        XCTAssertEqual(RouteLine.unanswered(offline: 3).spoken, "Your routes didn\u{2019}t come. The three with maps on this iPhone still open.")
        XCTAssertEqual(RouteLine.unanswered(offline: 0).runs.first?.weight, .bad)
    }

    // MARK: - The picture over a list of them

    func testEachOneStandsAtHowFarItIs() {
        let spread = RouteSpread([8040, 9820])
        XCTAssertTrue(spread.drawable)
        XCTAssertTrue(spread.numbered)
        XCTAssertEqual(spread.marks.map(\.id), [1, 2], "numbered as the list is")
        XCTAssertEqual(spread.marks.map(\.level), [0, 0])
        XCTAssertLessThan(spread.marks[0].across, spread.marks[1].across)
        XCTAssertEqual(spread.scale.floor, 0, "a distance starts at nought")
        XCTAssertNil(spread.note)
        XCTAssertFalse(RouteSpread([8040]).drawable, "one of them is not a picture")
    }

    func testOnesAboutAsFarAsEachOtherAreStacked() {
        let spread = RouteSpread([8000, 8200, 3000, 8100, 12_000])
        XCTAssertEqual(spread.marks.map(\.id), [1, 2, 3, 4, 5])
        XCTAssertEqual(spread.marks.map(\.level), [0, 2, 0, 1, 0])
        XCTAssertEqual(spread.levels, 3)
        XCTAssertTrue(spread.numbered)
        // Too many in one place for a number each: smaller, and nearer together.
        let many = RouteSpread((0..<30).map { 7000 + Double($0 % 6) * 100 })
        XCTAssertFalse(many.numbered)
        XCTAssertEqual(many.marks.count, 30)
    }

    func testThePictureReadOut() {
        XCTAssertEqual(RouteLine.aloud([("The park", 8040), ("Unmeasured", nil), ("The drive", 9820)]), "The park, 8.04 km. The drive, 9.82 km")
        XCTAssertTrue(RouteLine.aloud((1...10).map { ("Loop \($0)", 5000) }).hasSuffix("Loop 8, 5.00 km. And 2 more"))
    }

    func testOneFarBeyondTheRestIsLeftOffAndSaidSo() {
        let spread = RouteSpread([5000, 8000, nil, 9000, 430_000])
        XCTAssertEqual(spread.marks.map(\.id), [1, 2, 4], "one with no distance has no place on it")
        XCTAssertEqual(spread.note, "1 more is further than this goes")
        XCTAssertEqual(RouteSpread([5000, 8000, 9000, 8000, 430_000, 90_000]).note, "2 more are further than this goes")
        XCTAssertNil(RouteSpread([1000, 1200, 15_000]).note, "a long walk among short ones is still one of them")
        XCTAssertFalse(RouteSpread([nil, 8040]).drawable)
    }

    // MARK: - Planning one

    func testTheFormAsASentence() {
        var ask = RouteLine.Ask(sport: "walk", km: 8, ground: .hilly, from: "Your location")
        XCTAssertEqual(RouteLine.asking(ask, log([])).spoken, "A hilly 8 km walk, out from your location and round again.")
        XCTAssertEqual(RouteLine.asking(ask, steady).spoken, "A hilly 8 km walk, out from your location and round again. About 1h 36m at your pace.")
        ask.ground = nil
        ask.km = 8.5
        ask.from = "Harbour Street"
        XCTAssertEqual(RouteLine.asking(ask, log([])).spoken, "An 8.5 km walk, out from Harbour Street and round again.")
        ask.from = nil
        XCTAssertEqual(RouteLine.asking(ask, log([])).spoken, "An 8.5 km walk, from wherever you tap on the map.")
        ask.finding = true
        XCTAssertEqual(RouteLine.asking(ask, log([])).spoken, "Finding where you are.")
    }

    func testAToBHasNoDistanceOfItsOwn() {
        var ask = RouteLine.Ask(sport: "run", loop: false, km: 8, from: "the pin")
        XCTAssertEqual(RouteLine.asking(ask, steady).spoken, "A run, from the pin to wherever you tap on the map.")
        ask.to = "the pin"
        ask.ground = .flat
        XCTAssertEqual(RouteLine.asking(ask, steady).spoken, "A flat run, from the pin to the pin.")
    }

    func testWhatCameBack() {
        XCTAssertEqual(RouteLine.planned([8000, 7520, 8640], loop: true).spoken, "Three ways round, between 7.52 km and 8.64 km. Pick the one you like.")
        XCTAssertEqual(RouteLine.planned([8000], loop: false).spoken, "One way there, 8.00 km.")
        XCTAssertEqual(RouteLine.planned([8001, 8002], loop: true).spoken, "Two ways round, each about 8.00 km. Pick the one you like.")
        XCTAssertEqual(RouteLine.planned([], loop: true).spoken, "No way round came back. Change what you asked for and try again.")
    }

    func testOneOfTheWaysRound() {
        let notes = ["3 out-and-back sections, longest 240 m", "12 m climb per km", "climbing is concentrated in one steep section."]
        XCTAssertEqual(RouteLine.option(loop, steady, score: 0.84, notes: notes),
                       "96 m up, about 1h 36m at your pace. Scores 84 out of 100. 3 out-and-back sections, longest 240 m. Climbing is concentrated in one steep section")
        XCTAssertEqual(RouteLine.option(.init(metres: 8000), log([]), score: 0, notes: []), "8.00 km", "never an empty row")
    }

    func testHowHillyToAskFor() {
        XCTAssertEqual(RouteLine.hills(15, "walk", steady), "About 15 m of climb to the kilometre. Your walks lately have had 8")
        XCTAssertEqual(RouteLine.hills(nil, "walk", steady), "Whatever the ground gives. Your walks lately have had 8 m to the kilometre")
        XCTAssertEqual(RouteLine.hills(nil, "run", steady), "Whatever the ground gives")
        XCTAssertEqual(RouteLine.hills(5, "run", steady), "About 5 m of climb to the kilometre")
    }

    func testWhereItGoesFromAndTo() {
        var ask = RouteLine.Ask(sport: "walk", km: 8, finding: true)
        XCTAssertEqual(RouteLine.pins(ask, finish: false), "Finding where you are")
        ask.finding = false
        XCTAssertEqual(RouteLine.pins(ask, finish: false), "Nowhere yet. Tap the map to place it")
        ask.from = "Your location"
        XCTAssertEqual(RouteLine.pins(ask, finish: false), "From your location. Tap the map to start somewhere else")
        ask.loop = false
        XCTAssertEqual(RouteLine.pins(ask, finish: true), "From your location. Tap the map to place the finish")
        XCTAssertEqual(RouteLine.pins(ask, finish: false), "From your location. Tap the map to move the start")
        ask.to = "the pin"
        XCTAssertEqual(RouteLine.pins(ask, finish: true), "From your location to the pin. Tap the map to move the finish")
        ask.from = nil
        XCTAssertEqual(RouteLine.pins(ask, finish: false), "To the pin. Tap the map to place the start")
        ask.to = nil
        XCTAssertEqual(RouteLine.pins(ask, finish: false), "Tap the map to place the start")
    }

    func testWhyThatFar() {
        let words = "Typical recent walk over 12 outings: 8.0 km."
        XCTAssertEqual(RouteLine.suggested(words, km: 8, asked: 8), "Typical recent walk over 12 outings: 8.0 km")
        XCTAssertEqual(RouteLine.suggested(words, km: 8, asked: 12), "8 km was suggested. Typical recent walk over 12 outings: 8.0 km")
        // Why it is asking for less than that is in what follows it.
        XCTAssertEqual(RouteLine.suggested(words + " Readiness is 35 \u{2014} keeping it shorter.", km: 6.8, asked: 6.8),
                       "Typical recent walk over 12 outings: 8.0 km. Readiness is 35, keeping it shorter")
        XCTAssertNil(RouteLine.suggested("", km: 8, asked: 8))
        XCTAssertNil(RouteLine.suggested(nil, km: 8, asked: 8))
        XCTAssertNil(RouteLine.suggested(words, km: nil, asked: 8))
        // The site joins its reasons with a dash.
        XCTAssertEqual(RouteLine.suggested("Readiness is 43 \u{2014} keeping it shorter.", km: 8, asked: 8), "Readiness is 43, keeping it shorter")
        XCTAssertEqual(RouteLine.theirs("Too few to go on \u{2014} so it is 8 km."), "Too few to go on, so it is 8 km.")
    }

    func testWhatPlanIsWaitingFor() {
        var ask = RouteLine.Ask(sport: "walk", km: 8)
        XCTAssertEqual(RouteLine.needs(ask), "It needs somewhere to start. Tap the map to place it")
        ask.from = "Your location"
        XCTAssertNil(RouteLine.needs(ask))
        ask.loop = false
        XCTAssertEqual(RouteLine.needs(ask), "It needs somewhere to finish. Tap the map to place it")
        ask.to = "the pin"
        XCTAssertNil(RouteLine.needs(ask))
    }

    // MARK: - Published nearby, and offline

    func testPublishedNearby() {
        XCTAssertEqual(RouteLine.near([9.8, 2.5], sport: "walk").spoken, "Two waymarked routes for a walk within 15 km, the longest 9.8 km.")
        XCTAssertEqual(RouteLine.near([nil], sport: "mtb").spoken, "One waymarked route for a mountain bike ride within 15 km.")
        XCTAssertEqual(RouteLine.near([], sport: "hike").spoken, "No waymarked routes for a hike within 15 km. They come from OpenStreetMap, and there are none on it here.")
        XCTAssertEqual(RouteLine.near([9.8, nil], sport: "walk").spoken, "Two waymarked routes for a walk within 15 km.", "the other could be longer")
        XCTAssertEqual(RouteLine.near(Array(repeating: 4, count: 30), sport: "walk").spoken, "30 or more waymarked routes for a walk within 15 km.",
                       "the site stops at thirty")
        XCTAssertEqual(RouteLine.near(Array(repeating: 4, count: 29), sport: "walk").spoken, "29 waymarked routes for a walk within 15 km, the longest 4.0 km.")
        XCTAssertEqual(RouteLine.refused("Overpass did not answer \u{2014} shared routes are unavailable right now."),
                       "OpenStreetMap did not answer, shared routes are unavailable right now.")
        XCTAssertEqual(RouteLine.published(km: 9.8, sport: "walk", ref: "RT", by: "Parks", steady), "About 1h 58m at your pace. Waymarked RT, looked after by Parks")
        XCTAssertEqual(RouteLine.published(km: 9.8, sport: "run", ref: nil, by: nil, steady), "Waymarked route")
        XCTAssertEqual(RouteLine.published(km: nil, sport: "walk", ref: nil, by: "Parks", steady), "Looked after by Parks")
    }

    func testLookingForThem() {
        XCTAssertEqual(RouteLine.looking("walk").spoken, "Looking for waymarked routes for a walk within 15 km.")
        XCTAssertTrue(RouteLine.lost.spoken.hasPrefix("This iPhone could not say where it is."))
    }

    func testHowFarSaysWhyAndWhereThatSits() {
        let words = "Typical recent walk over 12 outings: 4.5 km."
        XCTAssertEqual(RouteLine.asked(.init(km: 4.5), steady, words: words, suggested: 4.5),
                       "Typical recent walk over 12 outings: 4.5 km. Further than 12 of your last 24 walks")
        XCTAssertEqual(RouteLine.asked(.init(km: 8), steady, words: nil, suggested: nil), "Further than any of your last 24 walks")
        XCTAssertNil(RouteLine.asked(.init(km: 8), log([]), words: nil, suggested: nil))
    }

    func testReadyToPlan() {
        XCTAssertEqual(RouteLine.ready(.init(from: "Your location"), planning: false).title, "Ready to plan")
        XCTAssertEqual(RouteLine.ready(.init(from: "Your location"), planning: true).detail, "This can take up to a minute")
        XCTAssertEqual(RouteLine.ready(.init(), planning: false).detail, "It needs somewhere to start. Tap the map to place it")
        XCTAssertEqual(RouteLine.ready(.init(finding: true), planning: false).detail, "It is still finding where you are")
    }

    func testWhatIsWaitingToBeSent() {
        XCTAssertNil(RouteLine.waiting(0, why: nil))
        XCTAssertEqual(RouteLine.waiting(1, why: nil)?.title, "One outing waiting to upload")
        XCTAssertEqual(RouteLine.waiting(1, why: nil)?.detail, "Sent when there is signal")
        XCTAssertEqual(RouteLine.waiting(12, why: "The site did not answer.")?.title, "12 outings waiting to upload")
        XCTAssertEqual(RouteLine.waiting(12, why: "The site did not answer.")?.detail, "The site did not answer")
        XCTAssertEqual(RouteLine.waiting(0, why: "Too few points")?.title, "An outing was not taken", "it is no longer waiting, and it did not go")
    }

    func testItsMapForNoSignal() {
        XCTAssertEqual(RouteLine.map(.none).title, "Offline map")
        XCTAssertEqual(RouteLine.map(.coming(0.424)).detail, "42% of the map along this route")
        XCTAssertEqual(RouteLine.map(.here(size: "4.2 MB")).title, "Works with no signal")
        XCTAssertEqual(RouteLine.map(.here(size: "4.2 MB")).detail, "Its map takes 4.2 MB on this iPhone, and the route itself is kept too")
        XCTAssertEqual(RouteLine.map(.stopped("The download stopped.")).detail, "The download stopped")
    }

    func testAMapInTheListOfThem() {
        XCTAssertEqual(RouteLine.kept(size: "4.2 MB", complete: true, trip: false), "4.2 MB")
        XCTAssertEqual(RouteLine.kept(size: "4.2 MB", complete: false, trip: false), "4.2 MB. Not all of it came")
        XCTAssertEqual(RouteLine.kept(size: "4.2 MB", complete: true, trip: true), "4.2 MB. A day of a trip")
        XCTAssertEqual(RouteLine.kept(size: "1.7 MB", complete: false, coming: 0.404, trip: false), "1.7 MB. 40% of it so far", "it has not failed while it is coming")
    }

    func testWhatThePlannerMadeOfIt() throws {
        let score = try XCTUnwrap(RouteLine.score(0.84, loops: true))
        XCTAssertEqual(score.title, "How good a way round")
        XCTAssertEqual(score.figure, "84")
        XCTAssertEqual(score.detail, "Out of 100 from the planner, which goes by how much it doubles back, how long it is, the ground and the climb")
        XCTAssertEqual(RouteLine.score(0.84, loops: false)?.title, "How good a way there")
        XCTAssertNil(RouteLine.score(nil, loops: true))
        XCTAssertNil(RouteLine.score(0, loops: true), "nought is one that was never scored")
    }

    func testWhereItCameFrom() {
        let day = "2026-09-28T09:00:00Z"
        XCTAssertEqual(RouteLine.source("planned", name: "Ridge and reservoir loop", saved: day, planned: 8000).title, "Ridge and reservoir loop",
                       "all of it, which the bar may have cut")
        XCTAssertEqual(RouteLine.source("planned", name: "", saved: day, planned: 8000).detail, "A route you planned, for about 8 km. Saved on 28 September 2026")
        XCTAssertEqual(RouteLine.source("planned", name: "", saved: nil, planned: 4783).detail, "A route you planned, for about 4.8 km")
        XCTAssertEqual(RouteLine.source("planned", name: "", saved: nil, planned: nil).detail, "A route you planned", "one place to another has no distance of its own")
        XCTAssertEqual(RouteLine.source("imported", name: "", saved: day, planned: nil).detail, "A published route. Saved on 28 September 2026")
        XCTAssertEqual(RouteLine.source("something new", name: "", saved: nil, planned: nil).detail, "A saved route")
        XCTAssertEqual(RouteLine.source("planned", name: "", saved: nil, planned: nil, copy: .silent).detail,
                       "A route you planned. This is the copy kept on this iPhone, because the site is not answering")
        XCTAssertEqual(RouteLine.source("planned", name: "", saved: nil, planned: nil, copy: .gone).detail,
                       "A route you planned. It is no longer on the website, and this is the copy kept on this iPhone")
    }

    func testAPlaceOnTheWay() {
        XCTAssertEqual(RouteLine.point(at: 1.23, note: "Works all year"), "1.2 km in. Works all year")
        XCTAssertEqual(RouteLine.point(at: 0, note: ""), "At the start")
        XCTAssertNil(RouteLine.point(at: nil, note: nil))
    }

    func testTooFewToSayAnything() {
        XCTAssertEqual(RouteLine.tooFew("hike", log([walk(1, 4, 48)], whole: true)), "There are too few hikes in your log yet to say how this would go for you.")
        XCTAssertEqual(RouteLine.tooFew("hike", steady), "There are too few hikes in your last 24 outings to say how this would go for you.")
    }

    func testMapsThatDidNotFinish() {
        XCTAssertEqual(RouteLine.offline(2, unfinished: 1, size: "12 MB").spoken, "Two maps on this iPhone, taking 12 MB. They work with no signal. One more did not finish.")
        XCTAssertEqual(RouteLine.offline(0, unfinished: 1, size: "2 MB").spoken, "No whole maps on this iPhone. One did not finish.")
        XCTAssertEqual(RouteLine.offline(0, coming: 1, size: "2 MB").spoken, "No whole maps on this iPhone yet. One is on its way.")
        XCTAssertEqual(RouteLine.offline(2, coming: 1, size: "12 MB").spoken, "Two maps on this iPhone, taking 12 MB. They work with no signal. One more is on its way.")
        XCTAssertEqual(RouteLine.offline(1, coming: 2, unfinished: 1, size: "4 MB").spoken,
                       "One map on this iPhone, taking 4 MB. It works with no signal. Two more are on their way. One more did not finish.")
    }

    func testMapsKeptOnThePhone() {
        XCTAssertEqual(RouteLine.offline(0, size: "Zero KB").spoken, "No maps on this iPhone yet. Open a saved route and download its map, and it can be followed with no signal.")
        XCTAssertEqual(RouteLine.offline(1, size: "4.2 MB").spoken, "One map on this iPhone, taking 4.2 MB. It works with no signal.")
        XCTAssertEqual(RouteLine.offline(12, size: "61 MB").spoken, "12 maps on this iPhone, taking 61 MB. They work with no signal.")
        XCTAssertTrue(RouteLine.isTripDay("trip:abc:2026-08-03"))
        XCTAssertFalse(RouteLine.isTripDay("7d3c6a10-2b41"))
    }

    // MARK: - Along the way

    /// Straight up a line of longitude: a thousandth of a degree of latitude
    /// is 111 m.
    private func north(_ heights: [Double?], step: Double = 0.001) -> [(lat: Double, lng: Double, ele: Double?)] {
        var track: [(lat: Double, lng: Double, ele: Double?)] = []
        for (i, height) in heights.enumerated() {
            track.append((lat: 54 + Double(i) * step, lng: -1.5, ele: height))
        }
        return track
    }

    /// The same, `last` steps on, at a height worked out for each. Types spelled
    /// out: as one expression these took the compiler too long to work out.
    private func hill(_ last: Int, _ height: (Int) -> Double) -> [(lat: Double, lng: Double, ele: Double?)] {
        var heights: [Double?] = []
        for i in 0...last { heights.append(height(i)) }
        return north(heights)
    }

    private func flat(_ last: Int, at height: Double) -> [(lat: Double, lng: Double, ele: Double?)] {
        hill(last) { _ in height }
    }

    /// Level for the first half, then up three metres at every step.
    private func late() -> [(lat: Double, lng: Double, ele: Double?)] {
        hill(40) { i in
            if i < 20 { return 10 }
            return 10 + Double(i - 20) * 3
        }
    }

    func testHowFarAlongAndHowMuchClimbedByThen() throws {
        let way = RouteWay(north([10, 11, 20, 15, 30]))
        XCTAssertEqual(try XCTUnwrap(way.points.last).km, 0.4448, accuracy: 0.001)
        // One metre is a phone's guess. Ten is a climb, and so is fifteen.
        XCTAssertEqual(way.points.map(\.up), [0, 0, 10, 10, 25])
        XCTAssertEqual(way.climb, 25)
        XCTAssertEqual(way.heights.map(\.y), [10, 11, 20, 15, 30])
        XCTAssertEqual(try XCTUnwrap(way.done(at: 0.23)), 0.4, accuracy: 0.001)
        XCTAssertTrue(way.trace.drawable)
    }

    func testItsPointsAreStretchedToTheDistanceItIsSaidToBe() throws {
        XCTAssertEqual(try XCTUnwrap(RouteWay(north([1, 2, 3, 4, 5]), metres: 480).points.last).km, 0.48, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(RouteWay(north([1, 2, 3, 4, 5]), metres: 5000).points.last).km, 0.4448, accuracy: 0.001, "that far out is not corners cut")
    }

    func testHeightsThatAreMissingAreSteppedOver() {
        let way = RouteWay(north([10, nil, 20, nil]))
        XCTAssertEqual(way.points.map(\.up), [0, 0, 10, 10])
        XCTAssertEqual(way.heights.count, 2)
        XCTAssertFalse(way.trace.drawable, "two heights are not a profile")
        XCTAssertNil(way.half)
        XCTAssertNil(way.done(at: 0.1), "ten metres is not a climb to be part way up")
        XCTAssertTrue(RouteWay([]).points.isEmpty)
    }

    func testWhereTheClimbIs() {
        let way = RouteWay(late())
        XCTAssertEqual(way.half, "Most of it in the second half")
        XCTAssertEqual(way.steepest?.number, 4)
        XCTAssertEqual(RouteWay(hill(40) { i in min(60, 10 + Double(i) * 3) }).half, "Most of it in the first half")
        XCTAssertEqual(RouteWay(hill(40) { i in 10 + Double(i) * 3 }).half, "Spread through the whole of it")
        XCTAssertNil(RouteWay(flat(40, at: 10)).half, "flat ground has no climb to be anywhere")
        XCTAssertNil(RouteWay(flat(40, at: 10)).steepest)
    }

    func testTheHardestKilometreInWords() {
        let way = RouteWay(late())
        XCTAssertEqual(way.hardest?.title, "The steepest kilometre")
        XCTAssertEqual(way.hardest?.detail, "The 4th, from 3 km in")
        XCTAssertEqual(way.hardest?.figure, "27 m up")
        XCTAssertNil(RouteWay(hill(12) { i in Double(i) * 5 }).hardest, "one kilometre is not the steepest of anything")
        // Two and a half kilometres, level until the last half of one.
        let end = hill(24) { i in 10 + Double(max(0, i - 18)) * 9 }
        XCTAssertNil(RouteWay(end).hardest, "the steepest of it is not in a whole kilometre, so none of them is")
    }

    func testWhatThePictureOfItsClimbReads() throws {
        let track = late()
        let way = RouteWay(track)
        let route = RouteLine.Route(metres: 4448, climb: 61)
        XCTAssertEqual(way.reading(nil, route), .init(figure: "61 m", when: "of climb, 14 m to the kilometre", note: "Most of it in the second half"))
        XCTAssertEqual(way.reading(nil, route, down: 20), .init(figure: "61 m", when: "of climb, and 20 m down", note: "Most of it in the second half"))
        XCTAssertEqual(way.aloud(route), "61 m of climb, 14 m to the kilometre. Most of it in the second half")
        XCTAssertEqual(way.aloud(route, down: 20), "61 m of climb, and 20 m down. Most of it in the second half")
        XCTAssertEqual(RouteWay(flat(40, at: 10)).aloud(.init(metres: 4448, climb: 4)), "4 m of climb, 1 m to the kilometre")
        let dot = try XCTUnwrap(way.trace.nearest(3.34))
        XCTAssertEqual(way.reading(dot, route), .init(figure: "40 m", when: "above the sea, 3.3 km in", note: "50% of the climb done"))
        // Round and back, what comes down is what went up.
        let round = RouteWay(track + track.reversed())
        XCTAssertEqual(round.reading(nil, .init(metres: 8896, climb: 61), down: 61).when, "of climb, 7 m to the kilometre")
        // Its own heights where the site gave no climb; and a flat one has none.
        XCTAssertEqual(way.reading(nil, .init(metres: 4448)).figure, "60 m")
        XCTAssertNil(RouteWay(flat(40, at: 10)).reading(nil, .init(metres: 4448)).note)
    }

    func testRoundAndBackOrOneWay() {
        XCTAssertEqual(RouteWay(north([1, 2, 3, 2, 1]) + [(lat: 54.0002, lng: -1.5, ele: 1)]).shape, "Round and back to where it starts")
        XCTAssertEqual(RouteWay(flat(20, at: 1)).shape, "One way, finishing 2.2 km from where it starts")
        XCTAssertNil(RouteWay([]).shape)
    }

    func testWhereAPlaceIsAlongIt() throws {
        let way = RouteWay(flat(20, at: 1))
        XCTAssertEqual(try XCTUnwrap(way.along(lat: 54.0101, lng: -1.5005)), 1.112, accuracy: 0.001)
        XCTAssertNil(way.along(lat: 54.01, lng: -1.52), "a kilometre off it is not on it")
    }
}
