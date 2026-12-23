import Foundation

// What the two of them have invented, in words and in the parts of a drawing.
//
// The panel answers what they have made and what each thing is for: grouped by
// the problem it solves, in the order a life meets them. A page then explains
// one: what it does, why they wanted it, why it works, how it is made (its
// materials running into the line, the work, the thing, and what it does
// coming out), what it changed, how much it is used, and what it came from and
// led to. Every fact is the valley's; the rules for how it is said and what is
// put beside what are here.
//
// Foundation only and pure (`scripts/home-check.sh`), like `WildmindLine.swift`.
enum WildmindThings {
    typealias Run = LineSentence.Run

    // MARK: - The problems

    /// A problem as the app says it, by the valley's key for it.
    struct Need: Equatable, Identifiable {
        let key: String
        /// On a chip.
        let short: String
        /// After a comma: "Wren invented the set-line on day 630, to get food."
        let purpose: String
        let symbol: String

        var id: String { key }
    }

    static let needs: [Need] = [
        Need(key: "warmth", short: "Warmth", purpose: "to keep warm and dry", symbol: "flame.fill"),
        Need(key: "food", short: "Food", purpose: "to get food", symbol: "fish.fill"),
        Need(key: "cooking", short: "Cooking", purpose: "to cook and keep food", symbol: "frying.pan.fill"),
        Need(key: "water", short: "Water", purpose: "for water", symbol: "drop.fill"),
        Need(key: "sleep", short: "Sleep", purpose: "to sleep well", symbol: "bed.double.fill"),
        Need(key: "carrying", short: "Carrying", purpose: "to carry and store things", symbol: "basket.fill"),
        Need(key: "tools", short: "Tools", purpose: "for their work", symbol: "hammer.fill"),
        Need(key: "heat", short: "Firing", purpose: "to fire clay and metal", symbol: "thermometer.high"),
        Need(key: "materials", short: "Materials", purpose: "to build with", symbol: "square.stack.3d.up.fill"),
        Need(key: "travel", short: "Travel", purpose: "to get about", symbol: "sailboat.fill"),
        Need(key: "safety", short: "Safety", purpose: "to stay safe", symbol: "shield.fill"),
        Need(key: "comfort", short: "Comfort", purpose: "to live better", symbol: "sparkles"),
    ]

    static func need(_ key: String?) -> Need? { needs.first { $0.key == key } }

    /// One this build has not heard of still has a symbol.
    static func symbol(_ key: String?) -> String { need(key)?.symbol ?? "lightbulb.fill" }

    // MARK: - The panel

    struct Group: Equatable, Identifiable {
        let problem: WildmindProblem
        /// The ones they make most first.
        let used: [WildmindInventionEntry]
        /// Worked out and never made, newest first.
        let unmade: [WildmindInventionEntry]

        var id: String { problem.key }
        var all: [WildmindInventionEntry] { used + unmade }
    }

    /// The inventions under the problem each one solves. Empty from a valley
    /// that does not sort them. PURE.
    static func groups(_ reply: WildmindInventions) -> [Group] {
        guard !reply.problems.isEmpty else { return [] }
        let known = Set(reply.problems.map(\.key))
        let stray = reply.inventions.filter { !known.contains($0.solves ?? "") }
        let rest = stray.isEmpty ? [] : [WildmindProblem(key: "other", label: "Everything else", count: stray.count)]
        return (reply.problems + rest).compactMap { problem in
            let mine = problem.key == "other" ? stray : reply.inventions.filter { $0.solves == problem.key }
            guard !mine.isEmpty else { return nil }
            // Nobody counts what only comes out of something else: those sit
            // after everything that is known to have been made.
            let used = mine.enumerated().filter { $0.element.made != 0 }.sorted { a, b in
                let one = a.element.made ?? 0, two = b.element.made ?? 0
                if one != two { return one > two }
                if a.element.ledTo != b.element.ledTo { return a.element.ledTo > b.element.ledTo }
                return a.offset < b.offset
            }.map(\.element)
            return Group(problem: problem, used: used, unmade: mine.filter { $0.made == 0 })
        }
    }

    /// "JKai and Wren have invented 231 things this life, 3 of them today."
    /// What an earlier life handed down is on the page, and nobody in this one
    /// invented it. PURE.
    static func lead(_ reply: WildmindInventions) -> LineSentence {
        let given = reply.inventions.filter(\.handedDown).count, count = reply.count - given
        var names: [String] = []
        for name in reply.inventions.filter({ !$0.handedDown }).compactMap(\.inventor) where !names.contains(name) { names.append(name) }
        guard let newest = reply.inventions.first(where: { !$0.handedDown }) else {
            guard given > 0 else {
                return LineSentence(runs: [.init("Nothing has been invented yet.", .strong), .init(" The first idea is usually a tool.")])
            }
            let had = given == 1 ? "One thing was" : "\(HomeBriefing.grouped(given)) things were"
            return LineSentence(runs: [.init("Nothing new has been invented yet.", .strong), .init(" \(had) handed down from an earlier life.")])
        }
        // JKai first, as everywhere else.
        let who = names.isEmpty || names.count > 2 ? "They" : FamilyLine.listed(names.sorted { a, _ in a == "JKai" })
        let have = names.count == 1 ? "has" : "have"
        let things = count == 1 ? "one thing" : "\(HomeBriefing.grouped(count)) things"
        let today = reply.valley.map { valley in reply.inventions.filter { $0.day == valley.day && !$0.handedDown }.count } ?? 0
        var runs: [Run] = [.init("\(who) \(have) invented "), .init(things, .strong), .init(" this life")]
        if today > 0, count > 1 { runs.append(.init(", \(HomeBriefing.grouped(today)) of them today")) }
        runs += [.init(". The newest is "), .init(named(newest), .strong), .init(".")]
        return LineSentence(runs: runs)
    }

    /// The panel with one problem open: "They have invented 62 things to get
    /// food. Hunger has ended 3 of the 26 lives before this one." PURE.
    static func lead(_ group: Group) -> LineSentence {
        let n = group.all.count
        let things = n == 1 ? "one thing" : "\(HomeBriefing.grouped(n)) things"
        guard let need = need(group.problem.key) else {
            return LineSentence(runs: [.init(group.problem.label + ": "), .init(things, .strong), .init(".")])
        }
        let why = group.problem.why.map { " " + ($0.hasSuffix(".") ? $0 : $0 + ".") } ?? ""
        let given = group.all.filter(\.handedDown).count
        guard given > 0 else {
            return LineSentence(runs: [.init("They have invented "), .init(things, .strong), .init(" \(need.purpose).\(why)")])
        }
        let down = given == n ? "handed down from an earlier life" : "\(given == 1 ? "one" : HomeBriefing.grouped(given)) of them handed down"
        return LineSentence(runs: [.init("They have "), .init(things, .strong), .init(" \(need.purpose), \(down).\(why)")])
    }

    /// What it does; an older valley says only what it is.
    static func does(_ entry: WildmindInventionEntry) -> String? { entry.does ?? entry.description }

    /// "Wren, day 4,102. Made 18 times": who, when, and whether it caught on.
    static func credit(_ entry: WildmindInventionEntry) -> String {
        let who = entry.handedDown ? "Handed down" : [entry.inventor, entry.day.map { "day \(HomeBriefing.grouped($0))" }].compactMap { $0 }.joined(separator: ", ")
        let use = entry.made.map { times($0, placed: entry.placed) }
        let parts = [who, use ?? ""].filter { !$0.isEmpty }.map(\.uppercasedFirst)
        return parts.isEmpty ? "Invented here" : parts.joined(separator: ". ")
    }

    /// "made 18 times", "built once", "not made yet".
    static func times(_ n: Int, placed: Bool) -> String {
        let made = placed ? "built" : "made"
        switch n {
        case ..<1: return "not \(made) yet"
        case 1: return "\(made) once"
        case 2: return "\(made) twice"
        default: return "\(made) \(HomeBriefing.grouped(n)) times"
        }
    }

    /// Every word typed is somewhere in what is said of it. PURE.
    static func matches(_ entry: WildmindInventionEntry, _ typed: String) -> Bool {
        let words = typed.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let said = [entry.name, entry.does, entry.description, entry.inventor, entry.kind, entry.summary].compactMap { $0 }.joined(separator: " ").lowercased()
        return words.allSatisfy { said.contains($0) }
    }

    // MARK: - One of them, in a sentence

    /// "the many-hook set-line", but "smoked fish" and "seasoned firewood":
    /// food, and stuff nobody counts, go without the article.
    static func named(_ name: String, kind: String?) -> String {
        let last = name.lowercased().split { !$0.isLetter }.last.map(String.init) ?? ""
        return (kind == "food" || stuff.contains(last) ? "" : "the ") + name.midSentence
    }

    private static let stuff: Set<String> = ["firewood", "flour", "charcoal", "cloth", "leather", "clay", "resin", "pitch", "glue", "ash", "salt",
                                             "iron", "tin", "copper", "bronze", "steel", "glass", "wool", "oil", "wax", "soap", "paper"]

    static func named(_ entry: WildmindInventionEntry) -> String { named(entry.name, kind: entry.kind) }

    /// "Wren invented the many-hook set-line on day 630, to get food." PURE.
    static func lead(_ x: WildmindExplained) -> LineSentence {
        let name = Run(named(x.name, kind: x.kind), .strong)
        let purpose = need(x.need?.key).map { ", \($0.purpose)" } ?? ""
        let first = Run(name.text.uppercasedFirst, .strong)
        if x.handedDown { return LineSentence(runs: [first, .init(" was handed down from an earlier life\(purpose).")]) }
        let on = x.day.map { " on day \(HomeBriefing.grouped($0))" } ?? ""
        guard let by = x.by else { return LineSentence(runs: [first, .init(" was invented\(on)\(purpose).")]) }
        return LineSentence(runs: [.init("\(by) invented "), name, .init("\(on)\(purpose).")])
    }

    /// The page for one whose explanation the site or the valley cannot give:
    /// what the list said of it, in the same places.
    static func explained(_ entry: WildmindInventionEntry, problems: [WildmindProblem] = []) -> WildmindExplained {
        var x = WildmindExplained(id: entry.id, name: entry.name)
        x.by = entry.inventor
        x.day = entry.day
        x.kind = entry.kind
        x.placed = entry.placed
        x.handedDown = entry.handedDown
        x.need = entry.solves.flatMap { key in problems.first { $0.key == key } }.map { .init(key: $0.key, label: $0.label) }
        x.what = entry.description
        x.does = [entry.does].compactMap { $0 }
        x.how = .init(reason: entry.rationale, notes: entry.notes)
        x.use = entry.made.map { .init(made: $0, standing: entry.standing ?? 0, says: times($0, placed: entry.placed).uppercasedFirst + ".") }
        x.picture = entry.picture
        x.summary = entry.summary
        return x
    }

    // MARK: - The page about it

    /// What the page is made of, in the order it is read: what it is and why
    /// they wanted it, how it is made and what that does, why that works, and
    /// then what became of it.
    enum Part: String, CaseIterable {
        case what, why, made, works, changed, use, from, ledTo, tries

        var symbol: String {
            switch self {
            case .what: return "info"
            case .why: return "questionmark"
            case .made: return "hammer.fill"
            case .works: return "gearshape.fill"
            case .changed: return "arrow.up.right"
            case .use: return "hand.raised.fill"
            case .from: return "arrow.down.to.line"
            case .ledTo: return "arrow.triangle.branch"
            case .tries: return "xmark"
            }
        }
    }

    /// Only the parts there is something to say in. PURE.
    static func parts(_ x: WildmindExplained) -> [Part] {
        Part.allCases.filter { part in
            switch part {
            case .what: return x.what != nil || !x.figures.isEmpty
            case .why: return x.why.map { $0 != WildmindExplained.Why() } ?? false
            case .made: return x.recipe != nil || !x.does.isEmpty || x.summary != nil
            case .works: return x.how.map { $0 != WildmindExplained.How() } ?? false
            case .changed: return !x.changed.isEmpty
            case .use: return x.use?.says != nil
            case .from: return !x.from.isEmpty
            case .ledTo: return !x.ledTo.isEmpty
            case .tries: return tries(x.tries) != nil
            }
        }
    }

    static func title(_ part: Part, _ x: WildmindExplained) -> String {
        switch part {
        case .what: return "What it is"
        case .why: return "Why \(x.by ?? "they") wanted it"
        case .made: return x.recipe == nil && x.summary == nil ? "What it does" : "How it is made"
        case .works: return "Why it works"
        case .changed: return "What it changed"
        case .use: return x.placed ? "How often it is built" : "How much it is used"
        case .from: return "What it came from"
        case .ledTo: return "What it led to"
        case .tries: return tries(x.tries) ?? ""
        }
    }

    static func detail(_ part: Part, _ x: WildmindExplained) -> String? {
        switch part {
        case .why: return x.season.map { "It was \($0)" }
        case .made: return x.recipe?.takes.map { "\($0.uppercasedFirst) of work" }
        default: return nil
        }
    }

    // MARK: - Why they wanted it

    /// Hours a day on one line of work, the week before.
    struct Hour: Equatable, Identifiable {
        let id: String
        let label: String
        let figure: String
        let share: Double
        /// The work this one is for.
        let lit: Bool
    }

    static func week(_ spent: WildmindExplained.Spent?) -> [Hour] {
        guard let spent else { return [] }
        let all: [(id: String, label: String, hours: Double?)] = [
            ("food", "Food", spent.food), ("water", "Water", spent.water), ("fuel", "Firewood", spent.fuel), ("materials", "Materials", spent.materials),
        ]
        let most = all.compactMap(\.hours).max() ?? 0
        guard most > 0 else { return [] }
        return all.compactMap { one in
            one.hours.map { Hour(id: one.id, label: one.label, figure: HomeBriefing.hours($0), share: max(0, $0) / most, lit: one.id == spent.line) }
        }
    }

    // MARK: - How it is made

    /// What a material is, for its colour and its symbol.
    enum Family: String, CaseIterable {
        case plant, wood, stone, clay, sticky, animal, water, food, fuel, metal
        /// They invented this one too.
        case made

        var symbol: String {
            switch self {
            case .plant: return "leaf.fill"
            case .wood: return "tree.fill"
            case .stone: return "mountain.2.fill"
            case .clay: return "cube.fill"
            case .sticky: return "drop.fill"
            case .animal: return "pawprint.fill"
            case .water: return "drop.fill"
            case .food: return "fork.knife"
            case .fuel: return "flame.fill"
            case .metal: return "hexagon.fill"
            case .made: return "lightbulb.fill"
            }
        }
    }

    /// By the words in its name: "Animal hide" is an animal's, "Wood ash" is
    /// from a fire. PURE.
    static func family(_ name: String, kind: String?, invented: Bool) -> Family {
        if invented { return .made }
        let words = Set(name.lowercased().split { !$0.isLetter }.map(String.init))
        func has(_ any: String...) -> Bool { any.contains { words.contains($0) } }
        // Fat is an animal's and is used as a glue; raw meat is food.
        if has("resin", "beeswax", "wax", "honey", "fat", "pitch", "tar") { return .sticky }
        if has("charcoal", "coal", "ash", "peat") { return .fuel }
        if has("water", "ice", "snow") { return .water }
        if kind == "food" || has("grain", "berries", "berry", "hazelnuts", "nuts", "greens", "roots", "meat", "fish", "eggs", "milk", "mushrooms") { return .food }
        if has("hide", "pelt", "fur", "bone", "sinew", "wool", "feathers", "feather", "horn", "antler", "leather") { return .animal }
        if has("clay", "mud", "sand") { return .clay }
        if has("iron", "tin", "copper", "bronze", "lead", "silver", "gold", "ore") { return .metal }
        if has("stone", "flint", "obsidian", "rock", "salt", "limestone", "chalk") { return .stone }
        if has("log", "logs", "stick", "sticks", "wood", "bark", "plank", "planks", "bamboo") { return .wood }
        return .plant
    }

    struct Material: Equatable, Identifiable {
        let id: String
        let name: String
        /// "4", at the end of its row.
        let amount: String
        let family: Family

        /// One of theirs has a page of its own.
        var link: String? { family == .made ? id : nil }
    }

    static func materials(_ recipe: WildmindExplained.Recipe?) -> [Material] {
        (recipe?.inputs ?? []).map {
            Material(id: $0.id, name: $0.name, amount: WildmindLine.number($0.qty), family: family($0.name, kind: $0.kind, invented: $0.invented))
        }
    }

    struct Step: Equatable, Identifiable {
        let id: Int
        let text: String
        let symbol: String
        /// The invention it is made at, or built onto.
        var thing: WildmindExplained.Thing? = nil
    }

    /// The work, a step at a time. Gathering is not one of them where the
    /// materials are drawn: they are the first of it. PURE.
    static func steps(_ recipe: WildmindExplained.Recipe?) -> [Step] {
        guard let recipe else { return [] }
        let drawn = !recipe.inputs.isEmpty
        return recipe.steps.filter { !(drawn && $0.hasPrefix("Gather ")) }.enumerated().map { index, text in
            if text.hasPrefix("Have to hand") { return Step(id: index, text: text, symbol: "wrench.and.screwdriver.fill") }
            if text.hasPrefix("Work beside a lit fire") || text.hasPrefix("Hold it in a fire") { return Step(id: index, text: text, symbol: "flame.fill") }
            if text.hasPrefix("Start from") { return Step(id: index, text: text, symbol: "square.stack.3d.up.fill", thing: recipe.onto) }
            if text.hasPrefix("Work at") || text.hasPrefix("It comes out of") { return Step(id: index, text: text, symbol: "arrow.down.to.line", thing: recipe.station) }
            if text.hasPrefix("Mark out") { return Step(id: index, text: text, symbol: "mappin") }
            return Step(id: index, text: text, symbol: text.hasPrefix("Build for") || text.hasPrefix("Work for") ? "hammer.fill" : "circle.fill")
        }
    }

    /// Under the thing itself, where one making gives more than one and no step
    /// has said so.
    static func yields(_ recipe: WildmindExplained.Recipe?) -> String? {
        guard let recipe, let makes = recipe.makes, makes > 1, !recipe.steps.contains(where: { $0.contains("That makes") }) else { return nil }
        return "\(WildmindLine.number(makes)) at a time"
    }

    // MARK: - What it changed

    struct Bar: Equatable {
        let label: String
        let figure: String
        let share: Double
    }

    struct Change: Equatable, Identifiable {
        let id: Int
        let text: String
        /// Why not to lean on it; nil for one that was measured.
        let doubt: String?
        /// Before it, and with it; or none.
        let bars: [Bar]
    }

    static func changes(_ list: [WildmindExplained.Change]) -> [Change] {
        list.enumerated().map { index, one in
            let doubt: String? = one.sure ? nil : one.kind == "reckoned" ? "An estimate" : one.kind == "around" ? "Could be chance" : "Not certain"
            var bars: [Bar] = []
            if let before = one.before, let after = one.after {
                // A share of a hundred has a whole to be a share of; anything
                // else is drawn against the larger of the two.
                let whole = one.unit == "%" ? 100 : max(before, after, 0.0001)
                bars = [Bar(label: "Before", figure: figure(before, one.unit), share: min(1, max(0, before / whole))),
                        Bar(label: "With it", figure: figure(after, one.unit), share: min(1, max(0, after / whole)))]
            }
            return Change(id: index, text: one.text, doubt: doubt, bars: bars)
        }
    }

    /// "35%", "1,276°C", "1.4 times", "45m".
    static func figure(_ value: Double, _ unit: String?) -> String {
        let shown = WildmindLine.number(value)
        switch unit {
        case "%"?: return shown + "%"
        case "\u{00B0}C"?: return shown + "\u{00B0}C"
        case "hours a day"?: return HomeBriefing.hours(value)
        // How fast they gather or travel, against bare hands or walking.
        case "times"?: return shown == "1" ? "no faster" : "\(shown) times"
        case let unit?: return "\(shown) \(unit)"
        case nil: return shown
        }
    }

    // MARK: - How much it is used

    struct Share: Equatable, Identifiable {
        let id: String
        let name: String
        let n: Int
        let share: Double
    }

    /// Whose hands made them, when it was both. PURE.
    static func split(_ use: WildmindExplained.Use?) -> [Share] {
        let by = (use?.by ?? []).filter { $0.n > 0 }
        let all = by.reduce(0) { $0 + $1.n }
        guard by.count > 1, all > 0 else { return [] }
        return by.map { Share(id: $0.who ?? $0.name, name: $0.name, n: $0.n, share: Double($0.n) / Double(all)) }
    }

    // MARK: - Where it came from, and what it led to

    struct Relative: Equatable, Identifiable {
        let id: String
        let name: String
        /// "Goes into it", "Built onto it".
        let how: String
        /// "Wren, day 298".
        let credit: String?
        /// Something they were born knowing has no page.
        let invented: Bool
    }

    /// Oldest first, as they were made. PURE.
    static func from(_ x: WildmindExplained) -> [Relative] {
        relatives(x.from) { how in
            switch how {
            case "part": return "Goes into it"
            case "onto": return "It is built onto this"
            case "at": return "It is made at this"
            case "better": return "It improves on this"
            case "fired": return "What it is before the fire"
            case "output": return "It comes out of this"
            default: return "It came from this"
            }
        }
    }

    static func ledTo(_ x: WildmindExplained) -> [Relative] {
        relatives(x.ledTo) { how in
            switch how {
            case "part": return "Has one in it"
            case "onto": return "Built onto it"
            case "at": return "Made at it"
            case "better": return "Improves on it"
            case "fired": return "What it is after the fire"
            case "output": return "Comes out of it"
            default: return "Came from it"
            }
        }
    }

    private static func relatives(_ list: [WildmindExplained.Kin], _ says: (String) -> String) -> [Relative] {
        list.enumerated().sorted { a, b in (a.element.day ?? -1, a.offset) < (b.element.day ?? -1, b.offset) }.map { _, kin in
            let credit = [kin.by, kin.day.map { "day \(HomeBriefing.grouped($0))" }].compactMap { $0 }.joined(separator: ", ")
            return Relative(id: kin.id, name: kin.name, how: says(kin.how), credit: credit.isEmpty ? nil : credit, invented: kin.invented)
        }
    }

    /// "It led to 20 more." What is behind the ones that are shown.
    static func more(_ shown: Int, of all: Int) -> String? {
        all > shown ? "\(HomeBriefing.grouped(all - shown)) more" : nil
    }

    // MARK: - The tries before it

    static func tries(_ tries: WildmindExplained.Tries?) -> String? {
        guard let n = tries?.count, n > 0 else { return nil }
        return n == 1 ? "One try before it" : "\(HomeBriefing.grouped(n)) tries before it"
    }

    // MARK: - Where a page cannot be had

    static let gone = "This valley has nothing by that name now. It may have been made in an earlier life."
}
