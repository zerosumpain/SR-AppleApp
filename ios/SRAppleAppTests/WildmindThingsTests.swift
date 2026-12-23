import XCTest
@testable import SRAppleApp

/// What the inventions panel and an invention's page say, and the parts its
/// recipe is drawn from. Foundation only: also run on Linux by
/// `scripts/home-check.sh`.
final class WildmindThingsTests: XCTestCase {

    private func list(older: Bool = false) throws -> WildmindInventions {
        let body = WildmindDemoLife.inventions(older: older).merging(["state": "live", "v": 1, "valley": WildmindDemoLife.valley(), "refused": [String]()]) { mine, _ in mine }
        return try JSONDecoder().decode(WildmindInventions.self, from: try JSONSerialization.data(withJSONObject: body))
    }

    private func page(_ id: String) throws -> WildmindExplained {
        let body: [String: Any] = ["state": "live", "v": 1, "valley": WildmindDemoLife.valley(), "invention": try XCTUnwrap(WildmindDemoLife.invention(id), id)]
        let reply = try JSONDecoder().decode(WildmindExplainedReply.self, from: try JSONSerialization.data(withJSONObject: body))
        XCTAssertFalse(reply.offline)
        return try XCTUnwrap(reply.invention)
    }

    private func explained(_ json: String) throws -> WildmindExplained { try JSONDecoder().decode(WildmindExplained.self, from: Data(json.utf8)) }

    // MARK: - The panel

    func testGroupedByTheProblemEachSolves() throws {
        let groups = WildmindThings.groups(try list())
        XCTAssertEqual(groups.map(\.id), ["warmth", "food", "cooking", "water", "sleep", "carrying", "tools", "materials", "travel"])
        XCTAssertEqual(groups.reduce(0) { $0 + $1.all.count }, 19)
        for group in groups {
            XCTAssertEqual(group.all.count, group.problem.count, group.id)
            XCTAssertNotNil(WildmindThings.need(group.id), group.id)
        }
        // What they make most first, and what nobody has made kept apart.
        XCTAssertEqual(groups[0].used.map(\.id), ["fire_drill", "clay_hearth_ring", "leaf_and_reed_shelter", "fur_and_feather_wrap"])
        XCTAssertEqual(groups.last?.used, [])
        XCTAssertEqual(groups.last?.unmade.map(\.id), ["six_log_raft"])
        // One nobody counts comes after the ones that are known to be made.
        XCTAssertEqual(groups[2].used.last?.id, "smoked_fish")
    }

    func testAnOlderValleyIsOnePlainList() throws {
        let reply = try list(older: true)
        XCTAssertEqual(WildmindThings.groups(reply), [])
        XCTAssertEqual(reply.count, 19)
        let basket = try XCTUnwrap(reply.inventions.first { $0.id == "reed_basket" })
        XCTAssertEqual(WildmindThings.does(basket), basket.description)
        XCTAssertEqual(WildmindThings.credit(basket), "Wren, day 4")
        XCTAssertNil(basket.made)
        XCTAssertFalse(basket.picture)
    }

    /// One whose problem the list does not name is still on the page.
    func testNothingIsLeftOff() throws {
        var reply = try list()
        reply.problems.removeFirst()
        let groups = WildmindThings.groups(reply)
        XCTAssertEqual(groups.last?.problem, .init(key: "other", label: "Everything else", count: 4))
        XCTAssertEqual(groups.reduce(0) { $0 + $1.all.count }, 19)
    }

    func testThePanelsSentence() throws {
        var reply = try list()
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "JKai and Wren have invented 19 things this life, 1 of them today. The newest is the many-hook set-line.")
        reply.valley?.day = 420
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "JKai and Wren have invented 19 things this life. The newest is the many-hook set-line.")
        reply.inventions = [reply.inventions[1]]
        reply.count = 1
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "Wren has invented one thing this life. The newest is smoked fish.")
        reply.inventions = []
        reply.count = 0
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "Nothing has been invented yet. The first idea is usually a tool.")
    }

    /// What an earlier life left them is on the page, and is not theirs: the
    /// count is the one the page before this gives.
    func testWhatWasHandedDownIsNotCountedAsInvented() throws {
        var reply = try list()
        reply.inventions[0].handedDown = true
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "JKai and Wren have invented 18 things this life. The newest is smoked fish.")
        for i in reply.inventions.indices { reply.inventions[i].handedDown = true }
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "Nothing new has been invented yet. 19 things were handed down from an earlier life.")
        reply.inventions = [reply.inventions[0]]
        reply.count = 1
        XCTAssertEqual(WildmindThings.lead(reply).spoken, "Nothing new has been invented yet. One thing was handed down from an earlier life.")

        var one = try list()
        let at = try XCTUnwrap(one.inventions.firstIndex { $0.id == "fur_and_feather_wrap" })
        one.inventions[at].handedDown = true
        let warm = WildmindThings.groups(one)[0]
        XCTAssertTrue(WildmindThings.lead(warm).spoken.hasPrefix("They have 4 things to keep warm and dry, one of them handed down."), WildmindThings.lead(warm).spoken)
        for i in one.inventions.indices { one.inventions[i].handedDown = true }
        XCTAssertTrue(WildmindThings.lead(WildmindThings.groups(one)[0]).spoken.hasPrefix("They have 4 things to keep warm and dry, handed down from an earlier life."))
    }

    func testOneProblemsSentence() throws {
        let groups = WildmindThings.groups(try list())
        let warmth = try XCTUnwrap(groups.first { $0.id == "warmth" })
        XCTAssertEqual(WildmindThings.lead(warmth).spoken, "They have invented 4 things to keep warm and dry. \(try XCTUnwrap(warmth.problem.why))")
        let raft = try XCTUnwrap(groups.first { $0.id == "travel" })
        XCTAssertTrue(WildmindThings.lead(raft).spoken.hasPrefix("They have invented one thing to get about."))
        let other = WildmindThings.Group(problem: .init(key: "other", label: "Everything else", count: 2), used: [], unmade: [.init(id: "a", name: "A"), .init(id: "b", name: "B")])
        XCTAssertEqual(WildmindThings.lead(other).spoken, "Everything else: 2 things.")
    }

    func testCredit() throws {
        let reply = try list()
        func credit(_ id: String) throws -> String { WildmindThings.credit(try XCTUnwrap(reply.inventions.first { $0.id == id })) }
        XCTAssertEqual(try credit("many_hook_set_line"), "Wren, day 404. Built once")
        XCTAssertEqual(try credit("fired_clay_pot"), "JKai, day 95. Made 25 times")
        XCTAssertEqual(try credit("six_log_raft"), "JKai, day 322. Not built yet")
        XCTAssertEqual(try credit("smoked_fish"), "Wren, day 371")
        XCTAssertEqual(WildmindThings.times(2, placed: false), "made twice")
        XCTAssertEqual(WildmindThings.credit(.init(id: "x", name: "X")), "Invented here")
    }

    func testSearch() throws {
        let reply = try list()
        func found(_ typed: String) -> [String] { reply.inventions.filter { WildmindThings.matches($0, typed) }.map(\.id) }
        XCTAssertEqual(found("  "), reply.inventions.map(\.id))
        XCTAssertEqual(found("Fish trap"), ["woven_reed_fish_trap"])
        XCTAssertEqual(found("wren feather"), ["fur_and_feather_wrap", "feather_bed"])
        XCTAssertEqual(found("submarine"), [])
    }

    // MARK: - One of them

    func testItsSentence() throws {
        XCTAssertEqual(WildmindThings.lead(try page("many_hook_set_line")).spoken, "Wren invented the many-hook set-line on day 404, to get food.")
        XCTAssertEqual(WildmindThings.lead(try page("twisted_fibre_cord")).spoken, "JKai invented the twisted fibre cord on day 122, to build with.")
        XCTAssertEqual(WildmindThings.lead(try explained(#"{"id":"a","name":"Leaf bed","handedDown":true,"solves":{"key":"sleep","label":"Sleeping well"}}"#)).spoken,
                       "The leaf bed was handed down from an earlier life, to sleep well.")
        XCTAssertEqual(WildmindThings.lead(try explained(#"{"id":"a","name":"Leaf bed","solves":{"key":"flying"}}"#)).spoken, "The leaf bed was invented.")
        XCTAssertEqual(WildmindThings.named("Seasoned firewood", kind: "material"), "seasoned firewood")
        XCTAssertEqual(WildmindThings.named("Charcoal-clay night brick", kind: "material"), "the charcoal-clay night brick")
        // Every problem the valley knows has its own words.
        XCTAssertEqual(WildmindThings.needs.count, 12)
        XCTAssertEqual(Set(WildmindThings.needs.map(\.symbol)).count, 12)
    }

    func testTheRecipeInParts() throws {
        let line = try page("many_hook_set_line")
        let materials = WildmindThings.materials(line.recipe)
        XCTAssertEqual(materials.map(\.name), ["Bone-hook hand line", "Twisted fibre cord", "Bone", "Stone", "Sticks"])
        XCTAssertEqual(materials.map(\.amount), ["1", "2", "5", "4", "2"])
        XCTAssertEqual(materials.map(\.family), [.made, .made, .animal, .stone, .wood])
        XCTAssertEqual(materials.map(\.link), ["bone_hook_hand_line", "twisted_fibre_cord", nil, nil, nil])
        // The materials are drawn, so gathering them is not said again.
        let steps = WildmindThings.steps(line.recipe)
        XCTAssertEqual(steps.map(\.text), ["Have to hand something that ties things together.",
                                           "Mark out a site on open, level ground and bring the materials to it.", "Build for 1.5 hours."])
        XCTAssertEqual(steps.map(\.id), [0, 1, 2])
        XCTAssertNil(WildmindThings.yields(line.recipe))
    }

    func testWhatItIsMadeAtOrOnHasAPage() throws {
        let bed = WildmindThings.steps(try page("feather_bed").recipe)
        XCTAssertEqual(bed.first?.thing?.id, "leaf_bed")
        let fish = try page("smoked_fish")
        XCTAssertEqual(WildmindThings.steps(fish.recipe).first?.thing?.id, "fish_smoking_rack")
        XCTAssertEqual(WildmindThings.yields(fish.recipe), "2 at a time")
        // Two at a making, and the step says so.
        XCTAssertNil(WildmindThings.yields(try page("twisted_fibre_cord").recipe))
        XCTAssertEqual(WildmindThings.steps(nil), [])
        // Nothing drawn: gathering is a step like any other.
        XCTAssertEqual(WildmindThings.steps(.init(steps: ["Gather 3 × clay."])).count, 1)
    }

    /// Every raw material the real valley has used so far.
    func testMaterialsByWhatTheyAre() {
        let known: [(WildmindThings.Family, [String])] = [
            (.plant, ["Plant fibre", "Reeds", "Leaves", "Flax"]),
            (.wood, ["Sticks", "Log", "Bark", "Fire hardened sticks", "Bamboo"]),
            (.stone, ["Stone", "Flint", "Obsidian", "Rock salt"]),
            (.clay, ["Clay"]),
            (.sticky, ["Pine resin", "Beeswax", "Animal fat", "Wild honey"]),
            (.animal, ["Feathers", "Fur pelt", "Bone", "Sinew", "Wool", "Animal hide"]),
            (.water, ["Fresh water"]),
            (.food, ["Wild grain", "Hazelnuts", "Berries", "Raw fish", "Raw meat", "Cooked meat", "Wild greens"]),
            (.fuel, ["Natural charcoal", "Coal", "Wood ash"]),
            (.metal, ["Iron ore", "Tin ore"]),
        ]
        for (family, names) in known {
            for name in names { XCTAssertEqual(WildmindThings.family(name, kind: "material", invented: false), family, name) }
        }
        XCTAssertEqual(WildmindThings.family("Clay pot", kind: "tool", invented: true), .made)
        XCTAssertEqual(WildmindThings.family("Something new", kind: "food", invented: false), .food)
    }

    func testWhatItChanged() throws {
        let line = WildmindThings.changes(try page("many_hook_set_line").changed)
        XCTAssertEqual(line[0].bars, [.init(label: "Before", figure: "28%", share: 0.28), .init(label: "With it", figure: "42%", share: 0.42)])
        XCTAssertNil(line[0].doubt)
        XCTAssertEqual(line[1].doubt, "An estimate")
        XCTAssertEqual(line[1].bars, [])
        let hearth = WildmindThings.changes(try page("clay_hearth_ring").changed)
        XCTAssertEqual(hearth[0].bars.map(\.figure), ["2h 12m", "1h 18m"])
        XCTAssertEqual(hearth[0].bars[0].share, 1)
        XCTAssertEqual(hearth[0].bars[1].share, 1.3 / 2.2, accuracy: 0.001)
        XCTAssertEqual(WildmindThings.changes(try page("woven_reed_fish_trap").changed)[1].doubt, "Could be chance")
        XCTAssertEqual(WildmindThings.figure(1276, "°C"), "1,276°C")
        XCTAssertEqual(WildmindThings.figure(1.4, "times"), "1.4 times")
        XCTAssertEqual(WildmindThings.figure(1, "times"), "no faster")
        XCTAssertEqual(WildmindThings.figure(0.9, "a day"), "0.9 a day")
        // One that says nothing about being sure is not said to be.
        XCTAssertEqual(try explained(#"{"id":"a","name":"A","changed":[{"kind":"new","text":"Better."},{"kind":"best"}]}"#).changed,
                       [.init(kind: "new", sure: false, text: "Better.")])
    }

    func testTheWeekBeforeIt() throws {
        let week = WildmindThings.week(try page("many_hook_set_line").why?.spent)
        XCTAssertEqual(week.map(\.label), ["Food", "Water", "Firewood", "Materials"])
        XCTAssertEqual(week.map(\.figure), ["3h 54m", "1h 6m", "2h 6m", "24m"])
        XCTAssertEqual(week.map(\.lit), [true, false, false, false])
        XCTAssertEqual(week[0].share, 1)
        XCTAssertEqual(WildmindThings.week(nil), [])
        XCTAssertEqual(WildmindThings.week(.init(line: "food")), [])
    }

    func testWhoMadeThem() throws {
        let pot = WildmindThings.split(try page("fired_clay_pot").use)
        XCTAssertEqual(pot.map(\.n), [11, 14])
        XCTAssertEqual(pot[0].share, 0.44, accuracy: 0.001)
        XCTAssertEqual(WildmindThings.split(try page("many_hook_set_line").use), [], "one maker is not a split")
        XCTAssertEqual(WildmindThings.split(try page("smoked_fish").use), [])
    }

    func testWhereItCameFromAndWhatItLedTo() throws {
        let line = try page("many_hook_set_line")
        XCTAssertEqual(WildmindThings.from(line).map(\.id), ["woven_reed_fish_trap", "twisted_fibre_cord", "bone_hook_hand_line"], "oldest first")
        XCTAssertEqual(WildmindThings.from(line).map(\.how), ["It improves on this", "Goes into it", "Goes into it"])
        XCTAssertEqual(WildmindThings.from(line)[0].credit, "Wren, day 29")
        XCTAssertEqual(WildmindThings.ledTo(line), [])
        let cord = WildmindThings.ledTo(try page("twisted_fibre_cord"))
        XCTAssertEqual(cord.count, 7)
        XCTAssertEqual(cord.last?.id, "many_hook_set_line")
        XCTAssertEqual(cord.last?.how, "Has one in it")
        XCTAssertEqual(WildmindThings.more(4, of: 7), "3 more")
        XCTAssertNil(WildmindThings.more(7, of: 7))
    }

    func testTheTriesBeforeIt() throws {
        XCTAssertEqual(WildmindThings.tries(try page("many_hook_set_line").tries), "2 tries before it")
        XCTAssertNil(WildmindThings.tries(try page("leaf_bed").tries))
        XCTAssertEqual(WildmindThings.tries(.init(count: 1, list: [])), "One try before it")
    }

    /// A valley that cannot explain one yet: what its list said, in the same
    /// places, and nothing made up.
    func testAPageFromTheListAlone() throws {
        let entry = try XCTUnwrap(try list(older: true).inventions.first { $0.id == "reed_basket" })
        let x = WildmindThings.explained(entry)
        XCTAssertEqual(x.what, entry.description)
        XCTAssertEqual(x.how?.reason, entry.rationale)
        XCTAssertEqual(x.how?.notes, entry.notes)
        XCTAssertEqual(x.summary, "craft: 12 Reeds, 2 Sticks; 90 min")
        XCTAssertNil(x.recipe)
        XCTAssertNil(x.use)
        XCTAssertNil(x.need)
        XCTAssertEqual(WildmindThings.lead(x).spoken, "Wren invented the reed basket on day 4.")
    }

    /// The parts of the page in the order they are read, and none that is empty.
    func testOnlyThePartsWithSomethingToSay() throws {
        let line = try page("many_hook_set_line")
        XCTAssertEqual(WildmindThings.parts(line), [.what, .why, .made, .works, .changed, .use, .from, .tries])
        XCTAssertEqual(WildmindThings.title(.why, line), "Why Wren wanted it")
        XCTAssertEqual(WildmindThings.title(.made, line), "How it is made")
        XCTAssertTrue(WildmindThings.detail(.made, line)?.hasSuffix("of work") == true, WildmindThings.detail(.made, line) ?? "nothing")
        XCTAssertEqual(WildmindThings.detail(.why, line), "It was spring")
        XCTAssertEqual(WildmindThings.parts(WildmindExplained(id: "x", name: "X")), [])
        var bare = WildmindExplained(id: "x", name: "X")
        bare.why = .init()
        bare.how = .init()
        bare.use = .init()
        bare.does = ["It cuts."]
        XCTAssertEqual(WildmindThings.parts(bare), [.made], "An empty answer is not a part.")
        XCTAssertEqual(WildmindThings.title(.made, bare), "What it does")
        XCTAssertEqual(WildmindThings.title(.why, bare), "Why they wanted it")
    }

    /// From an older valley the list has all there is, and that is still a page.
    func testTheShortPage() throws {
        let reply = try list(older: true)
        let basket = WildmindThings.explained(try XCTUnwrap(reply.inventions.first { $0.id == "reed_basket" }))
        let parts = WildmindThings.parts(basket)
        XCTAssertEqual(parts.first, .what)
        XCTAssertTrue(parts.contains(.made))
        XCTAssertEqual(WildmindThings.title(.made, basket), "How it is made")
        XCTAssertNil(WildmindThings.detail(.made, basket))
    }

    // MARK: - The replies

    func testAnAnswerWithNoInventionIsNoAnswer() throws {
        XCTAssertTrue(try JSONDecoder().decode(WildmindExplainedReply.self, from: Data(#"{"state":"live","invention":null}"#.utf8)).offline)
        XCTAssertTrue(try JSONDecoder().decode(WildmindExplainedReply.self, from: Data(#"{"state":"offline"}"#.utf8)).offline)
    }

    func testPictures() throws {
        let reply = try JSONDecoder().decode(WildmindPictures.self, from: Data(#"{"state":"live","size":"small","pictures":[{"id":"a","w":168,"h":126,"png":"iVBOR"},{"id":"b"}]}"#.utf8))
        XCTAssertEqual(reply.pictures.map(\.id), ["a"])
        XCTAssertFalse(reply.offline)
    }

    /// A real page's awkward parts: nulls, a recipe that is only a station,
    /// an empty reason, and a relation this build has not heard of.
    func testAwkwardParts() throws {
        let x = try explained("""
        {"id":"smoked_fish","name":"Smoked fish","who":null,"by":null,"day":453,"kind":"food","solves":null,"what":"","does":["One is about 7% of a day's food for one person.",null],
         "figures":[{"label":"Weighs","value":"0.4 kg"},{"label":"Keeps"}],"why":{"problem":null,"idea":null,"then":null,"matters":null,"spent":{"line":"food","hours":{"food":1.8}}},
         "how":{"reason":"","using":[],"notes":null,"limits":[]},"recipe":{"inputs":[],"tools":[{"need":"x"}],"heat":null,"station":{"id":"rack","name":"Rack","invented":true},"makes":1,
         "steps":["It comes out of the rack, not from a maker's hands."]},"changed":[],"use":{"made":null,"by":[],"says":null},
         "from":[{"id":"rack","name":"Rack","how":"beside","invented":true,"by":null,"day":null}],"ledTo":null,"tries":{"count":0,"list":[]},"picture":true}
        """)
        XCTAssertNil(x.what)
        XCTAssertEqual(x.does.count, 1)
        XCTAssertEqual(x.figures, [.init(label: "Weighs", value: "0.4 kg")])
        XCTAssertNil(x.how?.reason)
        XCTAssertEqual(x.recipe?.tools, [])
        XCTAssertNil(x.use?.made)
        XCTAssertEqual(WildmindThings.week(x.why?.spent).count, 1)
        XCTAssertEqual(WildmindThings.from(x), [.init(id: "rack", name: "Rack", how: "It came from this", credit: nil, invented: true)])
        XCTAssertEqual(WildmindThings.lead(x).spoken, "Smoked fish was invented on day 453.")
    }
}
