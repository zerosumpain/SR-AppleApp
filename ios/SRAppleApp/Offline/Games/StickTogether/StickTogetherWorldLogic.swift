import Foundation

/// One level being played: where everybody is, and what one sixtieth of a
/// second does to it.
///
/// All whole numbers, a thousand to a tile, so a snapshot sent to another
/// phone is EXACTLY the host's world, and that phone can run the same steps
/// forward from it and get the same answer (`StickTogetherPredictor`). There
/// is no clock and no randomness: a step depends on the world and on the
/// buttons held, nothing else.
///
/// Bodies are boxes moved one axis at a time, each as far as it can go, so
/// nobody can end up inside a wall and nothing has to be pushed back out.
/// Two boxes that already overlap (players sent back to one checkpoint) pass
/// through each other until they part.
struct StickTogetherWorld: Equatable {
    typealias Level = StickTogetherLevel
    typealias Box = StickTogetherLevel.Box

    // MARK: - Tuning (units a step, sixty steps a second)

    static let stepsPerSecond = 60
    static let blobWidth = 800
    static let blobHeight = 900
    static let run = 80
    static let groundGrip = 14
    static let airGrip = 9
    static let airDrag = 5
    static let gravity = 12
    /// Clears a two-tile ledge with a little to spare, never three.
    static let leap = 242
    static let fastestFall = 220
    /// A jump let go early is cut to this.
    static let hop = 100
    /// Steps after walking off an edge that a jump still counts.
    static let coyote = 6
    /// Steps before landing that a press is remembered.
    static let buffer = 8
    static let blockPace = 35
    static let liftPace = 45
    static let liftPause = 60
    static let respawnPause = 45
    /// Steps everybody must be in the door together.
    static let homeHold = 18
    /// The most a rope moves anyone in one step.
    static let ropePull = 300

    // MARK: - Buttons

    static let left = 1
    static let right = 2
    static let jump = 4

    // MARK: - Pieces

    struct Blob: Equatable {
        var x: Int
        var y: Int
        var vx = 0
        var vy = 0
        var buttons = 0
        var coyote = 0
        var buffer = 0
        /// Steps until they are back, having fallen; nought when in play.
        var respawn = 0
        /// Sideways push kept from a moving lift jumped from, until landing.
        var carry = 0
        /// Index into the level's checkpoints; -1 for the start.
        var checkpoint = -1
        var grounded = false
        var facesLeft = false
        /// Going up from a jump of their own.
        var rising = false
        /// Their phone is quiet or gone: not in the level at all.
        var away = false
        /// In the open door.
        var home = false

        var active: Bool { !away && respawn == 0 }
        var box: Box { Box(x: x, y: y, w: StickTogetherWorld.blobWidth, h: StickTogetherWorld.blobHeight) }
    }

    struct Block: Equatable {
        var x: Int
        var y: Int
        var vy = 0
        /// Settled on a plate, for good.
        var locked = false
    }

    struct Lift: Equatable {
        /// Units along its way.
        var along = 0
        /// Which way it is going: 1 out, -1 back.
        var way = 1
        var pause = 0
    }

    var level: Int
    /// Steps since the level began (or began again).
    var steps = 0
    var blobs: [Blob]
    var blocks: [Block]
    var lifts: [Lift]
    /// Channels that are on, one bit each.
    var on = 0
    /// Gates (bits 0-3), bridges (4-7) and helping steps (8-10) solid now.
    var solid = 0
    /// Who has the key; -1 while it is still where it was.
    var keyHolder = -1
    var doorOpen = false
    /// Steps everybody has been home.
    var homeFor = 0

    var won: Bool { homeFor >= Self.homeHold }
    /// Players whose phones are here.
    var team: Int { blobs.reduce(0) { $0 + ($1.away ? 0 : 1) } }

    var plan: Level { Self.level(level) }

    static func level(_ index: Int) -> Level {
        let all = Level.all
        return all[max(0, min(index, all.count - 1))]
    }

    // MARK: - Starting

    init(level index: Int, players: Int, buttons: [Int] = [], away: [Bool] = []) {
        let plan = Self.level(index)
        level = index
        blobs = (0..<players).map { seat in
            let spot = Self.startBox(seat, in: plan)
            var blob = Blob(x: spot.x, y: spot.y)
            blob.grounded = true
            if seat < buttons.count { blob.buttons = buttons[seat] & (Self.left | Self.right) }
            if seat < away.count { blob.away = away[seat] }
            return blob
        }
        blocks = plan.blocks.map { Block(x: $0.home.x, y: $0.home.y) }
        lifts = plan.lifts.map { _ in Lift() }
        doorOpen = plan.key == nil
        solid = wantedSolid(plan)
    }

    static func startBox(_ seat: Int, in plan: Level) -> Box {
        Box(x: plan.start.x + seat * 850, y: plan.start.bottom - blobHeight, w: blobWidth, h: blobHeight)
    }

    // MARK: - What the outside may do

    /// The buttons `seat` holds from now on. A press of jump is remembered
    /// even if it is let go before the next step.
    mutating func hold(_ seat: Int, _ buttons: Int) {
        guard blobs.indices.contains(seat) else { return }
        let new = buttons & 7
        if new & Self.jump != 0, blobs[seat].buttons & Self.jump == 0 { blobs[seat].buffer = Self.buffer }
        blobs[seat].buttons = new
    }

    /// A phone has gone quiet, or come back. A rope is retied from the
    /// checkpoint, because the two ends left behind may be a long way apart.
    mutating func setAway(_ seat: Int, _ away: Bool) {
        guard blobs.indices.contains(seat), blobs[seat].away != away else { return }
        blobs[seat].away = away
        blobs[seat].buttons = 0
        blobs[seat].buffer = 0
        blobs[seat].home = false
        homeFor = 0
        if away {
            if keyHolder == seat, let next = blobs.firstIndex(where: { !$0.away }) { keyHolder = next }
            if plan.rope != nil { sendAllBack() }
        } else {
            sendBack(seat)
        }
    }

    // MARK: - Where things are

    func blockBox(_ index: Int, _ plan: Level) -> Box {
        let home = plan.blocks[index].home
        return Box(x: blocks[index].x, y: blocks[index].y, w: home.w, h: home.h)
    }

    func liftBox(_ index: Int, _ plan: Level) -> Box {
        let spec = plan.lifts[index]
        let along = lifts[index].along
        return Box(x: spec.home.x + spec.dx.signum() * along, y: spec.home.y + spec.dy.signum() * along,
                   w: spec.home.w, h: spec.home.h)
    }

    /// Whether a tile is solid now.
    func isSolid(_ tile: Level.Tile) -> Bool {
        switch tile {
        case .air, .goo: return false
        case .wall: return true
        case .gate(let channel): return solid & (1 << channel) != 0
        case .bridge(let channel): return solid & (16 << channel) != 0
        case .step(let most): return solid & (256 << (most - 2)) != 0
        }
    }

    /// The players tied to one another, in order along the rope.
    func ropeLinks() -> [(Int, Int)] {
        guard plan.rope != nil else { return [] }
        let tied = blobs.indices.filter { blobs[$0].active }
        guard tied.count > 1 else { return [] }
        return zip(tied, tied.dropFirst()).map { ($0, $1) }
    }

    /// How many are pushing block `index` the better way now, for its label.
    func pushers(_ index: Int, _ plan: Level) -> Int {
        max(pushCrew(index, 1, plan).count, pushCrew(index, -1, plan).count)
    }

    /// Weight on a plate: everyone standing on it and everyone on their
    /// heads. A block outweighs any team.
    func weight(on plate: Level.Plate, _ plan: Level) -> Int {
        let under = supports(plan)
        let zone = Box(x: plate.box.x + 100, y: plate.box.bottom, w: plate.box.w - 200, h: 1)
        for index in blocks.indices {
            let box = blockBox(index, plan)
            if box.bottom == zone.y, box.x < zone.right, zone.x < box.right { return OfflineRoom.capacity }
        }
        return stacked(under) { seat in
            let box = blobs[seat].box
            return box.bottom == zone.y && box.x < zone.right && zone.x < box.right
        }
    }

    func aboard(_ lift: Int, _ plan: Level) -> Int {
        let under = supports(plan)
        return stacked(under) { under[$0] == .lift(lift) }
    }

    /// The active players for whom `base` is true, and everyone above them.
    private func stacked(_ under: [Support], _ base: (Int) -> Bool) -> Int {
        var count = 0
        for seat in blobs.indices where blobs[seat].active {
            var at = seat
            for _ in 0...blobs.count {
                if base(at) { count += 1; break }
                guard case .blob(let below) = under[at] else { break }
                at = below
            }
        }
        return count
    }

    // MARK: - One step

    mutating func step() {
        guard !won else { return }
        let plan = self.plan
        steps += 1
        comeBack(plan)
        press(plan)
        let drift = moveLifts(plan)
        let under = supports(plan)
        steer(plan)
        pushBlocks(plan, under)
        walk(plan, under)
        leapAndFall(plan, under, drift)
        tighten(plan)
        dropBlocks(plan)
        touch(plan)
    }

    // MARK: Falling and coming back

    private func respawnBox(_ seat: Int, _ plan: Level) -> Box {
        let index = blobs[seat].checkpoint
        guard plan.checkpoints.indices.contains(index) else { return Self.startBox(seat, in: plan) }
        let spot = plan.checkpoints[index]
        return Box(x: spot.x + seat * 40, y: spot.bottom - Self.blobHeight, w: Self.blobWidth, h: Self.blobHeight)
    }

    private mutating func sendBack(_ seat: Int) {
        guard !blobs[seat].away else { return }
        blobs[seat].respawn = Self.respawnPause
        blobs[seat].home = false
    }

    /// Everybody on the rope goes back together, to a checkpoint all have reached.
    private mutating func sendAllBack() {
        let shared = blobs.filter { !$0.away }.map(\.checkpoint).min() ?? -1
        for seat in blobs.indices where !blobs[seat].away {
            blobs[seat].checkpoint = shared
            sendBack(seat)
        }
    }

    private mutating func comeBack(_ plan: Level) {
        for seat in blobs.indices where blobs[seat].respawn > 0 && !blobs[seat].away {
            blobs[seat].respawn -= 1
            guard blobs[seat].respawn == 0 else { continue }
            let spot = respawnBox(seat, plan)
            blobs[seat].x = spot.x
            blobs[seat].y = spot.y
            blobs[seat].vx = 0
            blobs[seat].vy = 0
            blobs[seat].coyote = 0
            blobs[seat].carry = 0
            blobs[seat].rising = false
            blobs[seat].grounded = true
        }
    }

    // MARK: Plates and what they work

    private func wantedSolid(_ plan: Level) -> Int {
        var bits = 0
        for channel in 0..<4 {
            if on & (1 << channel) == 0 { bits |= 1 << channel } else { bits |= 16 << channel }
        }
        for most in 2...4 where team <= most { bits |= 256 << (most - 2) }
        return bits
    }

    private mutating func press(_ plan: Level) {
        var next = 0
        for plate in plan.plates {
            let bit = 1 << plate.channel
            if plan.latched.contains(plate.channel), on & bit != 0 { next |= bit; continue }
            let need = (plan.plateNeeds[plate.channel] ?? .some(1)).of(team)
            if weight(on: plate, plan) >= need { next |= bit }
        }
        on = next
        let wanted = wantedSolid(plan)
        guard wanted != solid else { return }
        // Something may only turn solid where nobody is standing in it.
        for shift in 0..<11 {
            let bit = 1 << shift
            guard (wanted ^ solid) & bit != 0 else { continue }
            if wanted & bit == 0 {
                solid &= ~bit
            } else if isClear(shift, plan) {
                solid |= bit
            }
        }
    }

    private func isClear(_ shift: Int, _ plan: Level) -> Bool {
        let kind: Level.Tile = shift < 4 ? .gate(shift) : shift < 8 ? .bridge(shift - 4) : .step(shift - 6)
        let unit = Level.tile
        for (index, tile) in plan.tiles.enumerated() where tile == kind {
            let box = Box(x: index % Level.columns * unit, y: index / Level.columns * unit, w: unit, h: unit)
            if blobs.contains(where: { $0.active && $0.box.overlaps(box) }) { return false }
            if blocks.indices.contains(where: { blockBox($0, plan).overlaps(box) }) { return false }
        }
        return true
    }

    // MARK: What stands on what

    enum Support: Equatable {
        case none, ground
        case lift(Int), block(Int), blob(Int)
    }

    private func supports(_ plan: Level) -> [Support] {
        blobs.indices.map { blobs[$0].active ? support(blobs[$0].box, vy: blobs[$0].vy, seat: $0, plan) : .none }
    }

    private func support(_ box: Box, vy: Int, seat: Int?, _ plan: Level) -> Support {
        // Mostly on a lift is on the lift, though a toe is on the floor beside it.
        if vy >= 0 {
            for index in lifts.indices {
                let other = liftBox(index, plan)
                if other.y == box.bottom, other.x <= box.midX, box.midX < other.right { return .lift(index) }
            }
        }
        if roomBelow(box, 1, plan) == 0 { return .ground }
        for index in blocks.indices {
            let other = blockBox(index, plan)
            if other.y == box.bottom, other.x < box.right, box.x < other.right { return .block(index) }
        }
        if vy >= 0 {
            for index in lifts.indices {
                let other = liftBox(index, plan)
                if other.y == box.bottom, other.x < box.right, box.x < other.right { return .lift(index) }
            }
        }
        // On two heads at once, the one more underfoot carries.
        var best: (seat: Int, share: Int)?
        for index in blobs.indices where index != seat && blobs[index].active && !blobs[index].home {
            if let seat, blobs[seat].home { break }
            let other = blobs[index].box
            guard other.y == box.bottom else { continue }
            let share = min(other.right, box.right) - max(other.x, box.x)
            if share > 0, share > (best?.share ?? 0) { best = (index, share) }
        }
        return best.map { Support.blob($0.seat) } ?? .none
    }

    // MARK: Lifts

    /// Move the lifts and everyone on them; how far each went sideways.
    private mutating func moveLifts(_ plan: Level) -> [Int] {
        var sideways = Array(repeating: 0, count: lifts.count)
        for index in lifts.indices {
            let spec = plan.lifts[index]
            let before = liftBox(index, plan)
            let riders = supports(plan).enumerated().filter { $0.element == .lift(index) }.map(\.offset)
            var lift = lifts[index]
            switch spec.drive {
            case .ferry:
                if lift.pause > 0 {
                    lift.pause -= 1
                } else {
                    lift.along += lift.way * Self.liftPace
                    if lift.along >= spec.travel || lift.along <= 0 {
                        lift.along = max(0, min(lift.along, spec.travel))
                        lift.way = -lift.way
                        lift.pause = Self.liftPause
                    }
                }
            case .load(let need):
                let load = aboard(index, plan)
                // Once up it waits for the last one off; half full, it goes home.
                let up = load >= need.of(team) || (lift.along >= spec.travel && load > 0)
                lift.way = up ? 1 : -1
                lift.along = max(0, min(spec.travel, lift.along + lift.way * Self.liftPace))
            }
            lifts[index] = lift
            let after = liftBox(index, plan)
            let dx = after.x - before.x
            let dy = after.y - before.y
            sideways[index] = dx
            guard dx != 0 || dy != 0 else { continue }
            let under = supports(plan)
            for seat in riders {
                if dy < 0 { _ = raise(seat, -dy, plan) }
                if dy > 0 { blobs[seat].y += roomBelow(blobs[seat].box, dy, plan) }
                if dx != 0 { slide(seat, dx, plan, under) }
            }
        }
        return sideways
    }

    /// How fast the ground under `seat` is going sideways: the lift it is
    /// on, or the lift under whoever is under it.
    private func groundSpeed(_ seat: Int, _ under: [Support], _ drift: [Int]) -> Int {
        var at = seat
        for _ in blobs.indices {
            switch under[at] {
            case .lift(let index): return drift[index]
            case .blob(let below): at = below
            case .none, .ground, .block: return 0
            }
        }
        return 0
    }

    // MARK: Walking and pushing

    private static func direction(_ buttons: Int) -> Int {
        (buttons & right != 0 ? 1 : 0) - (buttons & left != 0 ? 1 : 0)
    }

    private mutating func steer(_ plan: Level) {
        for seat in blobs.indices where blobs[seat].active {
            let way = Self.direction(blobs[seat].buttons)
            let target = way * Self.run
            let grounded = blobs[seat].grounded
            let grip = grounded ? Self.groundGrip : (way == 0 ? Self.airDrag : Self.airGrip)
            let vx = blobs[seat].vx
            blobs[seat].vx = vx < target ? min(target, vx + grip) : max(target, vx - grip)
            if way != 0 { blobs[seat].facesLeft = way < 0 }
        }
    }

    /// Everyone pushing block `index` in direction `way`: those against it,
    /// and those pushing them from behind.
    private func pushCrew(_ index: Int, _ way: Int, _ plan: Level) -> Set<Int> {
        guard !blocks[index].locked else { return [] }
        let block = blockBox(index, plan)
        let willing = blobs.indices.filter {
            blobs[$0].active && blobs[$0].grounded && Self.direction(blobs[$0].buttons) == way
        }
        func behind(_ seat: Int, _ front: Box) -> Bool {
            let box = blobs[seat].box
            guard box.y < front.bottom, front.y < box.bottom else { return false }
            return way > 0 ? box.right == front.x : box.x == front.right
        }
        var crew = Set(willing.filter { behind($0, block) })
        guard !crew.isEmpty else { return [] }
        for _ in willing {
            let more = willing.filter { seat in
                !crew.contains(seat) && crew.contains { behind(seat, blobs[$0].box) }
            }
            if more.isEmpty { break }
            crew.formUnion(more)
        }
        return crew
    }

    private mutating func pushBlocks(_ plan: Level, _ under: [Support]) {
        for index in blocks.indices {
            for way in [1, -1] {
                let need = plan.blocks[index].need.of(team)
                guard pushCrew(index, way, plan).count >= need else { continue }
                let box = blockBox(index, plan)
                var dx = roomBeside(box, way * Self.blockPace, seat: nil, block: index, plan)
                // It drops into place on a plate, and stays there.
                for plate in plan.plates where plate.box.bottom == box.bottom {
                    let gap = plate.box.x - box.x
                    if gap != 0, gap.signum() == way, abs(gap) <= abs(dx) {
                        dx = gap
                        blocks[index].locked = true
                    }
                }
                blocks[index].x += dx
                for seat in blobs.indices where under[seat] == .block(index) { slide(seat, dx, plan, under) }
                break
            }
        }
    }

    private mutating func walk(_ plan: Level, _ under: [Support]) {
        for seat in blobs.indices where blobs[seat].active && blobs[seat].carry != 0 {
            if blobs[seat].grounded { blobs[seat].carry = 0 } else { slide(seat, blobs[seat].carry, plan, under) }
        }
        // Front to back, so a line walking together stays together.
        let moving = blobs.indices.filter { blobs[$0].active && blobs[$0].vx != 0 }
        let rightward = moving.filter { blobs[$0].vx > 0 }
            .sorted { (blobs[$0].x, $0) > (blobs[$1].x, $1) }
        let leftward = moving.filter { blobs[$0].vx < 0 }
            .sorted { (blobs[$0].x, $0) < (blobs[$1].x, $1) }
        for seat in rightward + leftward {
            let want = blobs[seat].vx
            let went = slide(seat, want, plan, under)
            // Up against something: ready to go again, but not at a run.
            if went == 0 { blobs[seat].vx = want.signum() * min(abs(want), Self.blockPace) }
        }
    }

    /// Move `seat` sideways as far as it can go, with whoever is on its head.
    @discardableResult
    private mutating func slide(_ seat: Int, _ dx: Int, _ plan: Level, _ under: [Support]) -> Int {
        let went = roomBeside(blobs[seat].box, dx, seat: seat, block: nil, plan)
        guard went != 0 else { return 0 }
        blobs[seat].x += went
        for rider in blobs.indices where rider != seat && under[rider] == .blob(seat) && blobs[rider].y < blobs[seat].y {
            slide(rider, went, plan, under)
        }
        return went
    }

    // MARK: Up and down

    private mutating func leapAndFall(_ plan: Level, _ under: [Support], _ drift: [Int]) {
        for seat in blobs.indices where blobs[seat].active {
            var blob = blobs[seat]
            if blob.buffer > 0, blob.coyote > 0 || blob.grounded {
                blob.vy = -Self.leap
                blob.carry = groundSpeed(seat, under, drift)
                blob.buffer = 0
                blob.coyote = 0
                blob.grounded = false
                blob.rising = true
            } else {
                blob.buffer = max(0, blob.buffer - 1)
                blob.vy = min(Self.fastestFall, blob.vy + Self.gravity)
                if blob.rising, blob.vy >= 0 { blob.rising = false }
                // Let go early, once off the ground properly: a tap that came
                // and went between two steps is still a jump worth having.
                let off = blob.vy > -Self.leap + Self.gravity * 5
                if blob.rising, off, blob.buttons & Self.jump == 0, blob.vy < -Self.hop { blob.vy = -Self.hop }
            }
            blobs[seat] = blob
        }
        let active = blobs.indices.filter { blobs[$0].active }
        let rising = active.filter { blobs[$0].vy < 0 }.sorted { (blobs[$0].y, $0) < (blobs[$1].y, $1) }
        let falling = active.filter { blobs[$0].vy >= 0 }.sorted { (-blobs[$0].y, $0) < (-blobs[$1].y, $1) }
        for seat in rising {
            let want = -blobs[seat].vy
            blobs[seat].grounded = false
            blobs[seat].coyote = max(0, blobs[seat].coyote - 1)
            if raise(seat, want, plan) == 0 {
                blobs[seat].vy = 0
                blobs[seat].rising = false
            }
        }
        var sank = Array(repeating: 0, count: blobs.count)
        for seat in falling {
            var want = blobs[seat].vy
            // Stay on a head that is going down.
            if case .blob(let below) = under[seat], sank[below] > 0 { want = max(want, sank[below] + Self.gravity) }
            let room = roomToFall(seat, want, plan)
            blobs[seat].y += room
            sank[seat] = room
            if room < want {
                blobs[seat].vy = 0
                blobs[seat].grounded = true
                blobs[seat].coyote = Self.coyote
            } else {
                blobs[seat].vy = min(Self.fastestFall, want)
                blobs[seat].grounded = false
                blobs[seat].coyote = max(0, blobs[seat].coyote - 1)
            }
        }
    }

    /// Lift `seat` by up to `by`, with everyone stacked on it; how far it went.
    @discardableResult
    private mutating func raise(_ seat: Int, _ by: Int, _ plan: Level) -> Int {
        let box = blobs[seat].box
        var room = roomAbove(box, by, plan)
        guard room > 0 else { return 0 }
        for other in blobs.indices where other != seat && meets(seat, other) {
            let above = blobs[other].box
            guard above.x < box.right, box.x < above.right, above.bottom <= box.y else { continue }
            let gap = box.y - above.bottom
            guard gap < room else { continue }
            room = gap + raise(other, room - gap, plan)
        }
        blobs[seat].y -= room
        return room
    }

    // MARK: The rope

    /// Pull tied players back within the rope's length. Someone standing
    /// holds someone hanging; two standing, or two in the air, share it.
    private mutating func tighten(_ plan: Level) {
        guard let length = plan.rope else { return }
        let links = ropeLinks()
        guard !links.isEmpty else { return }
        let under = supports(plan)
        for _ in 0..<4 {
            var slack = true
            for (a, b) in links {
                let excess = stretch(a, b) - length
                guard excess > 0 else { continue }
                slack = false
                let aStands = blobs[a].grounded
                let bStands = blobs[b].grounded
                if aStands == bStands {
                    haul(a, toward: b, by: (excess + 1) / 2, length, plan, under)
                    haul(b, toward: a, by: stretch(a, b) - length, length, plan, under)
                    haul(a, toward: b, by: stretch(a, b) - length, length, plan, under)
                } else {
                    let hanging = aStands ? b : a
                    let holding = aStands ? a : b
                    haul(hanging, toward: holding, by: excess, length, plan, under)
                    haul(holding, toward: hanging, by: stretch(a, b) - length, length, plan, under)
                }
            }
            if slack { break }
        }
        for (a, b) in links where stretch(a, b) >= length - 20 {
            steady(a, from: b)
            steady(b, from: a)
        }
    }

    private func stretch(_ a: Int, _ b: Int) -> Int {
        let dx = Double(blobs[a].x - blobs[b].x)
        let dy = Double(blobs[a].y - blobs[b].y)
        return Int((dx * dx + dy * dy).squareRoot().rounded(.down))
    }

    /// Move `seat` toward `other`: along the rope, then (if a wall stopped it
    /// sideways) up or down until the rope reaches.
    private mutating func haul(_ seat: Int, toward other: Int, by excess: Int, _ length: Int, _ plan: Level, _ under: [Support]) {
        guard excess > 0 else { return }
        let dx = Double(blobs[other].x - blobs[seat].x)
        let dy = Double(blobs[other].y - blobs[seat].y)
        let far = max(1, (dx * dx + dy * dy).squareRoot())
        let pull = Double(min(excess, Self.ropePull))
        slide(seat, Int((dx / far * pull).rounded(.awayFromZero)), plan, under)
        let across = Double(blobs[other].x - blobs[seat].x)
        let down = blobs[other].y - blobs[seat].y
        let reach = (max(0, Double(length) * Double(length) - across * across)).squareRoot()
        let need = min(Self.ropePull, abs(down) - Int(reach.rounded(.down)))
        guard need > 0 else { return }
        if down < 0 {
            raise(seat, need, plan)
        } else {
            blobs[seat].y += roomToFall(seat, need, plan)
        }
        // Up level with the ledge: over the edge and onto it.
        if across != 0, stretch(seat, other) > length {
            slide(seat, Int(across.sign == .minus ? -1 : 1) * min(excess, Self.ropePull), plan, under)
        }
    }

    /// A taut rope stops you flying away from the other end; and with a
    /// friend standing above, you can kick off and jump.
    private mutating func steady(_ seat: Int, from other: Int) {
        guard !blobs[seat].grounded else { return }
        let dx = Double(blobs[seat].x - blobs[other].x)
        let dy = Double(blobs[seat].y - blobs[other].y)
        let far = max(1, (dx * dx + dy * dy).squareRoot())
        let away = (Double(blobs[seat].vx) * dx + Double(blobs[seat].vy) * dy) / far
        if away > 0 {
            blobs[seat].vx -= Int((away * dx / far).rounded(.towardZero))
            blobs[seat].vy -= Int((away * dy / far).rounded(.towardZero))
        }
        if blobs[other].grounded, dy > 500 { blobs[seat].coyote = max(blobs[seat].coyote, 2) }
    }

    // MARK: Blocks falling

    private mutating func dropBlocks(_ plan: Level) {
        for index in blocks.indices {
            let box = blockBox(index, plan)
            blocks[index].vy = min(Self.fastestFall, blocks[index].vy + Self.gravity)
            var room = roomBelow(box, blocks[index].vy, plan)
            for other in blocks.indices where other != index { room = min(room, gapBelow(box, blockBox(other, plan), room)) }
            for blob in blobs where blob.active { room = min(room, gapBelow(box, blob.box, room)) }
            if room < blocks[index].vy { blocks[index].vy = 0 }
            blocks[index].y += room
            let home = plan.blocks[index].home
            if isInGoo(blockBox(index, plan), plan), !blobs.contains(where: { $0.active && $0.box.overlaps(home) }) {
                blocks[index] = Block(x: home.x, y: home.y)
            }
        }
    }

    // MARK: Goo, key, flags, door

    private mutating func touch(_ plan: Level) {
        var fell: [Int] = []
        for seat in blobs.indices where blobs[seat].active {
            let box = blobs[seat].box
            if isInGoo(box, plan) { fell.append(seat); continue }
            for (index, flag) in plan.checkpoints.enumerated() where index > blobs[seat].checkpoint && flag.overlaps(box) {
                blobs[seat].checkpoint = index
            }
            if keyHolder < 0, let key = plan.key, key.grown(250).overlaps(box) { keyHolder = seat }
            if keyHolder == seat, plan.door.grown(600).overlaps(box) { doorOpen = true }
        }
        if !fell.isEmpty {
            if plan.rope != nil { sendAllBack() } else { for seat in fell { sendBack(seat) } }
        }
        var everyone = team > 0
        for seat in blobs.indices where !blobs[seat].away {
            let box = blobs[seat].box
            let inside = doorOpen && blobs[seat].active && box.midX >= plan.door.x && box.midX <= plan.door.right
                && box.midY >= plan.door.y && box.midY <= plan.door.bottom
            blobs[seat].home = inside
            if !inside { everyone = false }
        }
        homeFor = everyone ? homeFor + 1 : 0
    }

    private func isInGoo(_ box: Box, _ plan: Level) -> Bool {
        let unit = Level.tile
        if box.y >= plan.rows * unit { return true }
        // Forgiving at the edges.
        let left = max(0, box.x + 150) / unit
        let right = max(0, box.right - 151) / unit
        let bottom = max(0, box.bottom - 151) / unit
        let top = max(0, box.y) / unit
        for row in top...max(top, bottom) {
            for column in left...max(left, right) where plan.tile(column, row) == .goo { return true }
        }
        return false
    }

    // MARK: - How far something can go

    /// Whether two players are solid to one another now.
    private func meets(_ a: Int, _ b: Int) -> Bool {
        let one = blobs[a]
        let two = blobs[b]
        return one.active && two.active && !one.home && !two.home && !one.box.overlaps(two.box)
    }

    private func solidAt(_ column: Int, _ row: Int, _ plan: Level) -> Bool {
        isSolid(plan.tile(column, row))
    }

    private static func cell(_ value: Int) -> Int {
        value >= 0 ? value / Level.tile : -((-value + Level.tile - 1) / Level.tile)
    }

    private func roomBeside(_ box: Box, _ dx: Int, seat: Int?, block: Int?, _ plan: Level) -> Int {
        guard dx != 0 else { return 0 }
        let unit = Level.tile
        var room = abs(dx)
        let rows = Self.cell(box.y)...Self.cell(box.bottom - 1)
        if dx > 0 {
            let first = Self.cell(box.right - 1) + 1
            let last = Self.cell(box.right + dx - 1)
            if first <= last {
                for column in first...last where rows.contains(where: { solidAt(column, $0, plan) }) {
                    room = min(room, column * unit - box.right)
                    break
                }
            }
        } else {
            let first = Self.cell(box.x) - 1
            let last = Self.cell(box.x + dx)
            if first >= last {
                for column in stride(from: first, through: last, by: -1) where rows.contains(where: { solidAt(column, $0, plan) }) {
                    room = min(room, box.x - (column + 1) * unit)
                    break
                }
            }
        }
        func against(_ other: Box) {
            guard other.y < box.bottom, box.y < other.bottom, !other.overlaps(box) else { return }
            let gap = dx > 0 ? other.x - box.right : box.x - other.right
            if gap >= 0 { room = min(room, gap) }
        }
        for index in blocks.indices where index != block { against(blockBox(index, plan)) }
        for index in blobs.indices where index != seat && blobs[index].active {
            if let seat, !meets(seat, index) { continue }
            against(blobs[index].box)
        }
        return dx.signum() * room
    }

    private func roomAbove(_ box: Box, _ dy: Int, _ plan: Level) -> Int {
        let unit = Level.tile
        var room = dy
        let columns = Self.cell(box.x)...Self.cell(box.right - 1)
        let first = Self.cell(box.y) - 1
        let last = Self.cell(box.y - dy)
        if first >= last {
            for row in stride(from: first, through: last, by: -1) where columns.contains(where: { solidAt($0, row, plan) }) {
                room = min(room, box.y - (row + 1) * unit)
                break
            }
        }
        for index in blocks.indices {
            let other = blockBox(index, plan)
            guard other.x < box.right, box.x < other.right, other.bottom <= box.y else { continue }
            room = min(room, box.y - other.bottom)
        }
        return room
    }

    /// Down to the first solid tile or plank. Other bodies are the caller's business.
    private func roomBelow(_ box: Box, _ dy: Int, _ plan: Level) -> Int {
        guard dy > 0 else { return 0 }
        let unit = Level.tile
        var room = dy
        let columns = Self.cell(box.x)...Self.cell(box.right - 1)
        let first = Self.cell(box.bottom - 1) + 1
        let last = Self.cell(box.bottom + dy - 1)
        if first <= last {
            for row in first...last where columns.contains(where: { solidAt($0, row, plan) }) {
                room = min(room, row * unit - box.bottom)
                break
            }
        }
        return room
    }

    private func gapBelow(_ box: Box, _ other: Box, _ room: Int) -> Int {
        guard other.x < box.right, box.x < other.right, other.y >= box.bottom else { return room }
        return min(room, other.y - box.bottom)
    }

    private func roomToFall(_ seat: Int, _ dy: Int, _ plan: Level) -> Int {
        let box = blobs[seat].box
        var room = roomBelow(box, dy, plan)
        for index in lifts.indices { room = gapBelow(box, liftBox(index, plan), room) }
        for index in blocks.indices { room = gapBelow(box, blockBox(index, plan), room) }
        for other in blobs.indices where other != seat && meets(seat, other) {
            room = gapBelow(box, blobs[other].box, room)
        }
        return max(0, room)
    }
}

// MARK: - On the wire

/// A flat list of whole numbers, because it goes to every phone ten times a
/// second: five players' worth of names for the same figures would triple it.
extension StickTogetherWorld: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let all = try container.decode([Int].self)
        var at = 0
        func fail() -> DecodingError {
            DecodingError.dataCorruptedError(in: container, debugDescription: "not a Stick Together world")
        }
        func next() throws -> Int {
            guard at < all.count else { throw fail() }
            at += 1
            return all[at - 1]
        }
        level = try next()
        steps = try next()
        on = try next()
        solid = try next()
        keyHolder = try next()
        doorOpen = try next() == 1
        homeFor = try next()
        let players = try next()
        guard Level.all.indices.contains(level), (1...OfflineRoom.capacity).contains(players),
              (-1..<players).contains(keyHolder) else { throw fail() }
        var blobs: [Blob] = []
        for _ in 0..<players {
            var blob = Blob(x: try next(), y: try next())
            blob.vx = try next()
            blob.vy = try next()
            blob.buttons = try next()
            blob.coyote = try next()
            blob.buffer = try next()
            blob.respawn = try next()
            blob.carry = try next()
            blob.checkpoint = try next()
            let flags = try next()
            blob.grounded = flags & 1 != 0
            blob.facesLeft = flags & 2 != 0
            blob.rising = flags & 4 != 0
            blob.away = flags & 8 != 0
            blob.home = flags & 16 != 0
            // A body far outside the level would be a very long search for a floor.
            guard abs(blob.x) < 100_000, abs(blob.y) < 100_000, abs(blob.vx) < 10_000, abs(blob.vy) < 10_000 else { throw fail() }
            blobs.append(blob)
        }
        self.blobs = blobs
        let plan = Self.level(level)
        var blocks: [Block] = []
        for _ in plan.blocks {
            blocks.append(Block(x: try next(), y: try next(), vy: try next(), locked: try next() == 1))
        }
        self.blocks = blocks
        var lifts: [Lift] = []
        for _ in plan.lifts {
            lifts.append(Lift(along: try next(), way: try next(), pause: try next()))
        }
        self.lifts = lifts
        guard at == all.count else { throw fail() }
    }

    func encode(to encoder: Encoder) throws {
        var all = [level, steps, on, solid, keyHolder, doorOpen ? 1 : 0, homeFor, blobs.count]
        for blob in blobs {
            var flags = blob.grounded ? 1 : 0
            if blob.facesLeft { flags |= 2 }
            if blob.rising { flags |= 4 }
            if blob.away { flags |= 8 }
            if blob.home { flags |= 16 }
            all += [blob.x, blob.y, blob.vx, blob.vy, blob.buttons, blob.coyote, blob.buffer, blob.respawn, blob.carry, blob.checkpoint, flags]
        }
        for block in blocks { all += [block.x, block.y, block.vy, block.locked ? 1 : 0] }
        for lift in lifts { all += [lift.along, lift.way, lift.pause] }
        var container = encoder.singleValueContainer()
        try container.encode(all)
    }
}
