import Foundation

// MARK: - Demo Wildmind: a long life
//
// What `GET api/native/wildmind/stats`, `inventions`, `invention` and
// `pictures` answer in the demo (`WildmindDemoLane`): day 404 of the ninth
// life of a line, the longest so far, nineteen inventions in. Every word and
// figure is made up here, in the shapes and the turns of phrase the real
// valley uses, and nothing is written twice: what an invention led to is
// worked out from what the later ones are made of, the list from the pages,
// and the charts by arithmetic, so the same run gives the same pictures.
//
// The stills are the valley's own drawing code's, a few kilobytes each, kept
// beside this file (`Demo/`). Foundation only, so the Linux harness runs it;
// there it has no stills.
enum WildmindDemoLife {
    /// `-SRDemoWildmind <scene>`, for the picture tests.
    enum Scene: String {
        /// Day 404, both well.
        case well
        /// JKai has just died and the next life has not begun.
        case died
        /// Two days into the next one.
        case next
        /// A valley from before it could answer any of this.
        case older
    }

    static let scene: Scene = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let at = args.firstIndex(of: "-SRDemoWildmind"), at + 1 < args.count, let asked = Scene(rawValue: args[at + 1]) { return asked }
        #endif
        return .well
    }()

    static let generation = 9
    static let day = 404
    static let clock = "Day 404, 15:30"

    static func valley(_ scene: Scene = .well) -> [String: Any] {
        scene == .next ? ["seed": 7, "generation": generation + 1, "day": 2, "clock": "Day 2, 09:10"]
            : ["seed": 7, "generation": generation, "day": day, "clock": clock]
    }

    private static let main = "main", companion = "companion"
    private static func name(_ who: String) -> String { who == companion ? "Wren" : "JKai" }

    // MARK: The lives

    private struct Past {
        let n: Int
        let days: Double
        let who: String
        let cause: String
        let words: String
    }

    private static let past: [Past] = [
        Past(n: 1, days: 29.7, who: main, cause: "starvation", words: "hunger"),
        Past(n: 2, days: 113, who: companion, cause: "cold", words: "the cold"),
        Past(n: 3, days: 33.1, who: main, cause: "cold", words: "the cold"),
        Past(n: 4, days: 151.1, who: main, cause: "cold", words: "the cold"),
        Past(n: 5, days: 31.4, who: companion, cause: "cold", words: "the cold"),
        Past(n: 6, days: 352.3, who: main, cause: "cold", words: "the cold"),
        Past(n: 7, days: 75.6, who: companion, cause: "starvation", words: "hunger"),
        Past(n: 8, days: 236.6, who: main, cause: "starvation", words: "hunger"),
    ]

    // MARK: The inventions

    private struct Change {
        let kind: String
        let text: String
        var sure = true
        var before: Double? = nil
        var after: Double? = nil
        var unit: String? = nil
    }

    private struct Thing {
        let id: String
        let name: String
        let who: String
        let day: Int
        let hour: Int
        let minute: Int
        let kind: String
        let solves: String
        let what: String
        let does: [String]
        var figures: [(String, String)] = []
        var problem: String? = nil
        var idea: String? = nil
        /// Food, water, firewood and materials: hours a day the week before.
        var week: [Double] = []
        let reason: String
        var using: [String] = []
        var notes: [String] = []
        /// Raw stuff by its id, or an earlier invention's.
        var inputs: [(String, Int)] = []
        var tools: [String] = []
        var heat: Int? = nil
        var onto: String? = nil
        var outOf: String? = nil
        var better: String? = nil
        var minutes: Int? = nil
        var makes = 1
        var changed: [Change] = []
        /// By JKai and by Wren; nil for what only comes out of something.
        var made: (Int, Int)? = (0, 0)
        var last: Int? = nil
        var standing = 0
        var eaten: (Int, Int)? = nil
        var tries: [(Int, String, String)] = []

        var placed: Bool { kind == "structure" }
    }

    private static let raw: [String: (String, String)] = [
        "fibre": ("Plant fibre", "material"), "sticks": ("Sticks", "material"), "reeds": ("Reeds", "material"),
        "leaves": ("Leaves", "material"), "log": ("Log", "material"), "stone": ("Stone", "material"), "flint": ("Flint", "material"),
        "clay": ("Clay", "material"), "bone": ("Bone", "material"), "sinew": ("Sinew", "material"), "feathers": ("Feathers", "material"),
        "hide": ("Animal hide", "material"), "resin": ("Pine resin", "material"), "fish": ("Raw fish", "food"),
    ]

    private static let things: [Thing] = early + later

    private static let early: [Thing] = [
        Thing(id: "fire_drill", name: "Fire drill", who: main, day: 2, hour: 18, minute: 20, kind: "tool", solves: "warmth",
              what: "A straight stick spun hard against a notched board until the dust smoulders.",
              does: ["It starts a fire."], figures: [("Weighs", "0.6 kg"), ("Lasts", "about 120 uses")],
              reason: "Friction heats the wood, and the notch gathers the hot dust into an ember.",
              notes: ["Works only with dry wood."], inputs: [("sticks", 2)], minutes: 30,
              changed: [Change(kind: "first", text: "The first thing in this life that starts a fire.")], made: (14, 9), last: 391),
        Thing(id: "leaf_bed", name: "Leaf bed", who: main, day: 3, hour: 21, minute: 40, kind: "structure", solves: "sleep",
              what: "A thick, loose layer of leaves spread wide enough to lie on, to keep a sleeper off the ground.",
              does: ["Somewhere for one to sleep, with 63% of the rest the best bed can give. It is soft and keeps the cold of the ground off, but lets the damp in."],
              figures: [("Weighs", "2 kg")],
              reason: "Dry leaves are soft and hold still air, so a deep layer keeps a body off the cold ground.",
              inputs: [("leaves", 20)], minutes: 15,
              changed: [Change(kind: "first", text: "The first thing in this life that is made to sleep on.")], made: (5, 6), last: 209),
        Thing(id: "leaf_and_reed_shelter", name: "Leaf-and-reed shelter", who: main, day: 3, hour: 12, minute: 10, kind: "structure", solves: "warmth",
              what: "Bent sticks tied at the top and thatched with reeds, then leaves. It leans, but the rain stays out.",
              does: ["Shelter that is 3°C warmer than outside and keeps off 40% of the rain. Room for two."], figures: [("Weighs", "18 kg")],
              reason: "Overlapped reeds shed water down their length, and the leaves under them hold still air.",
              inputs: [("sticks", 8), ("reeds", 20), ("leaves", 12)], minutes: 120,
              changed: [Change(kind: "first", text: "The first thing in this life that is a roof over their heads.")], made: (4, 3), last: 377, standing: 1),
        Thing(id: "reed_basket", name: "Reed basket", who: companion, day: 4, hour: 10, minute: 30, kind: "container", solves: "carrying",
              what: "Green lake reeds woven over a ring of bent sticks. Light, and tight enough to carry roots without losing the small ones.",
              does: ["Lets one person carry 9 kg more."], figures: [("Weighs", "1.1 kg"), ("Lasts", "about 300 uses")],
              reason: "Reeds bend without snapping while they are green, and the ring keeps the mouth open as the weave dries.",
              notes: ["It can’t hold water: nothing in it is waterproof."], inputs: [("reeds", 12), ("sticks", 2)], minutes: 90,
              changed: [Change(kind: "first", text: "The first thing in this life that lets them carry more.")], made: (3, 8), last: 403),
        Thing(id: "woven_reed_fish_trap", name: "Woven reed fish trap", who: companion, day: 29, hour: 11, minute: 15, kind: "structure", solves: "food",
              what: "A long basket with a funnel for a mouth, staked in the shallows. Fish swim in and cannot find the way out.",
              does: ["Catches about one fish every 2 days on its own."], figures: [("Weighs", "7 kg")],
              week: [3.6, 0.8, 1.9, 0.6],
              reason: "The funnel narrows inwards, so the way in is wide and the way out is a hole the fish has already passed.",
              inputs: [("reeds", 16), ("sticks", 4), ("fibre", 3)], minutes: 150,
              changed: [Change(kind: "first", text: "The first thing in this life that catches fish."),
                        Change(kind: "around", text: "The week before it was made, food took Wren 3.6 hours a day; a week after, 2.8 hours. One week is too little to say it was this.", sure: false)],
              made: (6, 11), last: 398, standing: 2),
        Thing(id: "clay_hearth_ring", name: "Clay hearth ring", who: companion, day: 70, hour: 16, minute: 5, kind: "structure", solves: "warmth",
              what: "A low ring of clay and stones round the fire. It keeps the wind off the embers and is still warm in the morning.",
              does: ["A fire that warms 2 tiles around it by 4°C and burns at up to 700°C, on 30% less fuel than a plain fire."], figures: [("Weighs", "22 kg")],
              week: [2.4, 0.7, 2.2, 0.8],
              reason: "Clay and stone take in heat while the fire burns and give it back slowly, so less wood does the same work.",
              notes: ["Its 20 kg of heat-holding material keep the heat in, so it burns 30% less fuel."],
              inputs: [("clay", 8), ("stone", 6)], minutes: 90,
              changed: [Change(kind: "cut", text: "Cut the time on firewood from 2.2 hours to 1.3 hours a day.", before: 2.2, after: 1.3, unit: "hours a day"),
                        Change(kind: "best", text: "Burns 30% less fuel, up from none with a plain fire.")],
              made: (4, 7), last: 392, standing: 1),
        Thing(id: "fire_side_drying_frame", name: "Fire-side drying frame", who: companion, day: 71, hour: 9, minute: 45, kind: "structure", solves: "cooking",
              what: "Crossed sticks standing in the lee of the hearth, hung with strips of fish and roots.",
              does: ["Stores up to 40 kg, and food in it spoils 35% more slowly."], figures: [("Weighs", "6 kg")],
              reason: "Warm moving air carries the water off, and what is dry keeps.", inputs: [("sticks", 6), ("fibre", 4)], minutes: 60,
              changed: [Change(kind: "first", text: "The first thing in this life that keeps food from spoiling.")], made: (2, 5), last: 266),
        Thing(id: "fired_clay_pot", name: "Fired clay pot", who: main, day: 95, hour: 22, minute: 10, kind: "tool", solves: "water",
              what: "A narrow-necked pot, kneaded by hand, dried in the sun and fired until it rings. It holds water and sits in the embers to cook.",
              does: ["Holds 2 litres of water.", "It cooks food on a fire."], figures: [("Weighs", "1.6 kg"), ("Lasts", "about 2,600 uses")],
              reason: "Clay fired past about 500°C turns hard and holds water, and the hearth reaches 700°C.",
              inputs: [("clay", 2)], heat: 600, minutes: 60,
              changed: [Change(kind: "first", text: "The first thing in this life that holds water.")], made: (11, 14), last: 401),
    ]

    private static let later: [Thing] = [
        Thing(id: "twisted_fibre_cord", name: "Twisted fibre cord", who: main, day: 122, hour: 14, minute: 0, kind: "material", solves: "materials",
              what: "Two strands of plant fibre rolled on the thigh, then twisted back against each other so they grip.",
              does: ["It ties things together."], figures: [("Weighs", "0.1 kg")],
              reason: "Each strand tries to untwist one way and the pair the other, so the cord holds itself shut under load.",
              inputs: [("fibre", 3)], minutes: 15, makes: 2,
              changed: [Change(kind: "first", text: "The first thing in this life that ties things together.")], made: (21, 17), last: 404),
        Thing(id: "bone_chopper", name: "Bone chopper", who: main, day: 150, hour: 10, minute: 20, kind: "tool", solves: "tools",
              what: "A split leg bone ground to an edge on a flat stone and bound to a handle.",
              does: ["It chops wood, cuts and pierces."], figures: [("Weighs", "1.2 kg"), ("Lasts", "about 60 uses")],
              reason: "Bone is hard enough to take an edge and tough enough to keep it through soft wood.",
              inputs: [("bone", 1), ("stone", 1), ("twisted_fibre_cord", 1)], minutes: 50,
              changed: [Change(kind: "first", text: "The first thing in this life that chops wood.")], made: (5, 2), last: 388),
        Thing(id: "sealed_clay_food_jar", name: "Sealed clay food jar", who: main, day: 180, hour: 13, minute: 50, kind: "structure", solves: "cooking",
              what: "A wide fired jar with a flat clay lid, bound down with cord. It stands by the beds and keeps dried food out of the air.",
              does: ["Stores up to 90 kg, and food in it spoils 60% more slowly."], figures: [("Weighs", "9 kg")],
              week: [2.9, 0.8, 1.4, 0.9],
              reason: "Fired clay is hard and lets nothing through, and a lid tied down keeps out the damp and the mice.",
              inputs: [("clay", 4), ("twisted_fibre_cord", 1)], heat: 600, better: "fire_side_drying_frame", minutes: 240,
              changed: [Change(kind: "best", text: "Slows spoiling by 60%, up from 35% with the best before it, the fire-side drying frame.", before: 35, after: 60, unit: "%"),
                        Change(kind: "reckoned", text: "The valley reckoned it would take about 18 minutes a day off their work.", sure: false)],
              made: (3, 4), last: 352, standing: 3),
        Thing(id: "feather_bed", name: "Feather bed", who: companion, day: 212, hour: 20, minute: 30, kind: "structure", solves: "sleep",
              what: "A flat sack of woven fibre stuffed with duck feathers, laid over the old leaves.",
              does: ["Somewhere for one to sleep, with 88% of the rest the best bed can give. It is soft, keeps the cold of the ground off and keeps the damp off."],
              figures: [("Weighs", "3 kg")],
              reason: "Feathers spring back under weight and hold more still air than leaves do.",
              inputs: [("feathers", 20), ("fibre", 6)], onto: "leaf_bed", minutes: 120,
              changed: [Change(kind: "best", text: "Gives 88% of the rest the best bed can, up from 63% with the best before it, the leaf bed.", before: 63, after: 88, unit: "%")],
              made: (3, 3), last: 371, standing: 2),
        Thing(id: "fur_and_feather_wrap", name: "Fur-and-feather wrap", who: companion, day: 240, hour: 12, minute: 40, kind: "clothing", solves: "warmth",
              what: "A hide worn fur inwards, with feathers stitched between it and a second skin.",
              does: ["Worn, it adds 5°C of warmth and keeps off 70% of the rain."], figures: [("Weighs", "2.4 kg"), ("Lasts", "about 200 uses")],
              reason: "Fur and feathers trap air against the body, and the skin outside sheds the rain.",
              inputs: [("hide", 2), ("feathers", 12), ("sinew", 2)], tools: ["something that pierces"], minutes: 150,
              changed: [Change(kind: "first", text: "The first thing in this life that is warm to wear.")], made: (1, 2), last: 330),
        Thing(id: "bone_hook_hand_line", name: "Bone-hook hand line", who: main, day: 298, hour: 8, minute: 15, kind: "tool", solves: "food",
              what: "One bone hook on a length of cord, let down by hand into the deep part of the lake.",
              does: ["Catches fish: each try has a 28% chance."], figures: [("Weighs", "0.3 kg"), ("Lasts", "about 80 uses")],
              reason: "A barbed bone holds a fish that a bare cord would lose.", inputs: [("bone", 1), ("twisted_fibre_cord", 1)], minutes: 40,
              made: (3, 5), last: 397),
        Thing(id: "six_log_raft", name: "Six-log raft", who: main, day: 322, hour: 15, minute: 0, kind: "structure", solves: "travel",
              what: "Six logs side by side, lashed at both ends, to cross the lake without going round the marsh.",
              does: ["Crosses water at 0.6 times walking pace."], figures: [("Weighs", "180 kg")],
              reason: "Dry logs float with room to spare for two people and a basket.", inputs: [("log", 6), ("twisted_fibre_cord", 4)],
              tools: ["something that chops wood"], minutes: 300),
        Thing(id: "flint_digging_hoe", name: "Flint digging hoe", who: companion, day: 336, hour: 9, minute: 30, kind: "tool", solves: "tools",
              what: "A broad flint flake set across the end of a stout stick.",
              does: ["Gathers clay and wild roots 1.4 times as fast as bare hands."], figures: [("Weighs", "1.4 kg"), ("Lasts", "about 90 uses")],
              reason: "Flint keeps its edge in wet ground, and a long handle puts the back into it instead of the wrists.",
              using: ["Break the turf with the corner, then drag it back towards your feet."],
              inputs: [("flint", 1), ("sticks", 1), ("twisted_fibre_cord", 1)], minutes: 45,
              changed: [Change(kind: "first", text: "The first thing in this life that makes gathering clay quicker.")], made: (1, 2), last: 390),
        Thing(id: "fish_smoking_rack", name: "Fish smoking rack", who: companion, day: 371, hour: 17, minute: 20, kind: "structure", solves: "cooking",
              what: "A low frame roofed with reeds, so the smoke has to go round the fish before it gets out.",
              does: ["Turns 2 × raw fish into 2 × smoked fish in 4 hours, at 90°C or hotter."], figures: [("Weighs", "11 kg")],
              reason: "Smoke dries the outside of the fish and keeps the flies off while the inside follows.",
              inputs: [("sticks", 8), ("reeds", 10), ("twisted_fibre_cord", 2)], minutes: 120, made: (0, 1), last: 372, standing: 1),
        Thing(id: "smoked_fish", name: "Smoked fish", who: companion, day: 371, hour: 21, minute: 25, kind: "food", solves: "cooking",
              what: "Fish smoked until it is stiff. It keeps for weeks.",
              does: ["One is about 7% of a day’s food for one person."], figures: [("Weighs", "0.4 kg"), ("Keeps", "about 30 days")],
              reason: "With the water gone there is nothing left for rot to live on.",
              inputs: [("fish", 2)], outOf: "fish_smoking_rack", makes: 2, made: nil, eaten: (41, 38)),
        Thing(id: "many_hook_set_line", name: "Many-hook set-line", who: companion, day: 404, hour: 9, minute: 40, kind: "structure", solves: "food",
              what: "A long cord between two stakes in the shallows, with a row of bone hooks on short leaders. It fishes all day while they are somewhere else.",
              does: ["Catches fish: each try has a 42% chance."], figures: [("Weighs", "8.2 kg")],
              problem: "One hook, one fish, and one of us standing in cold water all morning to get it.",
              idea: "A line that waits on its own, with enough hooks that some of them are lucky.",
              week: [3.9, 1.1, 2.1, 0.4],
              reason: "The hand line showed the hook and cord hold. More hooks give more chances at once, and stones keep them down where the fish are.",
              inputs: [("bone_hook_hand_line", 1), ("twisted_fibre_cord", 2), ("bone", 5), ("stone", 4), ("sticks", 2)],
              tools: ["something that ties things together"], better: "woven_reed_fish_trap", minutes: 90,
              changed: [Change(kind: "best", text: "Catches on 42% of tries, up from 28% with the best before it, the bone-hook hand line.", before: 28, after: 42, unit: "%"),
                        Change(kind: "reckoned", text: "The valley reckoned it would take about 24 minutes a day off their work.", sure: false)],
              made: (0, 1), last: 404, standing: 1,
              tries: [(388, "Set-line with reed hooks", "Reed is too soft to hold a hook’s bend, so every fish pulled free."),
                      (395, "Long line with one big hook", "One hook has one chance, however long the line is.")]),
    ]

    private static func thing(_ id: String) -> Thing? { things.first { $0.id == id } }

    // MARK: Words, by the valley's rules

    private static let problems: [(String, String, String)] = [
        ("warmth", "Keeping warm and dry", "The cold has ended 5 of the 8 lives before this one."),
        ("food", "Getting food", "Hunger has ended 3 of the 8 lives before this one."),
        ("cooking", "Cooking and keeping food", "Food takes each of them about 3 hours a day."),
        ("water", "Water", "Water takes each of them about 0.8 hours a day."),
        ("sleep", "Sleeping well", "Each sleeps about 8.9 hours a day."),
        ("carrying", "Carrying and storing", "Each is on the move for about 5.2 hours a day."),
        ("tools", "Tools for the work", "Fetching materials takes each of them about 0.7 hours a day."),
        ("materials", "Materials to build with", "Fetching materials takes each of them about 0.7 hours a day."),
        ("travel", "Getting about", "Each is on the move for about 5.2 hours a day."),
    ]

    private static func span(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) minutes" }
        let hours = Double(minutes) / 60
        return hours == 1 ? "1 hour" : hours == hours.rounded() ? "\(Int(hours)) hours" : String(format: "%.1f hours", hours)
    }

    private static func label(_ id: String) -> String { raw[id]?.0 ?? thing(id)?.name ?? id }

    private static func some(_ inputs: [(String, Int)]) -> String {
        let all = inputs.map { "\($0.1) × \(label($0.0).lowercased())" }
        return all.count < 2 ? all.first ?? "" : all.dropLast().joined(separator: ", ") + " and " + all[all.count - 1]
    }

    private static func steps(_ t: Thing) -> [String] {
        if let outOf = t.outOf { return ["It comes out of the \(label(outOf).lowercased()), not from a maker's hands."] }
        var out = ["Gather \(some(t.inputs))."]
        if let tool = t.tools.first { out.append("Have to hand \(tool).") }
        if let onto = t.onto {
            out.append("Start from a standing \(label(onto).lowercased()): it is built onto that, and takes its place.")
        } else if t.placed {
            out.append("Mark out a site on open, level ground and bring the materials to it.")
        }
        if let heat = t.heat { out.append("Work beside a lit fire that reaches \(heat)°C.") }
        if let minutes = t.minutes { out.append("\(t.placed ? "Build" : "Work") for \(span(minutes)).\(t.makes > 1 ? " That makes \(t.makes)." : "")") }
        return out
    }

    private static func times(_ n: Int) -> String { n == 1 ? "once" : n == 2 ? "twice" : "\(n) times" }

    private static func says(_ t: Thing) -> Any {
        if let eaten = t.eaten { return "\(eaten.0 + eaten.1) portions eaten, by JKai (\(eaten.0)) and Wren (\(eaten.1))." }
        guard let (a, b) = t.made else { return NSNull() }
        guard a + b > 0 else { return "Worked out, but never made." }
        let last = t.last ?? t.day
        var out = a > 0 && b > 0 ? "Made \(times(a + b)), by JKai (\(a)) and Wren (\(b))," : "Made \(times(a + b)) by \(name(a > 0 ? main : companion)),"
        out += a + b == 1 ? " on day \(last)." : " first on day \(t.day) and last on day \(last)."
        guard t.placed else { return out }
        let count = ["None is", "One is", "Two are", "Three are"][min(3, t.standing)]
        return out + " \(count) standing now."
    }

    // MARK: The documents

    /// What each was made from, by how: `ledTo` is this read backwards.
    private static func roots(_ t: Thing) -> [(id: String, how: String)] {
        var out: [(id: String, how: String)] = []
        if let better = t.better { out.append((better, "better")) }
        if let onto = t.onto { out.append((onto, "onto")) }
        if let outOf = t.outOf { out.append((outOf, "output")) }
        return out + t.inputs.filter { raw[$0.0] == nil }.map { ($0.0, "part") }
    }

    private static func kin(_ id: String, _ how: String) -> [String: Any] {
        let t = thing(id)
        return ["id": id, "name": label(id), "how": how, "invented": true, "by": t.map { name($0.who) } ?? NSNull(), "day": t?.day ?? NSNull()]
    }

    private static func ledTo(_ id: String) -> [[String: Any]] {
        things.flatMap { later in roots(later).filter { $0.id == id }.map { kin(later.id, $0.how) } }
    }

    private static func object(_ id: String) -> [String: Any] {
        ["id": id, "name": label(id), "invented": raw[id] == nil, "kind": raw[id]?.1 ?? thing(id)?.kind ?? "material"]
    }

    private static func recipe(_ t: Thing) -> [String: Any] {
        let inputs = t.inputs.map { id, qty -> [String: Any] in object(id).merging(["qty": qty]) { a, _ in a } }
        return [
            "inputs": inputs, "tools": t.tools.map { ["need": "tool", "says": $0] },
            "heat": t.heat ?? NSNull(), "station": t.outOf.map(object) ?? NSNull(), "onto": t.onto.map(object) ?? NSNull(),
            "minutes": t.minutes ?? NSNull(), "takes": t.minutes.map(span) ?? NSNull(), "makes": t.makes, "steps": steps(t),
        ]
    }

    private static func why(_ t: Thing) -> [String: Any] {
        let line = ["warmth": "fuel", "food": "food", "cooking": "food", "water": "water", "tools": "materials", "materials": "materials"][t.solves] ?? "food"
        var spent: Any = NSNull(), then: Any = NSNull()
        if t.week.count == 4 {
            let hours: [String: Any] = ["food": t.week[0], "water": t.week[1], "fuel": t.week[2], "materials": t.week[3]]
            spent = ["line": line, "hours": hours] as [String: Any]
            let word = line == "fuel" ? "firewood" : line, mine = t.week[["food", "water", "fuel", "materials"].firstIndex(of: line) ?? 0]
            let rest = ["food", "water", "firewood", "materials"].filter { $0 != word }
            then = "The week before, \(word) took \(name(t.who)) \(mine) hours a day"
                + (mine == t.week.max() ? ", more than \(rest[0]), \(rest[1]) or \(rest[2])." : ".")
        }
        return ["problem": t.problem ?? NSNull(), "idea": t.idea ?? NSNull(), "then": then,
                "matters": problems.first { $0.0 == t.solves }?.2 ?? NSNull(), "spent": spent]
    }

    private static func use(_ t: Thing) -> [String: Any] {
        var by: [[String: Any]] = []
        if let (a, b) = t.made {
            if a > 0 { by.append(["who": main, "name": "JKai", "n": a]) }
            if b > 0 { by.append(["who": companion, "name": "Wren", "n": b]) }
        }
        let made: Any = t.made.map { $0.0 + $0.1 } ?? NSNull()
        return ["made": made, "by": by, "first": by.isEmpty ? NSNull() : t.day, "last": by.isEmpty ? NSNull() : t.last ?? t.day,
                "standing": t.standing, "building": 0, "carried": [[String: Any]](), "eaten": [[String: Any]](), "says": says(t)]
    }

    static func invention(_ id: String) -> [String: Any]? {
        guard let t = thing(id) else { return nil }
        let when = String(format: "Day %d, %02d:%02d", t.day, t.hour, t.minute)
        let changed = t.changed.map { c -> [String: Any] in
            ["kind": c.kind, "sure": c.sure, "text": c.text, "before": c.before ?? NSNull(), "after": c.after ?? NSNull(), "unit": c.unit ?? NSNull()]
        }
        let tries = t.tries.map { ["day": $0.0, "what": $0.1, "verdict": $0.2] as [String: Any] }
        var out: [String: Any] = [
            "id": t.id, "name": t.name, "who": t.who, "by": name(t.who), "day": t.day, "minute": t.day * 1440 + t.hour * 60 + t.minute,
            "kind": t.kind, "placed": t.placed, "handedDown": false, "when": when,
            "season": ["spring", "summer", "autumn", "winter"][t.day % 40 / 10],
        ]
        out["solves"] = ["key": t.solves, "label": problems.first { $0.0 == t.solves }?.1 ?? t.solves]
        out["what"] = t.what
        out["does"] = t.does
        out["figures"] = t.figures.map { ["label": $0.0, "value": $0.1] }
        out["why"] = why(t)
        out["how"] = ["reason": t.reason, "using": t.using, "notes": t.notes, "limits": [String]()] as [String: Any]
        out["recipe"] = recipe(t)
        out["changed"] = changed
        out["use"] = use(t)
        out["from"] = roots(t).map { kin($0.id, $0.how) }
        out["ledTo"] = ledTo(t.id)
        out["tries"] = ["count": tries.count, "list": tries] as [String: Any]
        out["picture"] = true
        out["redrawn"] = NSNull()
        return out
    }

    /// The list, newest first, said from the pages. An older valley's has only
    /// what it had before any of this.
    static func inventions(older: Bool) -> [String: Any] {
        let newest = things.sorted { ($0.day, $0.hour) > ($1.day, $1.hour) }
        let list = newest.map { t -> [String: Any] in
            let how = t.outOf.map { "made at a \(label($0))" } ?? "\(t.placed ? "build" : "craft"): " + t.inputs.map { "\($0.1) \(label($0.0))" }.joined(separator: ", ")
            var entry: [String: Any] = [
                "id": t.id, "name": t.name, "kind": t.kind, "description": t.what, "inventor": name(t.who), "day": t.day, "placed": t.placed,
                "summary": how + (t.minutes.map { "; \($0) min" } ?? ""), "notes": t.notes, "rationale": t.reason,
            ]
            guard !older else { return entry }
            entry["who"] = t.who
            entry["by"] = name(t.who)
            entry["minute"] = t.day * 1440 + t.hour * 60 + t.minute
            entry["solves"] = t.solves
            entry["does"] = t.does.first ?? NSNull()
            entry["made"] = t.made.map { $0.0 + $0.1 } ?? NSNull()
            entry["standing"] = t.standing
            entry["carried"] = 0
            entry["first"] = t.changed.first { $0.kind == "first" }?.text ?? NSNull()
            entry["handedDown"] = false
            entry["ledTo"] = ledTo(t.id).count
            entry["picture"] = true
            return entry
        }
        guard !older else { return ["inventions": list] }
        let groups = problems.map { key, label, why -> [String: Any] in
            ["key": key, "label": label, "count": things.filter { $0.solves == key }.count, "why": why]
        }
        return ["count": list.count, "inventions": list, "problems": groups]
    }

    // MARK: Stills

    static func pictures(_ ids: [String], large: Bool) -> [[String: Any]] {
        ids.compactMap { id in
            // One large still is kept, of the page the pictures are taken on.
            let names = large ? ["wildmind-demo-\(id)-large", "wildmind-demo-\(id)"] : ["wildmind-demo-\(id)"]
            guard let data = names.lazy.compactMap({ Bundle.main.url(forResource: $0, withExtension: "png") }).compactMap({ try? Data(contentsOf: $0) }).first
            else { return nil }
            return ["id": id, "w": large ? 720 : 168, "h": large ? 540 : 126, "png": data.base64EncodedString()]
        }
    }

    // MARK: Stats

    static func stats(_ scene: Scene) -> [String: Any] {
        let young = scene == .next, last = generation - 1
        let day = young ? 2 : Self.day, days = young ? 2.4 : 404.6
        var lives = past.map { one -> [String: Any] in
            ["n": one.n, "days": one.days, "who": one.who, "name": name(one.who), "how": "died", "cause": one.cause, "words": one.words, "current": false]
        }
        let ended: [String: Any] = ["n": generation, "days": 404.6, "who": main, "name": "JKai", "how": "died", "cause": "cold", "words": "the cold", "current": false]
        let current: [String: Any] = ["n": young ? generation + 1 : generation, "days": days, "who": NSNull(), "name": NSNull(), "how": "died",
                                      "cause": NSNull(), "words": NSNull(), "current": true]
        // Until the next one begins, a life that has ended is still this one.
        lives += young ? [ended, current] : [current]
        let life: [String: Any] = [
            "id": "g\(young ? generation + 1 : generation)-7", "n": young ? generation + 1 : generation, "days": days,
            "state": scene == .died ? "between-lives" : "alive", "stopped": false, "bornAt": 1_795_000_000_000, "record": !young,
            "best": ["life": young ? generation : 6, "days": young ? 404.6 : 352.3], "place": young ? last + 2 : 1, "of": young ? last + 2 : last + 1,
        ]
        let cold = young ? 6 : 5
        return [
            "life": life,
            "now": ["season": "spring", "dayOfSeason": day % 10 + 1, "seasonDays": 10, "year": young ? 1 : 11, "weather": "cloudy", "temperature": 11, "night": false] as [String: Any],
            "people": [person(main, scene, day), person(companion, scene, day)],
            "trends": trends(day),
            "lives": lives,
            "causes": [["words": "the cold", "n": cold], ["words": "hunger", "n": 3]] as [[String: Any]],
            "inventions": ["count": young ? 0 : things.count, "newest": young ? NSNull() : newest] as [String: Any],
        ]
    }

    private static var newest: [String: Any] {
        let t = things[things.count - 1]
        return ["id": t.id, "name": t.name, "who": t.who, "by": name(t.who), "day": t.day, "minute": t.day * 1440 + t.hour * 60 + t.minute]
    }

    private static func store(_ key: String, _ label: String, _ unit: String, _ left: Double, _ band: String, held: Double, of: String,
                              _ recent: [Double]) -> [String: Any] {
        ["key": key, "label": label, "unit": unit, "left": left, "band": band, "flow": key == "water", "held": held, "of": of, "recent": recent]
    }

    private static func person(_ who: String, _ scene: Scene, _ day: Int) -> [String: Any] {
        let jkai = who == main, dead = scene == .died && jkai, young = scene == .next
        let values: [Int] = jkai ? [92, 64, 81, 58, 71, 77] : [96, 52, 66, 74, 63, 68]
        let vitals = zip(["health", "satiety", "hydration", "energy", "warmth", "morale"], ["Health", "Fed", "Watered", "Rested", "Warm", "Spirits"])
        var out: [String: Any] = [
            "id": who, "name": name(who), "alive": !dead,
            "died": dead ? ["how": "died", "day": day, "cause": "cold", "words": "the cold"] as [String: Any] : NSNull(),
            "doing": dead ? NSNull() : ["says": jkai ? "walking back to camp" : "weaving a second basket", "asleep": false] as [String: Any],
            "mood": dead ? NSNull() : jkai ? "pleased" : "warm",
            "goal": dead ? NSNull() : jkai ? "Carry the eggs back whole" : "Finish the second basket before dark",
            "vitals": dead ? [] : zip(vitals, values).map { ["key": $0.0, "label": $0.1, "value": $1] as [String: Any] },
            "thriving": dead ? NSNull() : jkai ? 72 : 69, "feels": dead ? NSNull() : jkai ? 13.2 : 16.8,
        ]
        out["stores"] = dead ? [] : jkai
            ? [store("food", "Food", "days", 3.8, "easy", held: 55, of: "portions of smoked fish", [2.1, 2.4, 1.9, 2.6, 3.0, 2.2, 1.8, 2.5, 2.9, 3.3, 3.1, 2.7, 3.4, 3.8]),
               store("water", "Water", "days", 1.6, "easy", held: 16, of: "litres", [1.5, 1.3, 1.6, 1.4, 1.2, 1.7, 1.5, 1.6, 1.3, 1.5, 1.4, 1.6, 1.5, 1.6]),
               store("fuel", "Firewood", "nights", 1.4, "mid", held: 9, of: "sticks", [4.1, 3.8, 3.2, 2.9, 3.4, 2.6, 2.2, 2.4, 1.9, 1.6, 2.0, 1.8, 1.2, 1.4])]
            : [store("food", "Food", "days", 6.2, "easy", held: 92, of: "portions of smoked fish", [3.0, 3.4, 3.9, 3.6, 4.2, 4.0, 4.6, 4.9, 4.4, 5.1, 5.6, 5.2, 5.9, 6.2]),
               store("water", "Water", "days", 1.1, "easy", held: 12, of: "litres", [1.1, 1.2, 1.0, 1.3, 1.1, 1.2, 1.0, 1.1, 1.2, 1.3, 1.0, 1.1, 1.2, 1.1]),
               store("fuel", "Firewood", "nights", 3.6, "easy", held: 24, of: "sticks", [2.2, 2.6, 2.4, 3.0, 2.8, 3.3, 3.1, 2.9, 3.4, 3.8, 3.2, 3.5, 3.3, 3.6])]
        let today: [(String, String, Int)] = jkai
            ? [("sleep", "Sleeping", 372), ("forage", "Foraging and gathering", 148), ("travel", "Travelling and exploring", 206), ("eat", "Eating", 34),
               ("water", "Drinking and fetching water", 26), ("fire", "Tending fire", 18), ("social", "Talking and sharing", 41), ("rest", "Resting", 22), ("idle", "Idle", 9)]
            : [("sleep", "Sleeping", 398), ("craft", "Making things", 187), ("build", "Building and repairing", 92), ("hunt", "Hunting and fishing", 64),
               ("eat", "Eating", 31), ("water", "Drinking and fetching water", 38), ("fire", "Tending fire", 44), ("social", "Talking and sharing", 41), ("forage", "Foraging and gathering", 35)]
        out["today"] = today.map { ["key": $0.0, "label": $0.1, "minutes": $0.2] as [String: Any] }
        let counts: [(String, String, String, Int, Int)] = [
            ("inventions", "Inventions that worked", "", things.filter { $0.who == main }.count, things.filter { $0.who == companion }.count),
            ("made", "Things made", "", 74, 88), ("built", "Structures finished", "", 21, 34), ("discoveries", "Discoveries", "", 17, 15),
            ("meals", "Food eaten", "portions", 4612, 4390), ("drinks", "Drinks", "", 921, 944), ("fish", "Fishing trips that caught", "", 61, 74),
            ("gathered", "Things gathered", "", 15_042, 14_310), ("firesLit", "Fires lit", "", 183, 209), ("taught", "Things taught", "", 9, 10),
            ("conversations", "Conversations started", "", 137, 112), ("dist", "Distance travelled", "tiles", 75_600, 61_250), ("explored", "Tiles explored", "tiles", 11_400, 9_820),
        ]
        out["totals"] = counts.map { key, label, unit, a, b -> [String: Any] in
            ["key": key, "label": label, "unit": unit, "n": young ? (jkai ? a : b) / 150 : jkai ? a : b]
        }
        return out
    }

    /// One reading a day: a level, a season's swing, and a little noise that
    /// is the same on every run.
    private static func reading(_ day: Double, _ level: Double, _ swing: Double, _ noise: Double, _ seed: Double) -> Double {
        let winter = -cos((day - 14) / 40 * 2 * Double.pi)
        return level + swing * winter + noise * (sin(day * 1.7 + seed) + sin(day * 0.61 + seed * 2.3)) / 2
    }

    private static func trends(_ today: Int) -> [String: Any] {
        let last = today - 1
        let points = min(60, last), step = Double(last) / Double(max(1, points))
        let life: [Double] = (0..<points).map { index -> Double in
            let middle: Double = Double(index) * step + step / 2 + 0.5
            return middle.rounded()
        }
        let first = max(1, last - 29)
        let recent = last >= first ? (first...last).map(Double.init) : []
        // key, label, unit, group, places, then level, swing and noise for each.
        let rows: [(String, String, String, String, Int, [Double], [Double])] = [
            ("qol", "Thriving", "out of 100", "body", 0, [66, 9, 8], [63, 8, 9]),
            ("health", "Health", "out of 100", "body", 0, [93, 5, 5], [95, 4, 4]),
            ("satiety", "Fed", "out of 100", "body", 0, [62, 13, 13], [64, 10, 11]),
            ("warmth", "Warm", "out of 100", "body", 0, [68, 17, 7], [66, 16, 8]),
            ("energy", "Rested", "out of 100", "body", 0, [67, 5, 9], [71, 4, 8]),
            ("morale", "Spirits", "out of 100", "body", 0, [70, 7, 9], [68, 6, 8]),
            ("food", "Food put by", "days", "stores", 1, [2.6, 1.3, 1.1], [3.9, 1.8, 1.4]),
            ("fuel", "Firewood put by", "nights", "stores", 1, [2.4, 1.1, 1.2], [2.9, 1.2, 1.1]),
            ("free", "Free time", "hours a day", "time", 1, [3.1, 0.7, 0.8], [2.8, 0.6, 0.7]),
            ("sleep", "Sleep", "hours a day", "time", 1, [8.8, -0.6, 0.6], [9.1, -0.7, 0.5]),
            ("foodWork", "Time on food", "hours a day", "time", 1, [3.1, -0.6, 0.7], [2.9, -0.7, 0.8]),
            ("fuelWork", "Time on firewood", "hours a day", "time", 1, [1.5, -0.7, 0.4], [1.4, -0.6, 0.4]),
            ("making", "Time making things", "hours a day", "making", 1, [1.6, 0.3, 0.9], [2.3, 0.3, 1.0]),
        ]
        func series(_ days: [Double], _ key: String, _ shape: [Double], _ seed: Double, _ places: Int) -> [Any] {
            days.map { day -> Any in
                // Nobody wrote down the woodpile on some days, as in the real one.
                if key == "fuel", Int(day * 7 + seed) % 5 == 0 { return NSNull() }
                let value = max(0, reading(day, shape[0], shape[1], shape[2], seed))
                let scale = places == 0 ? 1.0 : 10.0
                return ((key == "qol" || places == 0 ? min(100, value) : value) * scale).rounded() / scale
            }
        }
        var list = rows.enumerated().map { index, row -> [String: Any] in
            let seed = Double(index)
            return ["key": row.0, "label": row.1, "unit": row.2, "group": row.3, "places": row.4, "people": [
                ["id": main, "life": series(life, row.0, row.5, seed, row.4), "recent": series(recent, row.0, row.5, seed, row.4)],
                ["id": companion, "life": series(life, row.0, row.6, seed + 4, row.4), "recent": series(recent, row.0, row.6, seed + 4, row.4)],
            ] as [[String: Any]]]
        }
        func so(_ who: String, _ days: [Double]) -> [Int] { days.map { day in things.filter { $0.who == who && Double($0.day) <= day && today > 40 }.count } }
        list.append(["key": "inventions", "label": "Inventions so far", "unit": "", "group": "making", "places": 0, "people": [
            ["id": main, "life": so(main, life), "recent": so(main, recent)], ["id": companion, "life": so(companion, life), "recent": so(companion, recent)],
        ] as [[String: Any]]])
        return ["life": ["from": 1, "to": last, "days": life] as [String: Any], "recent": ["from": first, "to": last, "days": recent] as [String: Any], "list": list]
    }
}
