import XCTest
@testable import SRAppleApp

/// Stick Together's rules, its bodies (stacks, ropes, blocks, lifts) and the
/// running-on each phone does between the host's views. That every level can
/// be finished is `OfflineStickTogetherLevelsTests`.
final class OfflineStickTogetherTests: XCTestCase {
    private typealias Rules = StickTogetherRules
    private typealias World = StickTogetherWorld

    private func people(_ count: Int) -> [OfflinePlayer] {
        (0..<count).map { OfflinePlayer(id: "p\($0)", name: "Player \($0)") }
    }

    private func fresh(_ count: Int, now: Double = 0) -> (Rules.State, OfflineRNG) {
        var rng = OfflineRNG(seed: 5)
        let state = Rules.start(players: people(count), now: now, rng: &rng)
        return (state, rng)
    }

    private func level(_ name: String) -> Int {
        StickTogetherLevel.all.firstIndex { $0.name == name } ?? 0
    }

    // MARK: - The contract

    func testTheRulesPassTheAudit() {
        XCTAssertEqual(OfflineRulesAudit.problems(Rules.self), [])
        XCTAssertFalse(Rules.info.allows(1))
    }

    func testAWorldSurvivesTheWireAndABadOneIsRefused() throws {
        for index in StickTogetherLevel.all.indices {
            var world = World(level: index, players: 5)
            world.hold(2, World.right | World.jump)
            for _ in 0..<37 { world.step() }
            let data = try OfflineCoding.encode(world)
            XCTAssertEqual(try OfflineCoding.decode(World.self, from: data), world)
        }
        for bad in ["[]", "[0,1,2]", "[99,0,0,0,-1,0,0,2]", "[0,0,0,0,-1,0,0,900000]"] {
            XCTAssertThrowsError(try OfflineCoding.decode(World.self, from: Data(bad.utf8)), bad)
        }
    }

    func testAViewIsSmall() throws {
        var biggest = 0
        for index in StickTogetherLevel.all.indices {
            var (state, _) = fresh(5, now: 250_000)
            state.world = World(level: index, players: 5)
            for seat in 0..<5 { state.world.hold(seat, World.right | World.jump) }
            for _ in 0..<200 {
                state.world.step()
                biggest = max(biggest, try OfflineCoding.encode(Rules.view(of: state, for: "p4")).count)
            }
        }
        print("biggest five-player view: \(biggest) bytes")
        XCTAssertLessThan(biggest, 400)
        let hold = try OfflineCoding.encode(Rules.Action.hold(buttons: 7, number: 1234))
        XCTAssertLessThan(hold.count, 50)
    }

    func testTheSameButtonsMakeTheSameMatch() throws {
        func play() throws -> Rules.State {
            var (state, rng) = fresh(4)
            var dice = OfflineRNG(seed: 99)
            var numbers = [0, 0, 0, 0]
            for beat in 1...600 {
                let now = Double(beat) / 10
                let seat = dice.int(below: 4)
                numbers[seat] += 1
                try Rules.apply(.hold(buttons: dice.int(below: 8), number: numbers[seat]), by: "p\(seat)", to: &state, now: now - 0.03, rng: &rng)
                Rules.tick(&state, now: now, rng: &rng)
            }
            return state
        }
        XCTAssertEqual(try play(), try play())
    }

    // MARK: - Time

    func testATickIsWorthSixStepsAndTwiceIsWorthNoMore() throws {
        var (state, rng) = fresh(3, now: 100)
        try Rules.apply(.hold(buttons: World.right, number: 1), by: "p2", to: &state, now: 100, rng: &rng)
        Rules.tick(&state, now: 100.1, rng: &rng)
        XCTAssertEqual(Double(state.world.steps), 6, accuracy: 1)
        for beat in 2...80 {
            Rules.tick(&state, now: 100 + Double(beat) * 0.1003, rng: &rng)
            let once = state
            Rules.tick(&state, now: 100 + Double(beat) * 0.1003, rng: &rng)
            XCTAssertEqual(state, once)
        }
        XCTAssertEqual(Double(state.world.steps), 481, accuracy: 2)
    }

    /// The host locked their phone for a minute: nobody is thrown out for
    /// being quiet, and the level has not been running behind their backs.
    func testTheHostsAppGoingAwayIsNotPlayedThrough() throws {
        var (state, rng) = fresh(2)
        for beat in 1...40 {
            for seat in 0..<2 { try Rules.apply(.hold(buttons: 0, number: 0), by: "p\(seat)", to: &state, now: Double(beat) / 10, rng: &rng) }
            Rules.tick(&state, now: Double(beat) / 10, rng: &rng)
        }
        let steps = state.world.steps
        Rules.tick(&state, now: 64, rng: &rng)
        XCTAssertLessThanOrEqual(state.world.steps - steps, Rules.longestCatchUp)
        XCTAssertEqual(state.world.team, 2)
        let once = state
        Rules.tick(&state, now: 64, rng: &rng)
        XCTAssertEqual(state, once)
        Rules.tick(&state, now: 64.1, rng: &rng)
        XCTAssertEqual(Double(state.world.steps - once.world.steps), 6, accuracy: 1)
    }

    // MARK: - Phones that go quiet, and players who go

    func testAStalledPhoneIsTakenOutAndComesBack() throws {
        var (state, rng) = fresh(3)
        try Rules.apply(.hold(buttons: World.right, number: 1), by: "p2", to: &state, now: 0.1, rng: &rng)
        func beat(_ range: ClosedRange<Int>) throws {
            for step in range {
                let now = Double(step) / 10
                for seat in 0..<2 { try Rules.apply(.hold(buttons: 0, number: 0), by: "p\(seat)", to: &state, now: now, rng: &rng) }
                Rules.tick(&state, now: now, rng: &rng)
            }
        }
        try beat(1...85)
        XCTAssertEqual(state.world.team, 3, "patient at first")
        try beat(86...100)
        XCTAssertTrue(state.world.blobs[2].away)
        XCTAssertEqual(state.world.blobs[2].buttons, 0, "it does not go on running")
        XCTAssertEqual(state.world.team, 2)
        // It speaks: back in the level, with the buttons it says it holds.
        try Rules.apply(.hold(buttons: World.left, number: 1), by: "p2", to: &state, now: 10.1, rng: &rng)
        XCTAssertFalse(state.world.blobs[2].away)
        XCTAssertEqual(state.world.blobs[2].buttons, World.left)
        try beat(102...115)
        XCTAssertTrue(state.world.blobs[2].active)
    }

    func testAPlayerLeavingMidLevelMakesEverybodyFewer() {
        var (state, rng) = fresh(3)
        let heave = level("Heave")
        state.world = World(level: heave, players: 3)
        let run = StickTogetherRun(level: heave, seats: [1, 2], of: 3)
        // Two of three cannot shift it.
        run.goAll([(2, 5.6), (1, 4.8)])
        for seat in 1...2 { run.world.hold(seat, World.right) }
        run.wait(60)
        XCTAssertEqual(run.world.blocks[0].x, 6000)
        XCTAssertEqual(run.world.pushers(0, run.world.plan), 2)
        state.world = run.world
        state.epoch = -state.world.steps * 1000 / 60
        Rules.playerLeft("p0", state: &state, now: 0.02, rng: &rng)
        XCTAssertEqual(state.world.team, 2)
        for beat in 1...10 { Rules.tick(&state, now: 0.02 + Double(beat) / 10, rng: &rng) }
        XCTAssertGreaterThan(state.world.blocks[0].x, 6500, "now two is everybody")
        XCTAssertEqual(Rules.standings(state).count, 3, "the one who left is still in the table")
    }

    func testTheKeyPassesOnWhenItsHolderGoes() {
        var world = World(level: 0, players: 3)
        world.keyHolder = 1
        world.setAway(1, true)
        XCTAssertEqual(world.keyHolder, 0)
    }

    func testEveryPhoneSilentPausesTheLevel() {
        var (state, rng) = fresh(2)
        for beat in 1...300 { Rules.tick(&state, now: Double(beat) / 10, rng: &rng) }
        XCTAssertEqual(state.world.team, 0)
        XCTAssertLessThan(state.world.steps, 600, "the clock stopped when the last one went")
    }

    // MARK: - From level to level

    /// A whole level through the rules, from what the phones would send.
    func testAScriptedLevelIsClearedThroughTheRules() throws {
        for count in 2...5 {
            let run = StickTogetherRun(level: 0, seats: Array(0..<count), of: count)
            StickTogetherScripts.play(run)
            XCTAssertTrue(run.world.won)
            var (state, rng) = fresh(count)
            var numbers = Array(repeating: 0, count: count)
            var beat = 0
            func tick(to now: Double) throws {
                while Double(beat + 1) / 10 <= now {
                    beat += 1
                    for seat in 0..<count where beat % 12 == 0 {
                        try Rules.apply(.hold(buttons: state.world.blobs[seat].buttons, number: numbers[seat]), by: "p\(seat)", to: &state, now: Double(beat) / 10, rng: &rng)
                    }
                    Rules.tick(&state, now: Double(beat) / 10, rng: &rng)
                }
            }
            for press in run.presses {
                let now = (Double(press.step) + 0.3) / 60
                try tick(to: now)
                numbers[press.seat] += 1
                try Rules.apply(.hold(buttons: press.buttons, number: numbers[press.seat]), by: "p\(press.seat)", to: &state, now: now, rng: &rng)
            }
            let end = Double(run.world.steps) / 60 + 0.2
            try tick(to: end)
            XCTAssertEqual(state.phase, .cleared, "\(count) players")
            XCTAssertEqual(state.world, run.world, "the host's world is the script's, step for step")
            XCTAssertEqual(state.cleared, 1)
            try tick(to: end + Rules.clearedPause + 0.2)
            XCTAssertEqual(state.phase, .playing)
            XCTAssertEqual(state.world.level, 1)
        }
    }

    func testVotesStartALevelAgainOrSkipIt() throws {
        var (state, rng) = fresh(3)
        XCTAssertEqual([2, 3, 4, 5].map(Rules.votesNeeded), [2, 2, 3, 3])
        XCTAssertThrowsError(try Rules.apply(.vote(.skip, level: 0), by: "p0", to: &state, now: 1, rng: &rng)) { error in
            XCTAssertTrue(((error as? OfflineRefusal)?.reason ?? "").contains("longer"))
        }
        try Rules.apply(.hold(buttons: World.right, number: 1), by: "p2", to: &state, now: 1, rng: &rng)
        try Rules.apply(.vote(.restart, level: 0), by: "p0", to: &state, now: 2, rng: &rng)
        XCTAssertGreaterThan(state.world.steps, 60, "one vote of three is not enough")
        try Rules.apply(.vote(nil, level: 0), by: "p0", to: &state, now: 2.1, rng: &rng)
        try Rules.apply(.vote(.restart, level: 0), by: "p1", to: &state, now: 2.2, rng: &rng)
        XCTAssertGreaterThan(state.world.steps, 60, "a vote can be taken back")
        try Rules.apply(.vote(.restart, level: 0), by: "p0", to: &state, now: 2.3, rng: &rng)
        XCTAssertEqual(state.world.steps, 0)
        XCTAssertEqual(state.votes, [nil, nil, nil])
        XCTAssertGreaterThan(state.before, 100, "the time still counts")

        var now = 2.3
        while !state.canSkip {
            now += 0.1
            for seat in 0..<3 { try Rules.apply(.hold(buttons: 0, number: 1), by: "p\(seat)", to: &state, now: now, rng: &rng) }
        }
        XCTAssertEqual(now, Rules.skipAfter, accuracy: 0.5)
        try Rules.apply(.vote(.skip, level: 0), by: "p0", to: &state, now: now, rng: &rng)
        try Rules.apply(.vote(.skip, level: 0), by: "p1", to: &state, now: now, rng: &rng)
        XCTAssertEqual(state.world.level, 1)
        XCTAssertEqual(state.cleared, 0)
        XCTAssertEqual(state.skipped, 1)
        XCTAssertFalse(state.canSkip)
        // A vote for the level just gone is not one for this.
        try Rules.apply(.vote(.skip, level: 0), by: "p2", to: &state, now: now, rng: &rng)
        XCTAssertEqual(state.votes, [nil, nil, nil])
    }

    /// Through the room, as phones do it: all twelve levels, some cleared
    /// and some skipped, to a table with everybody first.
    func testAWholeMatchThroughTheRoom() throws {
        let host = OfflinePlayer(id: "p0", name: "Ann")
        var room = OfflineRoom(host: host, roomName: "Test", games: [OfflineGameEntry(Rules.self)])
        for seat in 1...2 { try room.join(OfflinePlayer(id: "p\(seat)", name: "P\(seat)"), version: OfflineEnvelope.version) }
        try room.choose("stick-together")
        try room.start(seed: 3, now: 0)
        var now = 0.0
        func act(_ action: Rules.Action, _ seat: Int) throws {
            try room.act(OfflineCoding.encode(action), by: "p\(seat)", match: 1, now: now)
        }
        func view() throws -> Rules.PlayerView {
            try OfflineCoding.decode(Rules.PlayerView.self, from: XCTUnwrap(room.currentView(for: "p1")))
        }
        XCTAssertEqual(try view().seat, 1)
        var beats = 0
        while room.phase == .playing, beats < 12 * 900 {
            beats += 1
            now += 0.1
            if beats % 10 == 0 { for seat in 0..<3 where room.phase == .playing { try act(.hold(buttons: 0, number: 0), seat) } }
            room.tick(now: now)
            guard room.phase == .playing, beats % 10 == 0 else { continue }
            let seen = try view()
            if seen.canSkip, seen.phase == .playing {
                for seat in 0..<2 { try act(.vote(.skip, level: seen.world.level), seat) }
            }
        }
        XCTAssertEqual(room.phase, .finished)
        let table = try XCTUnwrap(room.standings)
        XCTAssertEqual(table.map(\.rank), [1, 1, 1])
        XCTAssertEqual(table.map(\.score), [0, 0, 0])
        XCTAssertTrue((table[0].detail ?? "").hasPrefix("0 of 12 levels in 15:"), table[0].detail ?? "")
    }

    // MARK: - Heads

    /// Three high, and the one at the bottom goes for a walk and a jump.
    func testATowerStaysTogetherWhenItsBottomWalksAndJumps() {
        let run = StickTogetherRun(level: level("Tall Order"), seats: [0, 1, 2], of: 3)
        run.go(2, 5.0)
        run.go(1, 3.6)
        run.leap(1, to: 5.0, height: 8.1)
        run.go(0, 3.6)
        run.leap(0, to: 5.0, height: 7.2)
        XCTAssertNil(run.trouble)
        run.wait(20)
        let gaps = (run.world.blobs[1].x - run.world.blobs[2].x, run.world.blobs[0].x - run.world.blobs[1].x)
        func check(_ what: String) {
            let blobs = run.world.blobs
            XCTAssertEqual(blobs[1].x - blobs[2].x, gaps.0, what)
            XCTAssertEqual(blobs[0].x - blobs[1].x, gaps.1, what)
            XCTAssertEqual(blobs[1].box.bottom, blobs[2].y, what)
            XCTAssertEqual(blobs[0].box.bottom, blobs[1].y, what)
        }
        run.world.hold(2, World.left)
        for _ in 0..<40 { run.wait(1); check("walking left") }
        run.world.hold(2, World.right)
        for _ in 0..<40 { run.wait(1); check("turning round") }
        run.world.hold(2, 0)
        run.wait(20)
        let floor = run.world.blobs[2].y
        run.world.hold(2, World.jump)
        var top = floor
        for _ in 0..<70 { run.wait(1); check("jumping"); top = min(top, run.world.blobs[2].y) }
        XCTAssertLessThan(top, floor - 2000, "it carries them up")
        XCTAssertEqual(run.world.blobs[2].y, floor)
    }

    // MARK: - The rope

    func testAFriendHangsStillAndDoesNotSwingForEver() {
        let run = StickTogetherRun(level: level("Dangle"), seats: [0, 1], of: 2)
        run.go(1, 6.5)
        run.go(0, 5.6)
        run.world.hold(1, World.right)
        run.until("the drop", 60) { run.x(1) > 7.45 }
        run.world.hold(1, 0)
        run.wait(240)
        let resting = run.world.blobs[1]
        XCTAssertFalse(resting.grounded)
        XCTAssertGreaterThan(resting.y, 7000, "well down the shaft")
        XCTAssertEqual(run.world.blobs[0].box.bottom, 5000, "the one holding has not been pulled off")
        let holder = run.world.blobs[0].x
        for _ in 0..<240 {
            run.wait(1)
            XCTAssertLessThanOrEqual(abs(run.world.blobs[1].x - resting.x), 4)
            XCTAssertLessThanOrEqual(abs(run.world.blobs[1].y - resting.y), 14)
            XCTAssertEqual(run.world.blobs[0].x, holder)
        }
    }

    func testTwoPullingApartGoNowhereAndOnePullsTheOtherAlong() {
        let run = StickTogetherRun(level: level("Dangle"), seats: [0, 1], of: 2)
        run.world.hold(1, World.right)
        run.world.hold(0, World.left)
        run.wait(120)
        let still = run.world
        XCTAssertLessThanOrEqual(still.blobs[1].x - still.blobs[0].x, 3802)
        run.wait(60)
        XCTAssertEqual(run.world.blobs[0].x, still.blobs[0].x)
        // Now the first lets go, and is towed.
        run.world.hold(0, 0)
        run.wait(20)
        XCTAssertGreaterThan(run.world.blobs[0].x, still.blobs[0].x + 300)
    }

    /// Five people mashing buttons on every level: nobody is ever inside a
    /// wall or going at an impossible speed. A rope can be a little long
    /// while somebody is jammed in the way, and is right again once they stop.
    func testNothingBreaksUnderMashing() {
        for index in StickTogetherLevel.all.indices {
            for seed in 1...4 {
                var dice = OfflineRNG(seed: UInt64(seed * 100 + index))
                var world = World(level: index, players: 2 + (seed % 4))
                let plan = world.plan
                for step in 0..<2400 {
                    if step % 7 == 0 {
                        let seat = dice.int(below: world.blobs.count)
                        // Mostly rightwards, or nobody gets anywhere.
                        world.hold(seat, dice.pick([2, 2, 6, 6, 6, 1, 5, 4, 0]) ?? 0)
                    }
                    if step % 500 == 499 { world.setAway(dice.int(below: world.blobs.count), dice.chance(0.5)) }
                    let before = world
                    world.step()
                    if world.won { break }
                    for (seat, blob) in world.blobs.enumerated() where blob.active && before.blobs[seat].active {
                        let old = before.blobs[seat]
                        XCTAssertLessThan(abs(blob.x - old.x), 1000, "level \(index + 1) step \(step)")
                        XCTAssertLessThan(abs(blob.y - old.y), 1000, "level \(index + 1) step \(step)")
                        let box = blob.box
                        for row in max(0, box.y / 1000)...max(0, (box.bottom - 1) / 1000) {
                            for column in (box.x / 1000)...((box.right - 1) / 1000) where world.isSolid(plan.tile(column, row)) {
                                XCTFail("level \(index + 1) seed \(seed) step \(step): \(seat) is inside a wall at \(column), \(row)")
                                return
                            }
                        }
                    }
                    if let rope = plan.rope {
                        for (a, b) in world.ropeLinks() where step > 200 {
                            let dx = Double(world.blobs[a].x - world.blobs[b].x)
                            let dy = Double(world.blobs[a].y - world.blobs[b].y)
                            XCTAssertLessThan((dx * dx + dy * dy).squareRoot(), Double(rope) + 1500, "level \(index + 1) seed \(seed) step \(step)")
                        }
                    }
                }
                for seat in world.blobs.indices { world.hold(seat, 0) }
                for _ in 0..<240 { world.step() }
                guard let rope = plan.rope, !world.won else { continue }
                for (a, b) in world.ropeLinks() {
                    let dx = Double(world.blobs[a].x - world.blobs[b].x)
                    let dy = Double(world.blobs[a].y - world.blobs[b].y)
                    XCTAssertLessThan((dx * dx + dy * dy).squareRoot(), Double(rope) + 60, "level \(index + 1) seed \(seed), at rest")
                }
            }
        }
    }

    // MARK: - A tap, a fall

    func testAQuickTapIsStillAJump() {
        var world = World(level: 0, players: 2)
        world.hold(1, World.jump)
        world.hold(1, 0)
        let floor = world.blobs[1].y
        var top = floor
        for _ in 0..<60 { world.step(); top = min(top, world.blobs[1].y) }
        XCTAssertLessThan(top, floor - 700)
        XCTAssertGreaterThan(top, floor - 1800, "but a small one")
        XCTAssertEqual(world.blobs[1].y, floor)
    }

    func testFallingInTheGooBringsYouBack() {
        let run = StickTogetherRun(level: level("The Ferry"), seats: [0, 1], of: 2)
        run.world.lifts[0].along = 5000
        run.world.lifts[0].pause = 500
        run.world.hold(1, World.right)
        run.until("the fall", 200) { run.world.blobs[1].respawn > 0 }
        run.world.hold(1, 0)
        XCTAssertNil(run.trouble)
        run.wait(World.respawnPause + 5)
        XCTAssertEqual(run.world.blobs[1].x, World.startBox(1, in: run.plan).x)
        XCTAssertTrue(run.world.blobs[1].grounded)
    }

    // MARK: - Between the host's views

    /// A phone 60 ms from the host each way, running round and jumping. Its
    /// own blob answers at once, and the host's corrections to it are small.
    func testAPhoneRunsAheadOfTheHostAndIsHardlyEverCorrected() throws {
        var (state, rng) = fresh(3)
        var phone = StickTogetherPredictor()
        var dice = OfflineRNG(seed: 12)
        let delay = 0.06
        var toHost: [(at: Double, action: Rules.Action)] = []
        var toPhone: [(at: Double, view: Rules.PlayerView)] = [(delay, Rules.view(of: state, for: "p2"))]
        var worst = 0.0
        var worstLate = 0.0
        var buttons = 0
        var sentView = Rules.view(of: state, for: "p2")
        for frame in 1...3000 {
            let now = Double(frame) / 60
            while let first = toHost.first, first.at <= now {
                try Rules.apply(first.action, by: "p2", to: &state, now: first.at, rng: &rng)
                toHost.removeFirst()
                let view = Rules.view(of: state, for: "p2")
                if view != sentView { sentView = view; toPhone.append((first.at + delay, view)) }
            }
            if frame % 6 == 0 {
                for seat in 0..<2 { try Rules.apply(.hold(buttons: 0, number: 0), by: "p\(seat)", to: &state, now: now, rng: &rng) }
                Rules.tick(&state, now: now, rng: &rng)
                let view = Rules.view(of: state, for: "p2")
                if view != sentView { sentView = view; toPhone.append((now + delay, view)) }
            }
            while let first = toPhone.first, first.at <= now {
                phone.hear(first.view, now: now)
                toPhone.removeFirst()
                if let drift = phone.drift.last, let blob = phone.world?.blobs[2], blob.active {
                    let off = abs(drift.x) + abs(drift.y)
                    if frame > 600 { worstLate = max(worstLate, off) }
                    worst = max(worst, off)
                }
            }
            phone.advance(to: now)
            if frame % 23 == 0, phone.world != nil {
                buttons = dice.pick([World.right, World.left, World.right | World.jump, World.left | World.jump, 0]) ?? 0
                let was = phone.world?.blobs[2]
                let number = phone.press(buttons, now: now)
                toHost.append((now + delay, .hold(buttons: buttons, number: number)))
                if buttons & World.jump != 0, was?.grounded == true, (was?.buttons ?? 0) & World.jump == 0 {
                    var soon = phone
                    soon.advance(to: now + 2.5 / 60)
                    // Its buffer is spent: it has jumped (perhaps into a ledge just overhead).
                    XCTAssertEqual(soon.world?.blobs[2].buffer, 0, "off the ground within two steps")
                }
            }
        }
        print("a phone 60 ms away: worst correction \(Int(worst)), once settled \(Int(worstLate)) thousandths of a tile; lead \(phone.lead)")
        XCTAssertGreaterThan(phone.lead, 2)
        XCTAssertLessThan(worstLate, 700)

        // Everybody still for a while: the phone and the host agree exactly.
        try Rules.apply(.hold(buttons: 0, number: 100_000), by: "p2", to: &state, now: 50.1, rng: &rng)
        Rules.tick(&state, now: 52, rng: &rng)
        phone.hear(Rules.view(of: state, for: "p2"), now: 52.06)
        for frame in 1...60 { phone.advance(to: 52.06 + Double(frame) / 60) }
        Rules.tick(&state, now: 53, rng: &rng)
        XCTAssertEqual(phone.world?.blobs.map(\.x), state.world.blobs.map(\.x))
        XCTAssertEqual(phone.drift.map { Int(abs($0.x) + abs($0.y)) }, [0, 0, 0])
    }

    func testAPhoneThatHearsNothingWaits() {
        var (state, rng) = fresh(2)
        Rules.tick(&state, now: 1, rng: &rng)
        var phone = StickTogetherPredictor()
        phone.advance(to: 1)
        XCTAssertEqual(phone.places, [])
        phone.hear(Rules.view(of: state, for: nil), now: 1.02)
        for frame in 0..<600 { phone.advance(to: 1.02 + Double(frame) / 60) }
        XCTAssertEqual(phone.world?.steps, state.world.steps + StickTogetherPredictor.furthest)
        // And a mash of buttons with nobody listening does not pile up.
        for _ in 0..<500 { _ = phone.press(World.jump, now: 5) }
        phone.hear(Rules.view(of: state, for: "p0"), now: 11)
        XCTAssertEqual(phone.places.count, 2)
    }

    func testThePadReadsMoreThanOneFinger() {
        func down(_ xs: [Double]) -> Int { StickTogetherPad.buttons(at: xs, width: 350) }
        XCTAssertEqual(down([]), 0)
        XCTAssertEqual(down([10]), World.left)
        XCTAssertEqual(down([150]), World.right)
        XCTAssertEqual(down([150, 300]), World.right | World.jump)
        XCTAssertEqual(down([-5]), World.left, "a thumb that slid off the edge")
        XCTAssertEqual(StickTogetherPad.buttons(at: [10], width: 0), 0)
    }

    func testCarryingOnJumpsOnceAndOnlyFromTheStart() throws {
        var (state, rng) = fresh(2)
        try Rules.apply(.carryOn(level: 99), by: "p0", to: &state, now: 1, rng: &rng)
        XCTAssertEqual(state.world.level, 0)
        try Rules.apply(.carryOn(level: 5), by: "p0", to: &state, now: 2, rng: &rng)
        XCTAssertEqual(state.world.level, 5)
        XCTAssertFalse(state.canSkip)
        try Rules.apply(.carryOn(level: 8), by: "p1", to: &state, now: 3, rng: &rng)
        XCTAssertEqual(state.world.level, 5, "the second phone's press does nothing")
    }

    func testATeamIsNotATie() {
        let (state, _) = fresh(2)
        let words = OfflineShell.teamWords(Rules.standings(state))
        XCTAssertEqual(words.headline, "You did it together")
        XCTAssertTrue(words.strap.hasPrefix("0 of 12 levels"), words.strap)
        XCTAssertTrue(OfflineShell.teamGames.contains(Rules.info.id))
    }

    /// Everything a phone does in a second, timed loosely: a guard against a
    /// step becoming dear, not a benchmark.
    func testAStepIsCheap() {
        var world = World(level: level("Home Together"), players: 5)
        for seat in 0..<5 { world.hold(seat, World.right) }
        let began = ProcessInfo.processInfo.systemUptime
        for _ in 0..<1000 { world.step() }
        let each = (ProcessInfo.processInfo.systemUptime - began) * 1000
        print("a five-player rope step (debug build): \(Int(each)) µs")
        XCTAssertLessThan(each, 5000)
    }
}
