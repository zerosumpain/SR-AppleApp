import XCTest
@testable import SRAppleApp

/// Every level of Stick Together, played to the end by two, three, four and
/// five scripted players through nothing but the buttons a person has.
///
/// This is what stops a level that cannot be finished from reaching a phone:
/// the script presses left, right and jump, the real world runs, and the
/// level has to say it is won.
final class OfflineStickTogetherLevelsTests: XCTestCase {
    fileprivate typealias World = StickTogetherWorld

    func testTheMapsAreDrawnProperly() {
        XCTAssertEqual(StickTogetherLevel.all.count, 12)
        XCTAssertEqual(Set(StickTogetherLevel.all.map(\.name)).count, 12)
        for level in StickTogetherLevel.all { XCTAssertEqual(level.problems, [], level.name) }
    }

    func testTheCheckerSeesABadMap() {
        let bad = StickTogetherLevel("Bad", hint: "x", map: """
        ................
        ......?.........
        ..............D.
        ................
        ................
        S....a..........
        ###.............
        ................
        """)
        XCTAssertTrue(bad.problems.contains("row 1 has an unknown '?'"))
        XCTAssertTrue(bad.problems.contains("the door has no floor"))
        XCTAssertTrue(bad.problems.contains("start 5 has no floor"))
        XCTAssertTrue(bad.problems.contains("plate 0 works nothing"))
    }

    func testEveryLevelCanBeFinishedByTwoThreeFourAndFive() {
        for index in StickTogetherLevel.all.indices {
            var line = "level \(index + 1) \(StickTogetherLevel.all[index].name):"
            for count in 2...5 {
                let run = StickTogetherRun(level: index, seats: Array(0..<count), of: count)
                StickTogetherScripts.play(run)
                XCTAssertTrue(run.world.won, "level \(index + 1) with \(count): \(run.trouble ?? "not won")\n\(run.picture)\n\(run.fell ?? "")")
                line += " \(count)p \(run.world.won ? "\(run.world.steps / 60)s" : "NO")"
            }
            print(line)
        }
    }

    /// Five began, some of them left: whoever remains can still finish, from
    /// the start of the level, with the others' blobs gone from it.
    func testEveryLevelCanBeFinishedAfterPlayersDropOut() {
        for index in StickTogetherLevel.all.indices {
            for (count, seats) in [(3, [0, 2]), (3, [1, 2]), (5, [0, 1, 3, 4]), (5, [1, 3, 4]), (5, [2, 4])] {
                let run = StickTogetherRun(level: index, seats: seats, of: count)
                run.wait(20)
                for seat in 0..<count where !seats.contains(seat) { run.world.setAway(seat, true) }
                run.wait(90)
                StickTogetherScripts.play(run)
                XCTAssertTrue(run.world.won, "level \(index + 1), \(seats) of \(count): \(run.trouble ?? "not won")\n\(run.picture)")
            }
        }
    }

    /// The levels that are about needing each other cannot be done by one
    /// blob while the other stands still.
    func testALedgeThatNeedsAFriendCannotBeJumpedAlone() {
        for (index, x, ledge) in [(2, 7.4, 6.0), (6, 5.4, 5.0)] {
            let run = StickTogetherRun(level: index, seats: [0, 1], of: 2)
            run.go(1, x)
            let floor = run.y(1)
            var best = floor
            for _ in 0..<4 {
                run.world.hold(1, World.jump | World.right)
                for _ in 0..<60 { run.wait(1); best = min(best, run.y(1)) }
                run.world.hold(1, 0)
                run.wait(20)
            }
            XCTAssertGreaterThan(best, ledge, "level \(index + 1): one jump must not reach the ledge")
        }
    }
}

/// A world being played by script. Positions are in tiles: `x` is a blob's
/// middle, `y` its feet.
final class StickTogetherRun {
    typealias World = StickTogetherWorld
    var world: World
    /// The seats still playing, left to right as they start.
    let seats: [Int]
    var trouble: String?
    /// The first time anybody fell in, for a script that went wrong.
    var fell: String?
    var watch: ((World) -> Void)?
    /// Every change of anybody's buttons, by the step it was made before:
    /// what the phones would have sent.
    private(set) var presses: [(step: Int, seat: Int, buttons: Int)] = []
    private var sent: [Int]

    init(level: Int, seats: [Int], of count: Int) {
        world = World(level: level, players: count)
        self.seats = seats
        sent = Array(repeating: 0, count: count)
    }

    var plan: StickTogetherLevel { world.plan }
    var team: Int { seats.count }
    var first: Int { seats[0] }
    var last: Int { seats[seats.count - 1] }
    func x(_ seat: Int) -> Double { Double(world.blobs[seat].box.midX) / 1000 }
    func y(_ seat: Int) -> Double { Double(world.blobs[seat].box.bottom) / 1000 }

    func fail(_ text: String) {
        if trouble == nil { trouble = "\(text) at step \(world.steps)" }
    }

    func wait(_ steps: Int) {
        for _ in 0..<steps {
            let before = world
            for seat in world.blobs.indices where world.blobs[seat].buttons != sent[seat] {
                sent[seat] = world.blobs[seat].buttons
                presses.append((step: world.steps, seat: seat, buttons: sent[seat]))
            }
            world.step()
            for seat in seats where fell == nil && world.blobs[seat].respawn > before.blobs[seat].respawn {
                fell = "\(seat) fell at \(x(seat)), \(y(seat)), step \(world.steps)\n" + picture
            }
            watch?(world)
        }
    }

    /// Wait until something is so; note it if it never is.
    func until(_ what: String, _ most: Int = 900, _ done: () -> Bool) {
        guard trouble == nil else { return }
        for _ in 0..<most {
            if done() { return }
            wait(1)
        }
        if !done() { fail("waited for \(what)") }
    }

    /// The direction to press to come to rest at `target`.
    private func steer(_ seat: Int, _ target: Double) -> Int {
        let gap = target - x(seat)
        let v = Double(world.blobs[seat].vx) / 1000
        let grip = world.blobs[seat].grounded ? 0.014 : 0.006
        let stop = v * abs(v) / (2 * grip)
        let ahead = gap - stop
        if abs(ahead) < 0.06 { return 0 }
        return ahead > 0 ? World.right : World.left
    }

    /// Walk to `target`, stopping there.
    func go(_ seat: Int, _ target: Double, _ most: Int = 700) {
        guard trouble == nil else { return }
        for _ in 0..<most {
            if abs(x(seat) - target) < 0.13, world.blobs[seat].vx == 0 { world.hold(seat, 0); return }
            world.hold(seat, steer(seat, target))
            wait(1)
        }
        world.hold(seat, 0)
        fail("\(seat) could not walk to \(target), is at \(x(seat)), \(y(seat))")
    }

    /// Several walk at once.
    func goAll(_ targets: [(Int, Double)], _ most: Int = 900) {
        guard trouble == nil else { return }
        for _ in 0..<most {
            if targets.allSatisfy({ abs(x($0.0) - $0.1) < 0.13 && world.blobs[$0.0].vx == 0 }) { break }
            for (seat, target) in targets { world.hold(seat, steer(seat, target)) }
            wait(1)
        }
        for (seat, target) in targets {
            world.hold(seat, 0)
            if abs(x(seat) - target) > 0.2 { fail("\(seat) could not walk to \(target), is at \(x(seat)), \(y(seat))") }
        }
    }

    /// Jump from here and come down at `target`, on a floor at `height`.
    /// `rise` is how long to go straight up before steering.
    func leap(_ seat: Int, to target: Double, height: Double, rise: Int = 0) {
        guard trouble == nil else { return }
        let from = (x(seat), y(seat))
        for step in 0..<140 {
            let way = step < rise ? 0 : steer(seat, target)
            world.hold(seat, way | (step < 30 ? World.jump : 0))
            wait(1)
            if step > 8, world.blobs[seat].grounded, abs(y(seat) - height) < 0.02 { break }
            if step > 8, world.blobs[seat].grounded, step > 45 { break }
        }
        world.hold(seat, 0)
        if abs(y(seat) - height) > 0.02 { fail("\(seat) leapt from \(from) for \(target), \(height), is at \(x(seat)), \(y(seat))") }
        settle(seat)
    }

    /// Run at `edge` and jump from it.
    func runLeap(_ seat: Int, edge: Double, to target: Double, height: Double) {
        guard trouble == nil else { return }
        let way = target > x(seat) ? World.right : World.left
        for _ in 0..<400 {
            if way == World.right ? x(seat) >= edge : x(seat) <= edge { break }
            world.hold(seat, way)
            wait(1)
        }
        leap(seat, to: target, height: height)
    }

    func settle(_ seat: Int) {
        for _ in 0..<40 where world.blobs[seat].vx != 0 { wait(1) }
    }

    /// Everyone to the door, however they are standing, and stay.
    func home(_ most: Int = 900) {
        guard trouble == nil else { return }
        let door = Double(plan.door.midX) / 1000
        for step in 0..<most {
            if world.won { return }
            for seat in seats {
                let off = seats.count > 1 ? Double(seats.firstIndex(of: seat) ?? 0) * 0.2 - 0.4 : 0
                var buttons = steer(seat, door + off)
                // Somebody in the way: hop.
                if world.blobs[seat].vx == 0, buttons != 0, step % 40 > 20 { buttons |= World.jump }
                world.hold(seat, buttons)
            }
            wait(1)
        }
        fail("not everyone got home")
    }

    /// The level as text, with the blobs drawn in by number.
    var picture: String {
        var rows = plan.map.map { Array($0) }
        for (seat, blob) in world.blobs.enumerated() where blob.active {
            let row = (blob.box.bottom - 1) / 1000
            let column = blob.box.midX / 1000
            if rows.indices.contains(row), rows[row].indices.contains(column) { rows[row][column] = Character("\(seat)") }
        }
        return rows.map { String($0) }.joined(separator: "\n")
    }
}

/// How to finish each level, for any size of team.
enum StickTogetherScripts {
    static func play(_ run: StickTogetherRun) {
        switch run.world.level {
        case 0: offWeGo(run)
        case 1: holdItOpen(run)
        case 2: legUp(run)
        case 3: heave(run)
        case 4: allAboard(run)
        case 5: tiedTogether(run)
        case 6: tallOrder(run)
        case 7: leapfrog(run)
        case 8: dangle(run)
        case 9: ferry(run)
        case 10: squeezeIn(run)
        default: homeTogether(run)
        }
    }

    private static func offWeGo(_ r: StickTogetherRun) {
        for (order, seat) in r.seats.reversed().enumerated() {
            r.go(seat, 5.4)
            r.leap(seat, to: 7.5, height: 8)
            r.runLeap(seat, edge: 6.3, to: 3.7, height: 7)
            r.leap(seat, to: 2.4, height: 5, rise: 14)
            r.go(seat, 2.9)
            r.leap(seat, to: 5.6, height: 4)
            r.runLeap(seat, edge: 7.7, to: 10.6, height: 5)
            r.go(seat, 15.4 - Double(order) * 0.85)
        }
        r.home()
    }

    /// The one in front holds while the rest go over their head and through;
    /// then one of those holds.
    private static func holdItOpen(_ r: StickTogetherRun) {
        r.go(r.last, 6.5)
        r.until("the gate") { r.world.solid & 1 == 0 }
        let inside = Array(r.seats.dropLast().reversed())
        for (order, seat) in inside.enumerated() {
            r.go(seat, 5.3)
            r.leap(seat, to: 7.8, height: 8)
            // The last one in stops on the plate.
            r.go(seat, order == inside.count - 1 ? 11.5 : 15.4 - Double(order) * 0.85)
        }
        r.go(r.last, 10.5)
        r.leap(r.last, to: 12.5, height: 8)
        // The key's holder over the others' heads to the door, if they fill it.
        if r.team == 5 { r.leap(r.last, to: 13.7, height: 7.1) }
        r.home()
    }

    /// Climb onto somebody's head from the left.
    private static func mount(_ r: StickTogetherRun, _ seat: Int, at spot: Double, height: Double) {
        r.go(seat, spot - 1.4)
        r.leap(seat, to: spot, height: height)
    }

    private static func legUp(_ r: StickTogetherRun) {
        let climber = r.seats[r.team - 2]
        r.go(r.last, 7.5)
        mount(r, climber, at: 7.5, height: 8.1)
        r.leap(climber, to: 8.8, height: 6, rise: 12)
        r.go(climber, 12.5)
        r.go(climber, 9.2)
        r.leap(climber, to: 10.6, height: 4, rise: 8)
        r.go(climber, 15.4)
        r.until("the steps") { r.world.solid & 32 != 0 }
        followUp(r, right: [r.last], left: Array(r.seats.dropLast(2).reversed()), top: 6)
        r.home()
    }

    /// Everyone left below goes up by the steps that have appeared at 4 and 5.
    private static func followUp(_ r: StickTogetherRun, right: [Int], left: [Int], top: Double) {
        var order = 0
        for seat in right + left {
            if right.contains(seat) {
                r.go(seat, 6.6)
                r.leap(seat, to: 5.4, height: 7, rise: 16)
            } else {
                r.go(seat, 3.4)
                r.leap(seat, to: 4.6, height: 7, rise: 16)
            }
            r.go(seat, 5.6)
            r.leap(seat, to: 8.6, height: top)
            r.go(seat, 14.5 - Double(order) * 0.85)
            order += 1
        }
    }

    private static func heave(_ r: StickTogetherRun) {
        for _ in 0..<900 where r.world.blocks[0].x < 8000 {
            for seat in r.seats { r.world.hold(seat, StickTogetherWorld.right) }
            r.wait(1)
        }
        for seat in r.seats { r.world.hold(seat, 0) }
        r.wait(10)
        if r.world.blocks[0].x < 8000 { r.fail("the block did not move all the way") }
        for (order, seat) in r.seats.reversed().enumerated() {
            r.go(seat, 7.55)
            r.leap(seat, to: 8.8, height: 7, rise: 14)
            r.go(seat, 9.3)
            r.leap(seat, to: 10.8, height: 5, rise: 8)
            if order == 0 { fetch(r, seat, floor: 5) }
            r.go(seat, 15.4 - Double(order) * 0.85)
        }
        r.home()
    }

    /// The key on the shelf over 10 to 12, reached from its right-hand end.
    private static func fetch(_ r: StickTogetherRun, _ seat: Int, floor: Double) {
        r.go(seat, 13.6)
        r.leap(seat, to: 12.3, height: floor - 2, rise: 8)
        r.go(seat, 11.6)
        r.go(seat, 13.8)
        r.wait(40)
    }

    private static func allAboard(_ r: StickTogetherRun) {
        r.goAll(r.seats.reversed().enumerated().map { ($0.element, 8.5 - Double($0.offset) * 0.86) })
        r.until("the lift to rise") { r.world.lifts[0].along == 6000 }
        for (order, seat) in r.seats.reversed().enumerated() {
            if order == 0 { r.go(seat, 9.8); fetch(r, seat, floor: 4) }
            r.go(seat, 15.4 - Double(order) * 0.85)
        }
        r.home()
    }

    private static func tiedTogether(_ r: StickTogetherRun) {
        file(r, Array(r.seats.reversed()), starts(r) + [
            .init(4.75, 10), .init(5.56, 10), .init(8.42, 10), .init(9.23, 10), .init(10.1, 10), .init(11.2, 10),
            .init(12.5, 9), .init(13.5, 8), .init(14.5, 7), .init(12.2, 5, rise: 6), .init(11.4, 5),
            .init(8.6, 5), .init(8.2, 5), .init(7.78, 5), .init(7.4, 5), .init(4.6, 5), .init(3.75, 5), .init(2.92, 5), .init(2.1, 5), .init(1.26, 5), .init(0.42, 5),
        ])
        r.home()
    }

    /// A place to stand on the way.
    struct Stop {
        let x: Double
        let y: Double
        let rise: Int
        init(_ x: Double, _ y: Double, rise: Int = 0) {
            self.x = x
            self.y = y
            self.rise = rise
        }
    }

    /// The stops everyone is standing at when a level begins.
    private static func starts(_ r: StickTogetherRun) -> [Stop] {
        (0..<5).map { Stop(0.4 + Double($0) * 0.85, r.y(r.first)) }
    }

    /// A tied team goes along a route in single file, one stop at a time,
    /// the back ones closing up first so there is slack for the one in front.
    static func file(_ r: StickTogetherRun, _ order: [Int], _ route: [Stop]) {
        var at = order.map { seat in
            route.firstIndex { abs($0.x - r.x(seat)) < 0.3 && abs($0.y - r.y(seat)) < 0.1 } ?? 0
        }
        let rope = Double(r.plan.rope ?? 99_000) / 1000 - 0.1
        func far(_ a: Stop, _ b: Stop) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot() }
        while r.trouble == nil {
            let next = order.indices.reversed().first { place in
                let to = at[place] + 1
                guard to < route.count else { return false }
                if place > 0, to >= at[place - 1] { return false }
                // No room to stand there while the one in front is so close.
                if place > 0, route[to].y == route[at[place - 1]].y, abs(route[to].x - route[at[place - 1]].x) < 0.79 { return false }
                if place + 1 < order.count, far(route[to], route[at[place + 1]]) > rope { return false }
                return true
            }
            guard let place = next else {
                if at[0] < route.count - 1 { r.fail("the file stopped at \(at)") }
                return
            }
            let from = route[at[place]]
            let to = route[at[place] + 1]
            if from.y == to.y, abs(from.x - to.x) < 1.2 {
                r.go(order[place], to.x)
            } else {
                r.leap(order[place], to: to.x, height: to.y, rise: to.rise)
            }
            at[place] += 1
        }
    }

    private static func tallOrder(_ r: StickTogetherRun) {
        let climber: Int
        var middle: [Int] = []
        if r.team == 2 {
            climber = r.first
            r.go(r.last, 5.4)
            r.leap(r.last, to: 7.5, height: 8, rise: 10)
            r.go(climber, 5.4)
            r.leap(climber, to: 6.5, height: 8, rise: 10)
            r.leap(climber, to: 7.5, height: 7.1, rise: 8)
        } else {
            climber = r.seats[r.team - 3]
            middle = [r.seats[r.team - 2]]
            r.go(r.last, 7.5)
            mount(r, middle[0], at: 7.5, height: 8.1)
            mount(r, climber, at: 7.5, height: 7.2)
        }
        r.leap(climber, to: 8.8, height: 5, rise: 15)
        r.go(climber, 12.9)
        r.until("the steps") { r.world.solid & 32 != 0 }
        r.leap(climber, to: 11.6, height: 3, rise: 8)
        r.go(climber, 11.3)
        r.go(climber, 15.4)
        // Down off the pile first.
        if let top = middle.first {
            r.go(top, 6.3)
            r.wait(30)
        }
        followUp(r, right: middle + [r.last], left: Array(r.seats.dropLast(middle.isEmpty ? 2 : 3).reversed()), top: 5)
        r.home()
    }

    private static func leapfrog(_ r: StickTogetherRun) {
        let upper = Array(r.seats.prefix(r.team >= 4 ? 2 : 1))
        let lower = Array(r.seats.dropFirst(upper.count).reversed())
        for (order, seat) in lower.enumerated() { r.go(seat, 7.4 - Double(order) * 0.85) }
        for (order, seat) in upper.reversed().enumerated() {
            r.go(seat, 2.5)
            r.leap(seat, to: 3.5, height: 7, rise: 14)
            r.leap(seat, to: 1.7, height: 5, rise: 8)
            r.leap(seat, to: 4.6, height: 4)
            r.go(seat, order == upper.count - 1 ? 7.5 : 9.4)
        }
        r.until("the first gate") { r.world.solid & 1 == 0 }
        let spots = lower.count == 1 ? [10.5] : lower.count == 2 ? [11.5, 10.5] : [11.6, 10.65, 9.75]
        for (seat, spot) in zip(lower, spots) { r.go(seat, spot) }
        r.until("the second gate") { r.world.solid & 2 == 0 }
        for (order, seat) in upper.reversed().enumerated() { r.go(seat, 12.5 - Double(order) * 0.85) }
        r.until("the third gate") { r.world.solid & 4 == 0 }
        for (order, seat) in lower.enumerated() { r.go(seat, 15.5 - Double(order) * 0.85) }
        r.home()
    }

    private static func dangle(_ r: StickTogetherRun) {
        let order = Array(r.seats.reversed())
        file(r, order, starts(r) + [.init(4.8, 5), .init(5.75, 5), .init(6.57, 5)])
        // The front one steps up to the edge and over it.
        r.world.hold(order[0], StickTogetherWorld.right)
        r.until("the drop", 60) { r.x(order[0]) > 7.45 }
        r.world.hold(order[0], 0)
        r.go(order[1], 6.4)
        r.until("the key") { r.world.keyHolder == order[0] }
        r.wait(60)
        // The rest walk back, the far one first.
        for (place, seat) in r.seats.dropLast().enumerated() { r.go(seat, 0.4 + Double(place) * 0.85) }
        r.until("the haul") { r.world.blobs[order[0]].grounded }
        if abs(r.y(order[0]) - 5) > 0.01 { r.fail("not hauled up, at \(r.x(order[0])), \(r.y(order[0]))") }
        file(r, [order[0]], [.init(r.x(order[0]), 5)])
        r.go(order[0], Double(r.team) * 0.85 - 0.45)
        file(r, order, starts(r) + [.init(4.8, 5), .init(5.75, 5), .init(6.57, 5), .init(9.42, 5), .init(10.23, 5), .init(11.3, 5),
                                    .init(12.2, 5), .init(13.0, 5), .init(13.8, 5), .init(14.6, 5), .init(15.5, 5)])
        r.home()
    }

    /// Step onto the ferry while it waits, `off` tiles along it.
    private static func board(_ r: StickTogetherRun, _ riders: [(Int, Double)]) {
        r.until("the ferry") { r.world.lifts[0].along == 0 && r.world.lifts[0].pause > 50 }
        r.goAll(riders.map { ($0.0, 5 + $0.1) }, 58)
    }

    private static func ferry(_ r: StickTogetherRun) {
        var waiting = Array(r.seats.reversed())
        let low = waiting.removeFirst()
        let high = waiting.removeFirst()
        var landed = 0
        func off(_ seat: Int) {
            if r.x(seat) < 12.9 { r.until("the far side again") { r.world.lifts[0].along == 5000 && r.world.lifts[0].pause > 50 } }
            r.go(seat, 15.5 - Double(landed) * 0.85)
            landed += 1
        }
        r.go(low, 4.5)
        board(r, [(low, 1.5)])
        // A second trip's time to climb up: the ferry goes and comes back.
        r.go(high, 4.5)
        r.until("the ferry") { r.world.lifts[0].along == 0 && r.world.lifts[0].pause > 50 }
        r.leap(high, to: 6.5, height: 6.1)
        r.until("the key overhead") { r.x(high) > 8.6 }
        r.world.hold(high, StickTogetherWorld.jump)
        r.wait(20)
        r.world.hold(high, 0)
        r.until("the far side") { r.world.lifts[0].along == 5000 }
        if r.world.keyHolder != high { r.fail("missed the key") }
        for seat in [high, low].sorted(by: { r.x($0) > r.x($1) }) { off(seat) }
        while !waiting.isEmpty, r.trouble == nil {
            let crew = Array(waiting.prefix(2))
            waiting.removeFirst(crew.count)
            for (place, seat) in crew.enumerated() { r.go(seat, 4.5 - Double(place) * 0.85) }
            board(r, crew.enumerated().map { ($0.element, 1.9 - Double($0.offset) * 0.9) })
            r.until("the far side") { r.world.lifts[0].along == 5000 }
            for seat in crew { off(seat) }
        }
        r.home()
    }

    private static func squeezeIn(_ r: StickTogetherRun) {
        for _ in 0..<600 where !r.world.blocks[0].locked {
            for seat in r.seats { r.world.hold(seat, StickTogetherWorld.right) }
            r.wait(1)
        }
        for seat in r.seats { r.world.hold(seat, 0) }
        r.wait(10)
        r.until("the first gate") { r.world.solid & 1 == 0 }
        let floor = [12.5, 11.68, 10.86, 10.04]
        for (order, seat) in r.seats.reversed().enumerated() {
            r.go(seat, 6.5)
            r.leap(seat, to: 8.5, height: 8)
            if order == 0 {
                r.go(seat, 10.6)
                r.leap(seat, to: 11.5, height: 8)
            }
            if order < floor.count {
                r.go(seat, floor[order])
            } else {
                r.leap(seat, to: 10.04, height: 7.1)
            }
        }
        r.until("the second gate") { r.world.solid & 2 == 0 }
        r.home()
    }

    private static func homeTogether(_ r: StickTogetherRun) {
        file(r, Array(r.seats.reversed()), starts(r) + [
            .init(4.6, 9), .init(5.4, 9), .init(6.25, 9), .init(7.2, 9), .init(8.05, 9), .init(8.88, 9), .init(9.7, 9), .init(10.55, 9),
            .init(11.4, 9), .init(12.25, 9), .init(13.05, 9), .init(13.85, 9), .init(14.7, 9), .init(15.55, 9),
        ])
        r.until("the lift to rise") { r.world.lifts[0].along == 6000 }
        // At the top the back of the line is the front.
        file(r, r.seats, [
            .init(15.55, 3), .init(14.7, 3), .init(13.85, 3), .init(13.05, 3), .init(12.25, 3), .init(11.4, 3),
            .init(8.6, 3), .init(8.2, 3), .init(7.78, 3), .init(7.4, 3), .init(4.6, 3), .init(3.75, 3), .init(2.92, 3), .init(2.1, 3), .init(1.26, 3), .init(0.42, 3),
        ])
        r.home()
    }
}
