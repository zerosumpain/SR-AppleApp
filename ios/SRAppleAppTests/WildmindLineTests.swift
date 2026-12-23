import XCTest
@testable import SRAppleApp

/// Wildmind's page and its stats in words, the document they are made from,
/// and the links its alerts open. Foundation only: also run on Linux by
/// `scripts/home-check.sh`.
final class WildmindLineTests: XCTestCase {

    private func digest(_ scene: WildmindDemoLife.Scene = .well, _ change: (inout WildmindDigest) -> Void = { _ in }) throws -> WildmindDigest {
        let body = WildmindDemoLife.stats(scene).merging(["state": "live", "v": 1, "valley": WildmindDemoLife.valley(scene)]) { mine, _ in mine }
        var d = try JSONDecoder().decode(WildmindDigest.self, from: try JSONSerialization.data(withJSONObject: body))
        change(&d)
        return d
    }

    private func decode(_ json: String) throws -> WildmindDigest { try JSONDecoder().decode(WildmindDigest.self, from: Data(json.utf8)) }

    private func set(_ person: inout WildmindDigest.Person, _ key: String, _ value: Double) {
        guard let at = person.vitals.firstIndex(where: { $0.key == key }) else { return XCTFail("no \(key)") }
        person.vitals[at].value = value
    }

    // MARK: - The document

    func testTheWholeDocumentReads() throws {
        let d = try digest()
        XCTAssertFalse(d.offline)
        XCTAssertEqual(d.life?.n, 9)
        XCTAssertEqual(d.life?.run, .alive)
        XCTAssertEqual(d.life?.place, 1)
        XCTAssertEqual(d.people.map(\.name), ["JKai", "Wren"])
        XCTAssertEqual(d.people.map(\.vitals.count), [6, 6])
        XCTAssertEqual(d.people.map(\.stores.count), [3, 3])
        XCTAssertEqual(d.person("main")?.store("water")?.flow, true)
        XCTAssertEqual(d.lives.count, 9)
        XCTAssertEqual(d.lives.last?.current, true)
        XCTAssertEqual(d.trends?.list.count, 14)
        XCTAssertEqual(d.trends?.life.days.count, 60)
        XCTAssertEqual(d.trends?.recent.days.count, 30)
        XCTAssertEqual(d.made?.count, 19)
    }

    /// A gap in a run of readings keeps its place, so the days still line up.
    func testAGapKeepsItsPlace() throws {
        let d = try decode("""
        {"state":"live","trends":{"life":{"from":1,"to":9,"days":[1,4,7]},"recent":{"from":7,"to":9,"days":[7,8,9]},"list":[
          {"key":"fuel","label":"Firewood put by","unit":"nights","group":"stores","places":1,"people":[{"id":"main","life":[1.5,null,2],"recent":[null,"x",2]}]},
          {"label":"no key"}]}}
        """)
        XCTAssertEqual(d.trends?.list.count, 1)
        XCTAssertEqual(d.trends?.list.first?.line("main")?.life, [1.5, nil, 2])
        XCTAssertEqual(d.trends?.list.first?.line("main")?.recent, [nil, nil, 2])
        XCTAssertNil(d.life)
        XCTAssertEqual(d.people, [])
    }

    /// What cannot be read is left out and the rest kept; nothing is a nought.
    func testBadRowsAreDropped() throws {
        let d = try decode("""
        {"life":{"n":3,"days":12.5,"state":"dreaming","record":"yes","best":{"life":2}},"now":7,
         "people":[{"id":"main","vitals":[{"key":"health","value":130},{"key":"satiety"}],"stores":[{"key":"food","left":null,"band":"odd"},{}],
                    "today":[{"key":"sleep","minutes":-4}],"thriving":null},{"name":"nobody"}],
         "lives":[{"n":1,"days":3},{"n":"x"}],"causes":[{"words":null,"n":2},{"words":"hunger","n":1}],"inventions":null}
        """)
        XCTAssertEqual(d.life?.run, .unknown)
        XCTAssertNil(d.life?.best)
        XCTAssertNil(d.now)
        XCTAssertEqual(d.people.count, 1)
        XCTAssertEqual(d.people[0].name, "JKai")
        XCTAssertEqual(d.people[0].vitals, [.init(key: "health", label: "Health", value: 100)])
        XCTAssertEqual(d.people[0].stores.count, 1)
        XCTAssertNil(d.people[0].stores[0].left)
        XCTAssertNil(d.people[0].stores[0].band)
        XCTAssertEqual(d.people[0].today.first?.minutes, 0)
        XCTAssertNil(d.people[0].thriving)
        XCTAssertEqual(d.lives.count, 1)
        XCTAssertEqual(d.causes, [.init(words: "hunger", n: 1)])
        XCTAssertNil(d.made)
    }

    func testOffline() throws {
        let d = try decode(#"{"state":"offline"}"#)
        XCTAssertTrue(d.offline)
        XCTAssertEqual(WildmindLine.sentence(d).spoken, "The valley is quiet.")
        XCTAssertEqual(WildmindLine.stops(d), [])
        XCTAssertEqual(WildmindLine.summary(d).spoken, "The valley is quiet.")
    }

    // MARK: - Numbers

    func testNumbers() {
        XCTAssertEqual(WildmindLine.number(3.84), "3.8")
        XCTAssertEqual(WildmindLine.number(3.96), "4")
        XCTAssertEqual(WildmindLine.number(9.96), "10")
        XCTAssertEqual(WildmindLine.number(22.4), "22")
        XCTAssertEqual(WildmindLine.number(2356.3), "2,356")
        XCTAssertEqual(WildmindLine.number(0), "0")
        XCTAssertEqual(WildmindLine.amount(1, "nights"), "1 night")
        XCTAssertEqual(WildmindLine.amount(1.4, "nights"), "1.4 nights")
        XCTAssertEqual(WildmindLine.days(0.4), "less than a day")
        XCTAssertEqual(WildmindLine.days(1.9), "1 day")
        XCTAssertEqual(WildmindLine.days(4306.9), "4,306 days")
    }

    // MARK: - The sentence

    func testBothWell() throws {
        XCTAssertEqual(WildmindLine.sentence(try digest()).spoken,
                       "Day 404, the longest life yet. Both are well: JKai is walking back to camp and Wren is weaving a second basket.")
    }

    /// Both up before dawn is most nights: once is enough, and a comma of its
    /// own does not run into the next name.
    func testAtTheSameThing() throws {
        let dark = "up in the dark, waiting for light"
        let both = try digest { d in d.people[0].doing = dark; d.people[1].doing = dark }
        XCTAssertEqual(WildmindLine.sentence(both).spoken, "Day 404, the longest life yet. Both are well: they are up in the dark, waiting for light.")
        let one = try digest { d in d.people[0].doing = dark; d.people[1].doing = "asleep" }
        XCTAssertEqual(WildmindLine.sentence(one).spoken,
                       "Day 404, the longest life yet. Both are well: JKai is up in the dark, waiting for light, and Wren is asleep.")
        let bare = try digest { d in
            d.people[0].doing = dark; d.people[1].doing = dark
            d.people[0].vitals = []; d.people[1].vitals = []
        }
        XCTAssertEqual(WildmindLine.sentence(bare).spoken, "Day 404, the longest life yet. Both are up in the dark, waiting for light.")
    }

    func testOneInTrouble() throws {
        let d = try digest { d in
            self.set(&d.people[0], "satiety", 22)
            self.set(&d.people[0], "warmth", 11)
            self.set(&d.people[0], "energy", 30)
            d.life?.record = false
        }
        let sentence = WildmindLine.sentence(d)
        XCTAssertEqual(sentence.spoken, "Day 404. JKai is freezing and very hungry. Wren is weaving a second basket.")
        XCTAssertEqual(sentence.runs.first { $0.text.contains("freezing") }?.weight, .bad)
        XCTAssertEqual(WildmindLine.state(d.people[0]), "Freezing")
        XCTAssertEqual(WildmindLine.state(d.people[1]), "Well")
    }

    /// The worse off is said first, whoever that is.
    func testBothInTrouble() throws {
        let d = try digest { d in
            self.set(&d.people[0], "hydration", 34)
            self.set(&d.people[1], "satiety", 9)
        }
        XCTAssertEqual(WildmindLine.sentence(d).spoken, "Day 404, the longest life yet. Wren is starving. JKai is thirsty.")
    }

    func testAsleepIsNotTrouble() throws {
        let d = try digest { d in
            d.people[0].doing = "sleeping"
            d.people[0].asleep = true
            self.set(&d.people[0], "energy", 40)
        }
        XCTAssertEqual(WildmindLine.state(d.people[0]), "Asleep")
        XCTAssertTrue(WildmindLine.sentence(d).spoken.contains("Both are well: JKai is sleeping and Wren"))
    }

    func testOneHasDiedAndTheValleyRunsOn() throws {
        let d = try digest(.died) { d in
            d.life?.run = .kin
            d.people[0].died?.day = 398
        }
        XCTAssertEqual(WildmindLine.sentence(d).spoken,
                       "Day 404, the longest life yet. JKai died on day 398, of the cold. Wren is weaving a second basket.")
        XCTAssertEqual(WildmindLine.state(d.people[0]), "Dead")
        XCTAssertEqual(WildmindLine.person(d.people[0]), .init(kind: .person("main"), title: "JKai died", detail: "Of the cold", figure: "Day 398", tone: .bad))
    }

    func testBetweenLives() throws {
        XCTAssertEqual(WildmindLine.sentence(try digest(.died)).spoken,
                       "JKai died on day 404, of the cold. It was the longest life yet, at 404 days. The next one starts by itself in a few minutes.")
        let over = try digest(.died) { d in
            d.life?.run = .over
            d.life?.record = false
            d.people[0].died = .init(how: "left", day: 404, words: nil)
        }
        XCTAssertEqual(WildmindLine.sentence(over).spoken, "JKai left the valley on day 404. That life lasted 404 days.")
        XCTAssertEqual(WildmindLine.state(over.people[0]), "Gone")
    }

    /// Whoever taps a death's alert finds the next life already begun.
    func testANewLifeTellsHowTheLastOneEnded() throws {
        let d = try digest(.next)
        XCTAssertEqual(WildmindLine.sentence(d).spoken,
                       "Day 2 of a new life. The last one ended after 404 days, when JKai died of the cold. Both are well: JKai is walking back to camp and Wren is weaving a second basket.")
        XCTAssertEqual(WildmindLine.summary(d).spoken, "Life 10 is 2 days old. Life 9 lasted 404 days, the longest of them all, until JKai died of the cold.")
    }

    func testPaused() throws {
        XCTAssertEqual(WildmindLine.sentence(try digest { $0.life?.stopped = true }).spoken, "The valley is paused at day 404.")
    }

    // MARK: - The stops

    func testTheStopsInOrder() throws {
        let stops = WildmindLine.stops(try digest())
        XCTAssertEqual(stops.map(\.id), ["main", "companion", "food", "water", "fuel", "record", "newest"])
        XCTAssertEqual(stops[0].detail, "Feeling pleased. Goal: Carry the eggs back whole")
    }

    /// Whoever runs out first is the figure, and both are in the words.
    func testStores() throws {
        let d = try digest()
        let food = try XCTUnwrap(WildmindLine.store("food", d))
        XCTAssertEqual(food.figure, "3.8 days")
        XCTAssertEqual(food.detail, "JKai has 3.8 days and Wren 6.2")
        XCTAssertEqual(food.tone, .plain)
        XCTAssertEqual(food.trend, .days([2.1, 2.4, 1.9, 2.6, 3.0, 2.2, 1.8, 2.5, 2.9, 3.3, 3.1, 2.7, 3.4, 3.8]))
        let fuel = try XCTUnwrap(WildmindLine.store("fuel", d))
        XCTAssertEqual(fuel.figure, "1.4 nights")
        XCTAssertEqual(fuel.tone, .warn)
    }

    /// Water that is always near is what they carry, never a shortage.
    func testWaterThatIsNear() throws {
        let water = try XCTUnwrap(WildmindLine.store("water", try digest { d in d.people[1].stores[1].band = .tight }))
        XCTAssertEqual(water.detail, "JKai has 1.6 days in hand and Wren 1.1. There is always more near")
        XCTAssertEqual(water.tone, .plain)
    }

    func testNoneLeftAndNotKnown() throws {
        let none = try XCTUnwrap(WildmindLine.store("food", try digest { d in
            d.people[1].stores[0].left = 0
            d.people[1].stores[0].band = .tight
        }))
        XCTAssertEqual(none.figure, "None")
        XCTAssertEqual(none.detail, "JKai has 3.8 days and Wren none")
        XCTAssertEqual(none.tone, .bad)
        // "JKai has none and Wren 6.2": of what?
        let first = try XCTUnwrap(WildmindLine.store("food", try digest { d in d.people[0].stores[0].left = 0 }))
        XCTAssertEqual(first.detail, "JKai has none and Wren 6.2 days")
        let neither = try XCTUnwrap(WildmindLine.store("food", try digest { d in d.people[0].stores[0].left = 0; d.people[1].stores[0].left = 0 }))
        XCTAssertEqual(neither.detail, "JKai has none and Wren none")
        let unknown = try XCTUnwrap(WildmindLine.store("fuel", try digest { d in
            d.people[0].stores[2].left = nil
            d.people[1].stores[2].left = nil
        }))
        XCTAssertNil(unknown.figure)
        XCTAssertEqual(unknown.detail, "How long it will last isn’t known yet")
        let one = try XCTUnwrap(WildmindLine.store("fuel", try digest { d in d.people[0].stores[2].left = nil }))
        XCTAssertEqual(one.detail, "Wren has 3.6 nights")
    }

    func testTheRecord() throws {
        let record = try XCTUnwrap(WildmindLine.record(try digest()))
        XCTAssertEqual(record.title, "Life 9, day 404")
        XCTAssertEqual(record.detail, "The longest yet. The record before it was 352 days")
        XCTAssertEqual(record.figure, "1st")
        XCTAssertEqual(record.trend, .bars([29.7, 113, 33.1, 151.1, 31.4, 352.3, 75.6, 236.6, 404.6]))
        XCTAssertEqual(WildmindLine.record(try digest(.next))?.detail, "The record is 404 days, in life 9")
        XCTAssertEqual(WildmindLine.against(.init(n: 1, days: 3)), "The first life of the line")
    }

    /// The bars have 56 points to be in, however many lives there have been.
    func testALongLineOfLivesKeepsToItsRoom() throws {
        let d = try digest { $0.lives = (1...40).map { WildmindDigest.Past(n: $0, days: Double($0)) } }
        XCTAssertEqual(d.lives.count, 40)
        XCTAssertEqual(WildmindLine.record(d)?.trend, .bars((27...40).map(Double.init)))
    }

    func testTheNewest() throws {
        let newest = try XCTUnwrap(WildmindLine.newest(try digest()))
        XCTAssertEqual(newest.kind, .newest("many_hook_set_line"))
        XCTAssertEqual(newest.title, "Many-hook set-line")
        XCTAssertEqual(newest.detail, "The newest of 19 inventions. Wren, day 404")
        XCTAssertNil(WildmindLine.newest(try digest(.next)))
    }

    func testDoors() {
        let doors = WildmindLine.doors(main: "JKai", companion: "Wren", invented: 231)
        XCTAssertEqual(doors.map(\.kind), WildmindLine.Door.Kind.allCases)
        XCTAssertEqual(doors[1].figure, "231")
        XCTAssertEqual(doors[2].detail, "What JKai and Wren say and think, and your whispers")
    }

    // MARK: - From the public snapshot

    func testTheSentenceWithoutStats() throws {
        let json = """
        {"state":"live","snapshot":{"status":"running","time":{"day":404,"hour":15.5,"season":"spring","weather":"cloudy","tempC":11},
         "people":[{"id":"main","name":"JKai","x":0,"z":0,"doing":"walking","alive":true,"near":"Heron Lake"},
                   {"id":"companion","name":"Wren","x":1,"z":1,"doing":"at work","alive":true}],"stats":{"generation":9}}}
        """
        let answer = try JSONDecoder().decode(WildmindAnswer.self, from: Data(json.utf8))
        let snapshot = try XCTUnwrap(answer.snapshot)
        XCTAssertEqual(WildmindLine.sentence(snapshot, state: .live).spoken, "Day 404. JKai is walking near Heron Lake and Wren is at work.")
        XCTAssertTrue(WildmindLine.sentence(snapshot, state: .paused).spoken.hasPrefix("Day 404. The valley’s paused"))
    }

    // MARK: - Side by side

    func testVitalsSideBySide() throws {
        let rows = WildmindLine.vitals(try digest { d in self.set(&d.people[1], "satiety", 31) })
        XCTAssertEqual(rows.map(\.label), ["Thriving", "Health", "Fed", "Watered", "Rested", "Warm", "Spirits"])
        XCTAssertEqual(rows[2].main, .init(share: 0.64, figure: "64"))
        XCTAssertEqual(rows[2].companion, .init(share: 0.31, figure: "31", tone: .warn))
        XCTAssertEqual(rows[2].spoken(("JKai", "Wren")), "Fed: JKai 64, Wren 31")
        let alone = WildmindLine.vitals(try digest(.died))
        XCTAssertNil(alone[1].main)
        XCTAssertEqual(alone[1].spoken(("JKai", "Wren")), "Health: Wren 96")
    }

    func testTodayPutsTheMostFirst() throws {
        let rows = WildmindLine.today(try digest())
        XCTAssertEqual(rows.count, 8)
        XCTAssertEqual(rows.first?.label, "Sleeping")
        XCTAssertEqual(rows.last?.label, "Everything else")
        XCTAssertEqual(rows.first?.companion, .init(share: 1, figure: "6h 38m"))
        let making = try XCTUnwrap(rows.first { $0.id == "craft" })
        XCTAssertEqual(making.main?.figure, "None")
        // Nothing is lost in "everything else".
        let d = try digest()
        let all = d.people[0].today.reduce(0) { $0 + $1.minutes }
        XCTAssertEqual(rows.compactMap(\.main).reduce(0) { $0 + $1.share } * 398, all, accuracy: 0.01)
        XCTAssertEqual(WildmindLine.today(try digest { d in d.people[0].today = []; d.people[1].today = [] }), [])
    }

    func testTotalsInFiguresAnybodyCanPicture() throws {
        let rows = WildmindLine.totals(try digest())
        XCTAssertEqual(rows.first { $0.id == "gathered" }?.main?.figure, "15,042")
        XCTAssertEqual(rows.first { $0.id == "dist" }?.main?.figure, "151 km")
        XCTAssertEqual(rows.first { $0.id == "explored" }?.companion?.figure, "3.9 ha")
        XCTAssertEqual(rows.first { $0.id == "explored" }?.label, "Ground explored")
        XCTAssertEqual(rows.first { $0.id == "meals" }?.main?.share, 1)
        // Counted for one of them only: the other's is nought, not missing.
        let odd = WildmindLine.totals(try digest { d in d.people[1].totals.append(.init(key: "attacks", label: "Attacked by animals", unit: "", n: 3)) })
        XCTAssertEqual(odd.last?.main?.figure, "0")
        XCTAssertEqual(odd.last?.companion?.figure, "3")
    }

    func testTheAirSaysOnlyWhatIsKnown() {
        var d = WildmindDigest()
        XCTAssertNil(WildmindLine.air(d))
        d.now = .init(season: "autumn", weather: "clear", temperature: 14.2)
        XCTAssertEqual(WildmindLine.air(d), "Autumn, clear, 14\u{00B0}C")
        d.valley = .init(day: 4306, clock: "Day 4306, 17:11")
        XCTAssertEqual(WildmindLine.air(d), "17:11 in autumn, clear, 14\u{00B0}C")
        d.now = .init(temperature: -3.6)
        XCTAssertEqual(WildmindLine.air(d), "17:11, -4\u{00B0}C")
    }

    func testShelvesShowWhatEachHasAndNeverANoughtForNotKnown() {
        func person(_ id: String, _ name: String, _ left: Double?, _ band: WildmindDigest.Band?, alive: Bool = true) -> WildmindDigest.Person {
            .init(id: id, name: name, alive: alive, stores: [.init(key: "food", label: "Food", unit: "days", left: left, band: band, held: 55, of: "portions of berries", recent: [3, nil, 2])])
        }
        var d = WildmindDigest()
        d.people = [person("main", "JKai", 0.8, .tight), person("companion", "Wren", nil, nil)]
        let shelf = WildmindLine.shelves(d)
        XCTAssertEqual(shelf.map(\.label), ["Food"])
        XCTAssertNil(shelf[0].note)
        XCTAssertEqual(shelf[0].stocks.map(\.figure), ["0.8 days", "Not known"])
        XCTAssertEqual(shelf[0].stocks.map(\.tone), [.bad, .plain])
        XCTAssertEqual(shelf[0].stocks[0].spoken, "JKai, 0.8 days, 55 portions of berries")
        XCTAssertEqual(shelf[0].stocks[0].trend, .days([3, 2]))
        d.people = [person("main", "JKai", 0, .tight, alive: false), person("companion", "Wren", 0, .tight)]
        XCTAssertEqual(WildmindLine.shelves(d)[0].stocks.map(\.figure), ["None"], "The dead have nothing put by.")
    }

    func testWaterThatIsAlwaysNearIsNeverAnAlarm() {
        var d = WildmindDigest()
        d.people = [.init(id: "main", name: "JKai", stores: [.init(key: "water", label: "Water", unit: "days", left: 0.4, band: .tight, flow: true)])]
        let shelf = WildmindLine.shelves(d)
        XCTAssertEqual(shelf.first?.note, "There is always more near")
        XCTAssertEqual(shelf.first?.stocks.first?.tone, .plain)
    }

    // MARK: - Trends

    func testAChartIsBrokenWhereNothingIsKnown() throws {
        let trend = WildmindDigest.Trend(key: "fuel", label: "Firewood put by", unit: "nights", group: "stores", places: 1,
                                         people: [.init(id: "main", life: [nil, 1, 2, nil, nil, 3], recent: [])])
        let trends = WildmindDigest.Trends(life: .init(from: 1, to: 6, days: [1, 2, 3, 4, 5, 6]), recent: .init(from: nil, to: nil, days: []), list: [trend])
        let dots = WildmindLine.dots(trend, "main", .life, trends)
        XCTAssertEqual(dots.map(\.day), [2, 3, 6])
        XCTAssertEqual(dots.map(\.run), [0, 0, 1])
        XCTAssertEqual(WildmindLine.dots(trend, "main", .recent, trends), [])
        XCTAssertEqual(WildmindLine.dots(trend, "companion", .life, trends), [])
        XCTAssertEqual(WildmindLine.latest(trend, "main"), 3)
        XCTAssertNil(WildmindLine.latest(trend, "companion"))
        XCTAssertEqual(WildmindLine.reading(3, trend), "3 nights")
    }

    func testScales() throws {
        let d = try digest(), trends = try XCTUnwrap(d.trends)
        func trend(_ key: String) throws -> WildmindDigest.Trend { try XCTUnwrap(trends.list.first { $0.key == key }) }
        XCTAssertEqual(WildmindLine.scale(try trend("qol"), []), 0...100)
        let food = try trend("food"), dots = WildmindLine.dots(food, "main", .life, trends)
        XCTAssertEqual(WildmindLine.scale(food, dots).lowerBound, 0)
        XCTAssertGreaterThan(WildmindLine.scale(food, dots).upperBound, dots.map(\.value).max() ?? 0)
        // A flat count near its top is drawn close up, not as a lid.
        let flat = [WildmindLine.Dot(day: 1, value: 144, run: 0), .init(day: 2, value: 145, run: 0)]
        XCTAssertEqual(WildmindLine.scale(try trend("inventions"), flat), 143...146)
        XCTAssertEqual(WildmindLine.reading(8.5, try trend("sleep")), "8h 30m")
        XCTAssertEqual(WildmindLine.reading(81.4, try trend("qol")), "81")
        XCTAssertEqual(WildmindLine.unit(try trend("sleep")), "Hours a day")
        XCTAssertNil(WildmindLine.unit(try trend("inventions")))
        XCTAssertEqual(Set(trends.list.map(\.group)), Set(WildmindLine.groups.map(\.id)))
    }

    /// A finger between two days reads the nearer, and a day nobody knows is
    /// not known, not nought.
    func testReadingADayOffTheChart() {
        let trend = WildmindDigest.Trend(key: "health", label: "Health", unit: "out of 100", group: "body", places: 0,
                                         people: [.init(id: "main", life: [50, 60], recent: [81, nil, 77])])
        let trends = WildmindDigest.Trends(life: .init(from: 1, to: 200, days: [1, 101]), recent: .init(from: 198, to: 200, days: [198, 199, 200]), list: [trend])
        XCTAssertEqual(WildmindLine.nearest(198.4, .recent, trends), 198)
        XCTAssertEqual(WildmindLine.nearest(9_999, .life, trends), 101)
        XCTAssertEqual(WildmindLine.value(trend, "main", on: 200, .recent, trends), 77)
        XCTAssertNil(WildmindLine.value(trend, "main", on: 199, .recent, trends))
        XCTAssertNil(WildmindLine.value(trend, "companion", on: 200, .recent, trends))
        XCTAssertEqual(WildmindLine.when(199, trend, .recent, trends), "Out of 100, day 199")
        XCTAssertEqual(WildmindLine.when(nil, trend, .recent, trends), "Out of 100, days 198 to 200")
        let count = WildmindDigest.Trend(key: "inventions", label: "Inventions so far", unit: "", group: "making", places: 0, people: [])
        XCTAssertEqual(WildmindLine.when(nil, count, .life, trends), "Days 1 to 101")
        XCTAssertNil(WildmindLine.nearest(1, .life, .init(life: .init(from: nil, to: nil, days: []), recent: .init(from: nil, to: nil, days: []), list: [])))
    }

    // MARK: - Every life

    func testWhatEndedTheOthers() {
        var d = WildmindDigest()
        XCTAssertEqual(WildmindLine.endings(d), [])
        d.causes = [.init(words: "the cold", n: 22), .init(words: "hunger", n: 11)]
        XCTAssertEqual(WildmindLine.endings(d), [.init(id: "The cold", n: 22, share: 1), .init(id: "Hunger", n: 11, share: 0.5)])
    }

    func testEveryLifeInWords() throws {
        let d = try digest()
        XCTAssertEqual(WildmindLine.told(d.lives[1]), "Life 2: 113 days. Wren died of the cold.")
        XCTAssertEqual(WildmindLine.told(d.lives[8]), "Life 9: 404 days so far. Still going.")
        XCTAssertEqual(WildmindLine.end(.init(n: 4, days: 3, name: "Wren", how: "left")), "Wren left the valley")
        XCTAssertEqual(WildmindLine.end(.init(n: 4, days: 3, name: "Wren", how: "died")), "Wren died")
        XCTAssertEqual(WildmindLine.end(.init(n: 4, days: 3)), "It ended")
        // The valley writes this life's end into the line only when the next begins.
        XCTAssertEqual(WildmindLine.told(try XCTUnwrap(WildmindLine.lives(try digest(.died)).last)), "Life 9: 404 days. JKai died of the cold.")
        XCTAssertEqual(WildmindLine.lives(d), d.lives)
    }

    func testStatsSentence() throws {
        XCTAssertEqual(WildmindLine.summary(try digest()).spoken, "Life 9 is 404 days old, the longest yet. The cold ended 5 of the 8 before it.")
        XCTAssertEqual(WildmindLine.summary(try digest { $0.life?.record = false }).spoken,
                       "Life 9 is 404 days old. The record is 352 days. The cold ended 5 of the 8 before it.")
        XCTAssertEqual(WildmindLine.summary(try digest(.died)).spoken,
                       "Life 9 lasted 404 days, the longest of them all, until JKai died of the cold. The cold ended 5 of the 8 before it.")
    }

    // MARK: - Links

    func testLinks() {
        XCTAssertEqual(WildmindLink.from(link: "sr://wildmind"), .init(place: .valley))
        XCTAssertEqual(WildmindLink.from(link: " sr://wildmind/stats "), .init(place: .stats))
        XCTAssertEqual(WildmindLink.from(link: "sr://wildmind/invention?id=reed_basket"), .init(place: .invention("reed_basket")))
        XCTAssertEqual(WildmindLink.from(link: "sr://wildmind/something-newer"), .init(place: .valley))
        XCTAssertEqual(WildmindLink.from(link: "sr://wildmind/invention?id=../talk"), .init(place: .inventions))
        XCTAssertEqual(WildmindLink.from(link: "sr://wildmind/invention"), .init(place: .inventions))
        XCTAssertNil(WildmindLink.from(link: "sr://drive/asset/x"))
        XCTAssertNil(WildmindLink.from(link: "https://wildmind/stats"))
        XCTAssertNil(WildmindLink.cleanId(String(repeating: "a", count: 81)))
        for place in [WildmindLink.Place.valley, .stats, .inventions, .talk, .chronicle, .map, .world, .invention("a_b-1")] {
            XCTAssertEqual(WildmindLink.from(url: WildmindLink(place: place).url), .init(place: place))
        }
    }

    /// A death's alert and a discovery's, and one from a phone that hides what
    /// its notifications say.
    func testTaps() {
        XCTAssertEqual(WildmindLink.from(category: "wildmind", userInfo: ["url": "sr://wildmind/stats", "kind": "death"]), .init(place: .stats))
        XCTAssertEqual(WildmindLink.from(category: "wildmind", userInfo: ["url": "sr://wildmind/invention?id=x"]), .init(place: .invention("x")))
        XCTAssertEqual(WildmindLink.from(category: "wildmind", userInfo: [:]), .init(place: .valley))
        XCTAssertNil(WildmindLink.from(category: "backup", userInfo: ["url": "sr://health"]))
    }

    func testMidSentence() {
        XCTAssertEqual("Uneasy".midSentence, "uneasy")
        XCTAssertEqual("JKai’s jar".midSentence, "JKai’s jar")
        XCTAssertEqual("".midSentence, "")
        XCTAssertEqual("Woven reed fish trap".midSentence, "woven reed fish trap")
        XCTAssertEqual("Steady, practical".midSentence, "steady, practical")
        // Named as a title by whoever invented it, all of it or none.
        XCTAssertEqual("Bass Rocks Widened Funnel Reed Fish Trap".midSentence, "Bass Rocks Widened Funnel Reed Fish Trap")
        XCTAssertEqual("Jar of the Long Winter".midSentence, "Jar of the Long Winter")
    }
}
