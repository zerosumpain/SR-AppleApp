import Foundation

/// Stick Together's levels, drawn as text.
///
/// Every level is sixteen tiles wide, so the whole of it fits a phone held
/// upright and everybody sees the same picture. One character is one tile:
///
///     .  air                      #  solid
///     ~  goo: touch it and you go back to your last checkpoint
///     S  where players start (they line up to the right of it)
///     C  a checkpoint             K  the key
///     D  the door's bottom-left corner; the door is two tiles square
///     a b c d   a pressure plate on the floor of that tile
///     A B C* E  a gate, solid until its plate is down (channels a b c d;
///               the third is written G, since C is a checkpoint)
///     1 2 3 4   a bridge, solid only while plate a b c d is down
///     x y z     a helping step, solid with up to 2 / 3 / 4 players
///     P Q       a block to push   L M  a lift, at the start of its travel
///
/// Two tiles with the same plate letter work the same gate, together or on
/// their own. A `latched` plate stays down once pressed.
struct StickTogetherLevel: Equatable {
    /// How many players something needs, whatever the size of the team.
    enum Need: Equatable {
        /// This many, or everybody if the team is smaller.
        case some(Int)
        case everyone

        func of(_ team: Int) -> Int {
            switch self {
            case .some(let count): return max(1, min(count, team))
            case .everyone: return max(1, team)
            }
        }
    }

    enum Drive: Equatable {
        /// Back and forth for ever.
        case ferry
        /// Sets off with this many aboard, and goes home when empty.
        case load(Need)
    }

    /// A box in world units.
    struct Box: Equatable {
        var x: Int
        var y: Int
        var w: Int
        var h: Int
        var right: Int { x + w }
        var bottom: Int { y + h }
        var midX: Int { x + w / 2 }
        var midY: Int { y + h / 2 }

        func overlaps(_ other: Box) -> Bool {
            x < other.right && other.x < right && y < other.bottom && other.y < bottom
        }

        func grown(_ by: Int) -> Box { Box(x: x - by, y: y - by, w: w + by * 2, h: h + by * 2) }
    }

    struct Plate: Equatable {
        let channel: Int
        let box: Box
    }

    struct BlockSpec: Equatable {
        let home: Box
        let need: Need
    }

    struct LiftSpec: Equatable {
        /// Where it starts. A lift is a thin plank: only its top is solid.
        let home: Box
        /// How far it goes, in units; one of the two is nought.
        let dx: Int
        let dy: Int
        let drive: Drive
        var travel: Int { abs(dx) + abs(dy) }
    }

    enum Tile: Equatable {
        case air, wall, goo
        case gate(Int)
        case bridge(Int)
        /// Solid while the team is at most this many.
        case step(Int)
    }

    /// World units in a tile.
    static let tile = 1000
    static let columns = 16
    static let plank = 300

    let name: String
    /// One line: the level's idea.
    let hint: String
    /// How far apart two tied players' middles may be, or nil when nobody is tied.
    let rope: Int?
    let rows: Int
    let tiles: [Tile]
    let start: Box
    let checkpoints: [Box]
    let key: Box?
    let door: Box
    let plates: [Plate]
    let plateNeeds: [Int: Need]
    /// Channels that stay down once pressed.
    let latched: Set<Int>
    let blocks: [BlockSpec]
    let lifts: [LiftSpec]
    let map: [String]

    func tile(_ column: Int, _ row: Int) -> Tile {
        if column < 0 || column >= Self.columns { return .wall }
        if row < 0 || row >= rows { return .air }
        return tiles[row * Self.columns + column]
    }

    // MARK: - Reading a map

    private static let plateLetters: [Character: Int] = ["a": 0, "b": 1, "c": 2, "d": 3]
    private static let gateLetters: [Character: Int] = ["A": 0, "B": 1, "G": 2, "E": 3]
    private static let bridgeLetters: [Character: Int] = ["1": 0, "2": 1, "3": 2, "4": 3]
    private static let stepLetters: [Character: Int] = ["x": 2, "y": 3, "z": 4]
    private static let blockLetters: [Character] = ["P", "Q"]
    private static let liftLetters: [Character] = ["L", "M"]
    private static let others: Set<Character> = [".", "#", "~", "S", "C", "K", "D"]

    struct Lift {
        let dx: Int
        let dy: Int
        let drive: Drive
    }

    init(_ name: String, hint: String, rope: Int? = nil, latched: String = "",
         plates needs: [Character: Need] = [:], blocks blockNeeds: [Character: Need] = [:],
         lifts liftPlans: [Character: Lift] = [:], map text: String) {
        self.name = name
        self.hint = hint
        self.rope = rope
        let unit = Self.tile
        let lines = text.split(separator: "\n").map { String($0) }
        map = lines
        rows = lines.count
        var tiles: [Tile] = []
        var places: [Character: [(column: Int, row: Int)]] = [:]
        for (row, line) in lines.enumerated() {
            let characters = Array(line)
            for column in 0..<Self.columns {
                let c: Character = column < characters.count ? characters[column] : "."
                places[c, default: []].append((column, row))
                if c == "#" { tiles.append(.wall)
                } else if c == "~" { tiles.append(.goo)
                } else if let channel = Self.gateLetters[c] { tiles.append(.gate(channel))
                } else if let channel = Self.bridgeLetters[c] { tiles.append(.bridge(channel))
                } else if let most = Self.stepLetters[c] { tiles.append(.step(most))
                } else { tiles.append(.air) }
            }
        }
        self.tiles = tiles

        func box(_ letter: Character) -> Box? {
            guard let all = places[letter], !all.isEmpty else { return nil }
            let left = all.map(\.column).min() ?? 0
            let right = all.map(\.column).max() ?? 0
            let top = all.map(\.row).min() ?? 0
            let bottom = all.map(\.row).max() ?? 0
            return Box(x: left * unit, y: top * unit, w: (right - left + 1) * unit, h: (bottom - top + 1) * unit)
        }

        start = box("S") ?? Box(x: 0, y: 0, w: unit, h: unit)
        checkpoints = (places["C"] ?? []).map { Box(x: $0.column * unit, y: $0.row * unit, w: unit, h: unit) }
        key = box("K")
        let corner = box("D") ?? Box(x: 0, y: unit, w: unit, h: unit)
        door = Box(x: corner.x, y: corner.y - unit, w: unit * 2, h: unit * 2)
        var plates: [Plate] = []
        for (letter, channel) in Self.plateLetters.sorted(by: { $0.value < $1.value }) {
            for spot in places[letter] ?? [] {
                let box = Box(x: spot.column * unit, y: spot.row * unit, w: unit, h: unit)
                // Neighbouring tiles of one letter are one long plate.
                if let last = plates.last, last.channel == channel, last.box.y == box.y, last.box.right == box.x {
                    plates[plates.count - 1] = Plate(channel: channel, box: Box(x: last.box.x, y: box.y, w: last.box.w + unit, h: unit))
                } else {
                    plates.append(Plate(channel: channel, box: box))
                }
            }
        }
        self.plates = plates
        var plateNeeds: [Int: Need] = [:]
        for (letter, need) in needs {
            if let channel = Self.plateLetters[letter] { plateNeeds[channel] = need }
        }
        self.plateNeeds = plateNeeds
        self.latched = Set(latched.compactMap { Self.plateLetters[$0] })
        blocks = Self.blockLetters.compactMap { letter in
            box(letter).map { BlockSpec(home: $0, need: blockNeeds[letter] ?? .some(1)) }
        }
        lifts = Self.liftLetters.compactMap { letter in
            guard let home = box(letter), let plan = liftPlans[letter] else { return nil }
            return LiftSpec(home: Box(x: home.x, y: home.y, w: home.w, h: Self.plank),
                            dx: plan.dx * unit, dy: plan.dy * unit, drive: plan.drive)
        }
    }

    // MARK: - Checking a map

    /// What is wrong with the level as drawn, as sentences; empty when nothing is.
    var problems: [String] {
        var out: [String] = []
        let unit = Self.tile
        var known = Self.others
        for table in [Self.plateLetters, Self.gateLetters, Self.bridgeLetters, Self.stepLetters] { known.formUnion(table.keys) }
        known.formUnion(Self.blockLetters)
        known.formUnion(Self.liftLetters)
        var counts: [Character: Int] = [:]
        for (row, line) in map.enumerated() {
            if line.count != Self.columns { out.append("row \(row) is \(line.count) wide") }
            for c in line {
                counts[c, default: 0] += 1
                if !known.contains(c) { out.append("row \(row) has an unknown '\(c)'") }
            }
        }
        if rows < 8 || rows > 16 { out.append("\(rows) rows is outside 8 to 16") }
        if name.isEmpty || hint.isEmpty { out.append("it needs a name and a hint") }
        if counts["S"] != 1 { out.append("it needs one S") }
        if counts["D"] != 1 { out.append("it needs one D") }
        if (counts["K"] ?? 0) > 1 { out.append("it has more than one K") }
        // Room for five in a row to start, with a floor under each.
        for seat in 0..<OfflineRoom.capacity {
            let spot = StickTogetherWorld.startBox(seat, in: self)
            if hitsAnything(spot) { out.append("start \(seat + 1) is inside something") }
            if !hasFloor(under: spot) { out.append("start \(seat + 1) has no floor") }
            if plates.contains(where: { $0.box.overlaps(spot) }) { out.append("start \(seat + 1) is on a plate") }
        }
        for spot in checkpoints where !hasFloor(under: spot) { out.append("a checkpoint has no floor") }
        if hitsAnything(door) { out.append("the door is inside something") }
        if !hasFloor(under: door) { out.append("the door has no floor") }
        if door.right > Self.columns * unit { out.append("the door is off the edge") }
        for plate in plates where !hasFloor(under: plate.box) { out.append("a plate has no floor") }
        for channel in 0..<4 {
            let used = plates.contains { $0.channel == channel }
            let works = tiles.contains(.gate(channel)) || tiles.contains(.bridge(channel))
            if used && !works { out.append("plate \(channel) works nothing") }
            if works && !used { out.append("nothing works gate \(channel)") }
        }
        for lift in lifts {
            if (lift.dx == 0) == (lift.dy == 0) { out.append("a lift must go one way") }
            let far = Box(x: lift.home.x + lift.dx, y: lift.home.y + lift.dy, w: lift.home.w, h: lift.home.h)
            if far.x < 0 || far.right > Self.columns * unit || far.y < 0 || far.bottom > rows * unit { out.append("a lift leaves the level") }
        }
        for letter in Self.liftLetters where (counts[letter] ?? 0) > 0 {
            if lifts.isEmpty { out.append("lift \(letter) has no plan") }
        }
        return out
    }

    private func hitsAnything(_ box: Box) -> Bool {
        let unit = Self.tile
        for row in (box.y / unit)...((box.bottom - 1) / unit) {
            for column in (box.x / unit)...((box.right - 1) / unit) where tile(column, row) != .air { return true }
        }
        return blocks.contains { $0.home.overlaps(box) }
    }

    /// Solid ground, or a lift at rest, somewhere under the box's bottom edge.
    private func hasFloor(under box: Box) -> Bool {
        let unit = Self.tile
        guard box.bottom % unit == 0 else { return false }
        for column in (box.x / unit)...((box.right - 1) / unit) where tile(column, box.bottom / unit) == .wall { return true }
        return lifts.contains { $0.home.y == box.bottom && $0.home.x < box.right && box.x < $0.home.right }
    }
}

// MARK: - The twelve levels

extension StickTogetherLevel {
    static let all: [StickTogetherLevel] = [
        StickTogetherLevel(
            "Off We Go", hint: "Get the key, then everybody to the door.",
            map: """
            ................
            ................
            ......K.........
            ................
            .....###......D.
            .##.......######
            ................
            ####............
            ......###.......
            S.........##....
            ########~~######
            ################
            """),
        StickTogetherLevel(
            "Hold It Open", hint: "Someone stands on the plate. Then someone else does.",
            map: """
            ################
            .........#......
            .........#......
            .........#......
            .........#......
            .........A..K...
            .........A......
            S.....a..A.a..D.
            ################
            """),
        StickTogetherLevel(
            "Leg Up", hint: "Too high to jump? Stand on somebody's head.",
            latched: "b",
            map: """
            ................
            ................
            ................
            ...........K....
            ..........##....
            ............b.D.
            ........########
            ....22..########
            S.......########
            ################
            """),
        StickTogetherLevel(
            "Heave", hint: "The block only moves when everybody pushes.",
            blocks: ["P": .everyone],
            map: """
            ................
            ................
            ...........K....
            ..........###...
            ..............D.
            ..........######
            ..........######
            ......PP..######
            S.....PP..######
            ################
            """),
        StickTogetherLevel(
            "All Aboard", hint: "The lift waits until everybody is on it.",
            lifts: ["L": Lift(dx: 0, dy: -6, drive: .load(.everyone))],
            map: """
            ................
            ...........K....
            ..........###...
            ..............D.
            .........#######
            .........#######
            .........#######
            .........#######
            .........#######
            S........#######
            ####LLLLL#######
            ################
            """),
        StickTogetherLevel(
            "Tied Together", hint: "You're on one rope. Go one at a time, and don't run off.",
            rope: 3800,
            map: """
            ................
            ................
            ................
            .......K........
            ..D.........C...
            #####..##..##...
            ................
            ..............##
            .............###
            S...........####
            ######~~########
            ################
            """),
        StickTogetherLevel(
            "Tall Order", hint: "Higher still. How many of you does it take?",
            latched: "b",
            map: """
            ................
            ................
            ...........K....
            ..........##....
            ............b.D.
            ........########
            ........########
            ....22..########
            S.....xx########
            ################
            """),
        StickTogetherLevel(
            "Leapfrog", hint: "Split up: each path opens the other one's gates.",
            map: """
            ################
            ..........B.....
            ..........B.K...
            .......a..B.c...
            ....#########...
            ##......A...G...
            ........A...G...
            ...##...A...G...
            S.......A.b.GD..
            ################
            """),
        StickTogetherLevel(
            "Dangle", hint: "Lower someone down for the key, then walk back to haul them up.",
            rope: 3800,
            map: """
            ................
            ................
            ................
            ................
            S............D..
            #######..#######
            #######..#######
            #######K.#######
            #######..#######
            #######..#######
            #######~~#######
            ################
            """),
        StickTogetherLevel(
            "The Ferry", hint: "Ride across. The key takes a pair of you, one on top.",
            lifts: ["L": Lift(dx: 5, dy: 0, drive: .ferry)],
            map: """
            ................
            ................
            .........K......
            ................
            ................
            ................
            S.............D.
            #####LLL.....###
            #####~~~~~~~~###
            ################
            """),
        StickTogetherLevel(
            "Squeeze In", hint: "Push the block onto the plate, then all pile onto the next one.",
            latched: "b", plates: ["b": .everyone], blocks: ["P": .some(2)],
            map: """
            ################
            .........#...#..
            .........#...#..
            .........#...#..
            .........#.K.#..
            .........A...B..
            .........A...B..
            S....P.a.AbbbBD.
            ################
            """),
        StickTogetherLevel(
            "Home Together", hint: "Everything at once, and you're tied together again.",
            rope: 3800,
            lifts: ["L": Lift(dx: 0, dy: -6, drive: .load(.everyone))],
            map: """
            ................
            .......K........
            .D......C.......
            #####..##.......
            #####~~##~~.....
            ###########.....
            .......#........
            .......A........
            S....a.A.a......
            ###########LLLLL
            ################
            """),
    ]
}
