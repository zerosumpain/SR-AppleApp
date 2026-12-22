import Foundation

// MARK: - One invention, explained, as the site sends it
//
//   GET api/native/wildmind/invention?id=<id>
//   GET api/native/wildmind/pictures?ids=<id,id…>&size=small|large
//
// What it is, the need it answered, how it works, what it is made from and
// the steps, what it changed in the valley's own figures, how much it has been
// used, what it came from and what it led to. Every word is the valley's:
// what it does not know is null here and left off the page.
//
// Foundation only, like `WildmindDigest.swift`.

struct WildmindExplained: Sendable, Equatable {
    var id: String
    var name: String
    /// main, companion, or nil for one handed down.
    var who: String? = nil
    var by: String? = nil
    var day: Int? = nil
    /// "Day 40, 10:00".
    var when: String? = nil
    var season: String? = nil
    var kind: String? = nil
    /// It stands somewhere, so it is built rather than made.
    var placed = false
    /// Known from an earlier life.
    var handedDown = false
    var need: Need? = nil
    /// Its maker's description.
    var what: String? = nil
    var does: [String] = []
    var figures: [Figure] = []
    var why: Why? = nil
    var how: How? = nil
    var recipe: Recipe? = nil
    var changed: [Change] = []
    var use: Use? = nil
    var from: [Kin] = []
    var ledTo: [Kin] = []
    var tries: Tries? = nil
    /// The valley can draw it.
    var picture = false
    /// Its recipe in one line, from the list: only where there is no
    /// explanation to be had (`WildmindThings.explained`), never decoded.
    var summary: String? = nil

    /// The problem it answers.
    struct Need: Sendable, Equatable {
        var key: String
        var label: String
    }

    struct Figure: Sendable, Equatable {
        var label: String
        var value: String
    }

    struct Why: Sendable, Equatable {
        /// In its maker's own words, from their notebook.
        var problem: String? = nil
        /// The idea, as it was thought.
        var idea: String? = nil
        /// What the work took them the week before.
        var then: String? = nil
        /// Why the problem matters, from the line's own records.
        var matters: String? = nil
        var spent: Spent? = nil
    }

    /// The week before it: hours a day on each line of work.
    struct Spent: Sendable, Equatable {
        /// The line this one is for: food, water, fuel, materials.
        var line: String
        var food: Double? = nil
        var water: Double? = nil
        var fuel: Double? = nil
        var materials: Double? = nil
    }

    struct How: Sendable, Equatable {
        /// Why it should work, as they worked it out.
        var reason: String? = nil
        var using: [String] = []
        /// The referee's.
        var notes: [String] = []
        var limits: [String] = []
    }

    struct Recipe: Sendable, Equatable {
        var inputs: [Input] = []
        var tools: [String] = []
        /// °C the fire beside it has to reach.
        var heat: Double? = nil
        var station: Thing? = nil
        var onto: Thing? = nil
        /// "1 hour".
        var takes: String? = nil
        var makes: Double? = nil
        var steps: [String] = []
    }

    struct Input: Sendable, Equatable {
        var id: String
        var name: String
        var invented = false
        var kind: String? = nil
        var qty: Double
    }

    /// Something a recipe is made at or on.
    struct Thing: Sendable, Equatable {
        var id: String
        var name: String
        var invented = false
    }

    struct Change: Sendable, Equatable {
        /// cut, measured, upgrade, best, first, reckoned, around.
        var kind: String
        /// Not when it is an estimate, or could be chance.
        var sure = true
        var text: String
        var before: Double? = nil
        var after: Double? = nil
        /// "hours a day", "%", "°C".
        var unit: String? = nil
    }

    struct Use: Sendable, Equatable {
        /// Nil for what only comes out of something else: nobody counts those.
        var made: Int? = nil
        var by: [Maker] = []
        var standing = 0
        /// The whole of it in words.
        var says: String? = nil
    }

    struct Maker: Sendable, Equatable {
        var who: String?
        var name: String
        var n: Int
    }

    /// Another invention it came from, or led to.
    struct Kin: Sendable, Equatable, Identifiable {
        var id: String
        var name: String
        /// part, onto, at, better, fired, output.
        var how: String
        var invented = true
        var by: String? = nil
        var day: Int? = nil
    }

    struct Tries: Sendable, Equatable {
        var count: Int
        var list: [Try]
    }

    struct Try: Sendable, Equatable {
        var day: Int?
        var what: String
        /// What went wrong.
        var verdict: String?
    }
}

/// `GET api/native/wildmind/invention`.
struct WildmindExplainedReply: Decodable, Sendable, Equatable {
    var offline: Bool
    var valley: WildmindValley?
    var invention: WildmindExplained?

    private enum CodingKeys: String, CodingKey { case state, valley, invention }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        valley = try? c.decodeIfPresent(WildmindValley.self, forKey: .valley)
        invention = try? c.decodeIfPresent(WildmindExplained.self, forKey: .invention)
        // An answer with no invention in it is no answer.
        offline = WildmindLane.isOffline(c.wmString(.state)) || invention == nil
    }
}

/// `GET api/native/wildmind/pictures`: stills on a clear ground.
struct WildmindPictures: Decodable, Sendable, Equatable {
    var offline: Bool
    var valley: WildmindValley?
    var pictures: [Picture]

    struct Picture: Decodable, Sendable, Equatable {
        var id: String
        /// A PNG, base64.
        var png: String

        private enum CodingKeys: String, CodingKey { case id, png }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            guard let id = c.wmText(.id), let png = c.wmText(.png) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no picture"))
            }
            self.id = id
            self.png = png
        }
    }

    private enum CodingKeys: String, CodingKey { case state, valley, pictures }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        offline = WildmindLane.isOffline(c.wmString(.state))
        valley = try? c.decodeIfPresent(WildmindValley.self, forKey: .valley)
        pictures = c.wmList(.pictures)
    }
}

// MARK: - Reading it

private func missing(_ decoder: Decoder, _ what: String) -> DecodingError {
    .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no \(what)"))
}

extension WildmindExplained: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, name, who, by, day, when, season, kind, placed, handedDown, solves, what, does, figures, why, how, recipe
        case changed, use, from, ledTo, tries, picture
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id), let name = c.wmText(.name) else { throw missing(decoder, "id or name") }
        self.id = id
        self.name = name
        who = c.wmText(.who)
        by = c.wmText(.by)
        day = c.wmInt(.day)
        when = c.wmLabel(.when)
        season = c.wmText(.season)
        kind = c.wmText(.kind)
        placed = c.wmBool(.placed) ?? false
        handedDown = c.wmBool(.handedDown) ?? false
        need = try? c.decodeIfPresent(Need.self, forKey: .solves)
        what = c.wmText(.what)
        does = (c.wmList(.does) as [String]).filter { !$0.isEmpty }
        figures = c.wmList(.figures)
        why = try? c.decodeIfPresent(Why.self, forKey: .why)
        how = try? c.decodeIfPresent(How.self, forKey: .how)
        recipe = try? c.decodeIfPresent(Recipe.self, forKey: .recipe)
        changed = c.wmList(.changed)
        use = try? c.decodeIfPresent(Use.self, forKey: .use)
        from = c.wmList(.from)
        ledTo = c.wmList(.ledTo)
        tries = try? c.decodeIfPresent(Tries.self, forKey: .tries)
        picture = c.wmBool(.picture) ?? false
    }
}

extension WildmindExplained.Need: Decodable {
    private enum CodingKeys: String, CodingKey { case key, label }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let key = c.wmText(.key) else { throw missing(decoder, "problem") }
        self.key = key
        label = c.wmText(.label) ?? key.uppercasedFirst
    }
}

extension WildmindExplained.Figure: Decodable {
    private enum CodingKeys: String, CodingKey { case label, value }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let label = c.wmText(.label), let value = c.wmText(.value) else { throw missing(decoder, "figure") }
        self.label = label
        self.value = value
    }
}

extension WildmindExplained.Why: Decodable {
    private enum CodingKeys: String, CodingKey { case problem, idea, then, matters, spent }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        problem = c.wmText(.problem)
        idea = c.wmText(.idea)
        then = c.wmText(.then)
        matters = c.wmText(.matters)
        spent = try? c.decodeIfPresent(WildmindExplained.Spent.self, forKey: .spent)
    }
}

extension WildmindExplained.Spent: Decodable {
    private enum CodingKeys: String, CodingKey { case line, hours }
    private enum HourKeys: String, CodingKey { case food, water, fuel, materials }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let line = c.wmText(.line) else { throw missing(decoder, "line") }
        self.line = line
        let hours = try c.nestedContainer(keyedBy: HourKeys.self, forKey: .hours)
        food = hours.wmNumber(.food)
        water = hours.wmNumber(.water)
        fuel = hours.wmNumber(.fuel)
        materials = hours.wmNumber(.materials)
    }
}

extension WildmindExplained.How: Decodable {
    private enum CodingKeys: String, CodingKey { case reason, using, notes, limits }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reason = c.wmText(.reason)
        using = (c.wmList(.using) as [String]).filter { !$0.isEmpty }
        notes = (c.wmList(.notes) as [String]).filter { !$0.isEmpty }
        limits = (c.wmList(.limits) as [String]).filter { !$0.isEmpty }
    }
}

extension WildmindExplained.Recipe: Decodable {
    private enum CodingKeys: String, CodingKey { case inputs, tools, heat, station, onto, takes, makes, steps }

    private struct Tool: Decodable {
        let says: String

        private enum CodingKeys: String, CodingKey { case says }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            guard let says = c.wmText(.says) else { throw missing(decoder, "tool") }
            self.says = says
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        inputs = c.wmList(.inputs)
        tools = (c.wmList(.tools) as [Tool]).map(\.says)
        heat = c.wmNumber(.heat)
        station = try? c.decodeIfPresent(WildmindExplained.Thing.self, forKey: .station)
        onto = try? c.decodeIfPresent(WildmindExplained.Thing.self, forKey: .onto)
        takes = c.wmText(.takes)
        makes = c.wmNumber(.makes)
        steps = (c.wmList(.steps) as [String]).filter { !$0.isEmpty }
    }
}

extension WildmindExplained.Input: Decodable {
    private enum CodingKeys: String, CodingKey { case id, name, invented, kind, qty }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id), let name = c.wmText(.name) else { throw missing(decoder, "material") }
        self.id = id
        self.name = name
        invented = c.wmBool(.invented) ?? false
        kind = c.wmText(.kind)
        qty = c.wmNumber(.qty) ?? 1
    }
}

extension WildmindExplained.Thing: Decodable {
    private enum CodingKeys: String, CodingKey { case id, name, invented }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id), let name = c.wmText(.name) else { throw missing(decoder, "thing") }
        self.id = id
        self.name = name
        invented = c.wmBool(.invented) ?? false
    }
}

extension WildmindExplained.Change: Decodable {
    private enum CodingKeys: String, CodingKey { case kind, sure, text, before, after, unit }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let text = c.wmText(.text) else { throw missing(decoder, "words") }
        self.text = text
        kind = c.wmText(.kind) ?? ""
        // Anything it does not say it is sure of is not said to be.
        sure = c.wmBool(.sure) ?? false
        before = c.wmNumber(.before)
        after = c.wmNumber(.after)
        unit = c.wmText(.unit)
    }
}

extension WildmindExplained.Use: Decodable {
    private enum CodingKeys: String, CodingKey { case made, by, standing, says }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        made = c.wmInt(.made)
        by = c.wmList(.by)
        standing = c.wmInt(.standing) ?? 0
        says = c.wmText(.says)
    }
}

extension WildmindExplained.Maker: Decodable {
    private enum CodingKeys: String, CodingKey { case who, name, n }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let name = c.wmText(.name), let n = c.wmInt(.n) else { throw missing(decoder, "maker") }
        who = c.wmText(.who)
        self.name = name
        self.n = n
    }
}

extension WildmindExplained.Kin: Decodable {
    private enum CodingKeys: String, CodingKey { case id, name, how, invented, by, day }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = c.wmText(.id), let name = c.wmText(.name) else { throw missing(decoder, "thing") }
        self.id = id
        self.name = name
        how = c.wmString(.how) ?? ""
        invented = c.wmBool(.invented) ?? true
        by = c.wmText(.by)
        day = c.wmInt(.day)
    }
}

extension WildmindExplained.Tries: Decodable {
    private enum CodingKeys: String, CodingKey { case count, list }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        list = c.wmList(.list)
        count = max(c.wmInt(.count) ?? 0, list.count)
    }
}

extension WildmindExplained.Try: Decodable {
    private enum CodingKeys: String, CodingKey { case day, what, verdict }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let what = c.wmText(.what) else { throw missing(decoder, "try") }
        day = c.wmInt(.day)
        self.what = what
        verdict = c.wmText(.verdict)
    }
}
