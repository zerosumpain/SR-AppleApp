import XCTest
@testable import SRAppleApp

final class InsightsWordsTests: XCTestCase {
    func testCapitalsAreEasedAndNothingElseIs() {
        XCTAssertEqual(InsightsWords.eased("FIXED LIGHTS-OUT WINDOW"), "Fixed lights-out window")
        XCTAssertEqual(InsightsWords.eased("DO NOTHING NEW · HOLD AND WATCH"), "Do nothing new, hold and watch")
        XCTAssertEqual(InsightsWords.eased("CAPABLE."), "Capable.")
        XCTAssertEqual(InsightsWords.eased("CAPABLE. UNDER-SLEPT."), "Capable. Under-slept.")
        XCTAssertEqual(InsightsWords.eased("RAISE HRV, NOT VO₂MAX"), "Raise HRV, not VO₂max")
        XCTAssertEqual(InsightsWords.eased("One long easy day"), "One long easy day")
        XCTAssertEqual(InsightsWords.eased("Zero cost."), "Zero cost.")
        XCTAssertEqual(InsightsWords.eased("4 × 800"), "4 × 800")
        XCTAssertEqual(InsightsWords.eased(""), "")
    }

    func testAMovesLeverage() {
        XCTAssertEqual(InsightsWords.leverage("4/5 · 2 INSTRUMENTS"), .init(bars: 4, of: 5, detail: "Moves 2 instruments"))
        XCTAssertEqual(InsightsWords.leverage("3/5 · 1 INSTRUMENT")?.detail, "Moves one instrument")
        XCTAssertEqual(InsightsWords.leverage("3/5 · GATED ON 01+02")?.detail, "After moves 1 and 2")
        XCTAssertEqual(InsightsWords.leverage("3/5 · GATED ON 01")?.detail, "After move 1")
        XCTAssertEqual(InsightsWords.leverage("3/5 · BEHAVIOURAL")?.detail, "Behavioural")
        XCTAssertEqual(InsightsWords.leverage("1/5 · BASELINE")?.spoken, "Leverage 1 of 5. Baseline")
        XCTAssertNil(InsightsWords.leverage("high"))
        XCTAssertNil(InsightsWords.leverage("9/5 · 2 INSTRUMENTS"))
    }

    func testAnExperimentsCounter() {
        XCTAssertEqual(InsightsWords.counter("DAY 21 OF 21"), .init(words: "Day 21 of 21", share: 1))
        XCTAssertEqual(InsightsWords.counter("WEEK 2 OF 8"), .init(words: "Week 2 of 8", share: 0.25))
        XCTAssertEqual(InsightsWords.counter("DAY 24 OF 21")?.share, 1)
        XCTAssertEqual(InsightsWords.counter("GATED ON E1+E2"), .init(words: "After experiments 1 and 2", share: nil))
        XCTAssertEqual(InsightsWords.counter("GATED ON E1")?.words, "After experiment 1")
        XCTAssertEqual(InsightsWords.counter("ANY DAY")?.words, "Any day")
        XCTAssertNil(InsightsWords.counter(nil))
        XCTAssertNil(InsightsWords.counter(""))
    }

    /// Every trigger the site has (`tripwires.ts`), as a sentence.
    func testWhereEachTripwireGoes() {
        let all = [
            ("< −30 min/night", "Trips below −30 min a night"),
            ("< 50%", "Trips below 50%"),
            ("< 0.50", "Trips below 0.50"),
            ("below 2 days", "Trips after 2 days below"),
            ("+4 bpm, 3 days", "Trips 4 bpm over for 3 days"),
            ("3 in a row", "Trips on 3 in a row"),
            ("> 8.0", "Trips over 8.0"),
            ("< −0.20/mo", "Trips below −0.20 a month"),
            ("gap < 3% & improving", "Trips with a gap under 3% and improving"),
            ("temperature + one more sign", "Trips on temperature and one more sign"),
            ("3 nights apart", "Trips on 3 nights apart"),
        ]
        for (raw, said) in all { XCTAssertEqual(InsightsWords.trigger(raw), said) }
    }

    func testEveryTripwireAndInstrumentHasSomewhereToGo() {
        for key in ["sleep-balance", "weekly-volume", "acwr", "hrv-crossing", "resting-hr", "recovery-reds", "strain-balance", "vo2-slope", "segment-pb",
                    "illness-watch", "device-agreement"] {
            XCTAssertNotNil(InsightsWords.watches(key), key)
        }
        for key in ["acwr", "monotony", "polarised", "sri", "circadian", "autonomic", "balance", "efficiency"] { XCTAssertNotNil(InsightsWords.reads(key), key) }
        for key in ["recovery", "hrvTrend", "sleepQuality", "loadBalance"] { XCTAssertNotNil(InsightsWords.factor(key), key) }
        XCTAssertNil(InsightsWords.watches("something-new"))
        XCTAssertNil(InsightsWords.reads("something-new"))
        XCTAssertNil(InsightsWords.factor("something-new"))
        XCTAssertTrue(InsightsWords.welcome("segment-pb"))
        XCTAssertFalse(InsightsWords.welcome("acwr"))
    }

    func testAnInstrumentsWords() {
        XCTAssertEqual(InsightsWords.verdict("0.57 · undertraining"), "Undertraining")
        XCTAssertEqual(InsightsWords.verdict("+1.0 h · drift late"), "Drift late")
        XCTAssertNil(InsightsWords.verdict("88% easy"))
        XCTAssertNil(InsightsWords.verdict("Needs 28d"))
        XCTAssertEqual(InsightsWords.name("ACWR · EWMA"), "ACWR")
        XCTAssertEqual(InsightsWords.name("Circadian drift"), "Circadian drift")
        XCTAssertEqual(InsightsWords.window("28d"), "28 days")
        XCTAssertEqual(InsightsWords.window("7 nights"), "7 nights")
        XCTAssertEqual(InsightsWords.figure("−43", "min/night"), "−43 min")
        XCTAssertEqual(InsightsWords.figure("88", "% easy"), "88%")
        XCTAssertEqual(InsightsWords.figure("+1.0", "h"), "+1.0 h")
        XCTAssertEqual(InsightsWords.figure("0.57", nil), "0.57")
        XCTAssertEqual(InsightsWords.figure("—", "h"), "—")
        XCTAssertEqual(InsightsWords.instrument("0.57 · undertraining", "28d", "It is thin."), "Undertraining, over 28 days. It is thin.")
        XCTAssertEqual(InsightsWords.instrument("88% easy", "28d", ""), "Over 28 days.")
        XCTAssertEqual(InsightsWords.instrument("Needs 28d", "28d", "Then it reads."), "Needs 28 days. Then it reads.")
    }

    func testTheWebsLinks() throws {
        let read = try JSONDecoder().decode(MeasuresRead.self, from: Data(#"""
        {"generatedAt": "x", "lead": [], "measures": [], "tried": 3,
         "nodes": [{"key": "bed", "label": "Bedtime", "opens": null}, {"key": "sleep", "label": "Sleep", "opens": "sleep"},
                   {"key": "minutes", "label": "Training", "opens": null}, {"key": "daylight", "label": "Daylight", "opens": null}],
         "links": [{"from": "bed", "to": "sleep", "strength": "strong", "rises": false, "detail": "Sleep: 27m more than your normal when early, 30m less after 23:10", "figure": "−57m"},
                   {"from": "minutes", "to": "daylight", "strength": "slight", "rises": true, "detail": "Daylight: more", "figure": "+9"},
                   {"from": "daylight", "to": "sleep", "strength": "slight", "rises": true, "detail": "Sleep: more", "figure": "+9m"}]}
        """#.utf8))
        XCTAssertEqual(InsightsWords.detail(read.links[0].detail), "27m more than your normal when early, 30m less after 23:10")
        XCTAssertEqual(InsightsWords.detail("Nothing to take off"), "Nothing to take off")
        XCTAssertEqual(InsightsWords.shown(read.links, picked: nil, few: 2).map(\.from), ["bed", "minutes"])
        XCTAssertEqual(InsightsWords.shown(read.links, picked: "sleep").map(\.from), ["bed", "daylight"])
        XCTAssertEqual(InsightsWords.title(read.links[0], read.nodes), "Bedtime and sleep")
        XCTAssertEqual(InsightsWords.heading(nil, of: 14), "The five strongest. Touch one above for its own")
        XCTAssertEqual(InsightsWords.heading(nil, of: 3), "What goes with what")
        XCTAssertEqual(InsightsWords.heading(read.nodes[0], of: 14), "What goes with bedtime")
        XCTAssertEqual(InsightsWords.spoken(read.nodes[1], read.links, read.nodes), "Goes with Bedtime, the other way; Daylight")
    }

    func testAListOfThem() {
        XCTAssertEqual(InsightsWords.list([]), "")
        XCTAssertEqual(InsightsWords.list(["1"]), "1")
        XCTAssertEqual(InsightsWords.list(["1", "2"]), "1 and 2")
        XCTAssertEqual(InsightsWords.list(["1", "2", "3"]), "1, 2 and 3")
    }

    func testAnAbbreviationKeepsItsCapitals() {
        XCTAssertEqual("HRV".lowercasedFirst, "HRV")
        XCTAssertEqual("VO₂max".lowercasedFirst, "VO₂max")
        XCTAssertEqual("Resting heart".lowercasedFirst, "resting heart")
        XCTAssertEqual("A".lowercasedFirst, "a")
        XCTAssertEqual("".lowercasedFirst, "")
    }

    func testThePagesSentences() {
        let read = [ReadRun(text: "Bedtime", weight: "strong"), ReadRun(text: " and sleep go together most.", weight: "plain")]
        XCTAssertEqual(InsightsWords.lead(read, lede: "Today: fine.", tripped: 0).spoken, "Bedtime and sleep go together most.")
        XCTAssertEqual(InsightsWords.lead(read, lede: nil, tripped: 1).spoken, "Bedtime and sleep go together most. One tripwire has tripped.")
        XCTAssertEqual(InsightsWords.lead(read, lede: nil, tripped: 2).runs.last, .init("Two tripwires have tripped.", .bad))
        XCTAssertEqual(InsightsWords.lead([], lede: "Today: fine.", tripped: 0).spoken, "Today: fine.")
        XCTAssertEqual(InsightsWords.lead([], lede: "", tripped: 0).spoken, "How your body has been, and what goes with what.")

        XCTAssertEqual(InsightsWords.instruments(watch: 3, good: 2, of: 8).spoken, "Three of eight are worth watching. Two are where they should be.")
        XCTAssertEqual(InsightsWords.instruments(watch: 1, good: 1, of: 8).spoken, "One of eight is worth watching. One is where it should be.")
        XCTAssertEqual(InsightsWords.instruments(watch: 0, good: 8, of: 8).spoken, "Nothing is worth watching. All eight are where they should be.")
        XCTAssertEqual(InsightsWords.instruments(watch: 0, good: 3, of: 8).spoken, "Nothing is worth watching, of the eight instruments.")
        XCTAssertEqual(InsightsWords.instruments(watch: 0, good: 0, of: 0).spoken, "No instruments yet. They need a few weeks of days.")

        XCTAssertEqual(InsightsWords.tripwires(tripped: 2, close: 3, clear: 6, unread: 0).spoken, "Two have tripped and three are close.")
        XCTAssertEqual(InsightsWords.tripwires(tripped: 1, close: 0, clear: 9, unread: 1).spoken, "One has tripped. One has no reading yet.")
        XCTAssertEqual(InsightsWords.tripwires(tripped: 0, close: 1, clear: 10, unread: 0).spoken, "Nothing has tripped, and one is close.")
        XCTAssertEqual(InsightsWords.tripwires(tripped: 0, close: 0, clear: 11, unread: 0).spoken, "All 11 are clear. Nothing has crossed its line.")
        // One with nothing to read is not one that is clear.
        XCTAssertEqual(InsightsWords.tripwires(tripped: 0, close: 0, clear: 9, unread: 2).spoken, "Nothing has crossed its line. Two have no reading yet.")
        XCTAssertEqual(InsightsWords.tripwires(tripped: 0, close: 0, clear: 0, unread: 11).spoken, "None of the 11 has a reading yet.")
        XCTAssertEqual(InsightsWords.tripwires(tripped: 0, close: 0, clear: 0, unread: 0).spoken, "No tripwires yet.")
        func wires(_ live: Int, _ clear: Int, _ unread: Int) -> [String] {
            let way = InsightsWords.wires(live: live, clear: clear, unread: unread)
            return [way.title, way.detail]
        }
        XCTAssertEqual(wires(0, 11, 0), ["All 11 tripwires are clear", "Nothing has crossed its line"])
        XCTAssertEqual(wires(0, 9, 2), ["9 tripwires are clear", "Two have no reading yet"])
        XCTAssertEqual(wires(3, 8, 0), ["8 more are clear", "Every line, and where each stands"])
        XCTAssertEqual(wires(3, 1, 7), ["1 more is clear", "Seven have no reading yet"])
        XCTAssertEqual(wires(2, 0, 0), ["Every tripwire", "Every line, and where each stands"])

        XCTAssertEqual(InsightsWords.moves("FIXED LIGHTS-OUT WINDOW").spoken, "Fixed lights-out window comes first. It would buy you the most for what it costs.")
        XCTAssertEqual(InsightsWords.experiments(live: "Day 21 of 21", queued: 2).spoken, "One is running, day 21 of 21. Two are waiting.")
        XCTAssertEqual(InsightsWords.experiments(live: "", queued: 0).spoken, "One is running.")
        XCTAssertEqual(InsightsWords.experiments(live: nil, queued: 1).spoken, "Nothing is running. One is waiting.")
        XCTAssertEqual(InsightsWords.number(12), "12")
    }
}
