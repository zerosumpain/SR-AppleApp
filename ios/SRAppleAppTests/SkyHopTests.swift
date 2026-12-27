import XCTest
@testable import SRAppleApp

/// Sky Hop's course, physics and records: that the sky is the same for the
/// same seed, that there is always a fair way up it, and that a climb ends,
/// scores and is filed as it should be.
final class SkyHopTests: XCTestCase {
    private let seeds = (0..<300).map { UInt64($0) &* 0x9E37_79B9 &+ 11 }

    private func rows(_ seed: UInt64, to height: Double) -> [SkyHopRow] {
        var course = SkyHopCourse(seed: seed)
        var out: [SkyHopRow] = []
        while course.lastY < height { out.append(course.next()) }
        return out
    }

    /// Plays until the climb ends, or `seconds` pass, at sixty frames a second.
    private func climb(_ seed: UInt64, bare: Bool = false, seconds: Double) -> SkyHopRun {
        var run = SkyHopRun(seed: seed, bare: bare)
        while !run.isOver && run.time < seconds {
            _ = run.advance(steer: SkyHopPilot.steer(for: run), dt: 1.0 / 60)
        }
        return run
    }

    // MARK: The world

    func testTheWorldWraps() {
        XCTAssertEqual(SkyHopRules.wrap(10.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(SkyHopRules.wrap(-0.5), 9.5, accuracy: 1e-9)
        XCTAssertEqual(SkyHopRules.delta(from: 9, to: 1), 2, accuracy: 1e-9)
        XCTAssertEqual(SkyHopRules.delta(from: 1, to: 9), -2, accuracy: 1e-9)
    }

    func testSteeringOffOneSideComesBackOnTheOther() {
        var run = SkyHopRun(seed: 1)
        var before = run.hopper.x
        var wrapped = false
        for _ in 0..<60 {
            _ = run.advance(steer: 1, dt: 1.0 / 60)
            if run.hopper.x < before { wrapped = true }
            before = run.hopper.x
            XCTAssertTrue((0..<SkyHopRules.width).contains(run.hopper.x))
        }
        XCTAssertTrue(wrapped)
    }

    func testItHopsByItself() {
        var run = SkyHopRun(seed: 1, bare: true)
        var events: SkyHopEvents = []
        for _ in 0..<90 { events.formUnion(run.advance(steer: 0, dt: 1.0 / 60)) }
        XCTAssertTrue(events.contains(.bounced))
        XCTAssertGreaterThan(run.peak, 3.8)
        XCTAssertFalse(run.isOver)
    }

    func testAnOrdinaryBounceIsAsHighAsTheRulesSay() {
        var hopper = SkyHopper()
        var peak = 0.0
        while hopper.vy > 0 {
            hopper.vy -= SkyHopRules.gravity * SkyHopRules.step
            hopper.y += hopper.vy * SkyHopRules.step
            peak = max(peak, hopper.y)
        }
        XCTAssertEqual(peak, SkyHopRules.apex, accuracy: 0.08)
    }

    // MARK: The course

    func testTheSameSeedIsTheSameSky() {
        XCTAssertEqual(rows(7, to: 400), rows(7, to: 400))
        XCTAssertNotEqual(rows(7, to: 100), rows(8, to: 100))
    }

    /// Every row is inside one ordinary bounce of the last, up and across,
    /// even for a hopper that starts at full speed the wrong way.
    func testEveryRowCanBeReachedFromTheLast() {
        var checked = 0
        var tallest = 0.0
        var tightest = Double.infinity
        for seed in seeds {
            var last = SkyHopCourse.ground
            for row in rows(seed, to: 1500) {
                let p = row.platform
                XCTAssertTrue(p.onPath)
                XCTAssertNotEqual(p.kind, .crumbling, "the way up never breaks")
                let rise = p.y - last.y
                XCTAssertGreaterThan(rise, 1.6)
                tallest = max(tallest, rise)
                // The furthest apart the two can be, wherever they have slid.
                let apart = min(SkyHopRules.width / 2,
                                abs(SkyHopRules.delta(from: last.slide.middle, to: p.slide.middle)) + last.slide.sway + p.slide.sway
                                    + last.half + SkyHopRules.footing)
                tightest = min(tightest, SkyHopRules.reach(rise: rise) - max(0, apart - p.half))
                last = p
                checked += 1
            }
        }
        print("sky-hop reach: \(checked) rows over \(seeds.count) seeds, tallest gap \(tallest) of \(SkyHopRules.apex), least to spare across \(tightest)")
        XCTAssertLessThan(tallest, SkyHopRules.apex - 0.8)
        XCTAssertGreaterThan(tightest, 0.5)
    }

    func testPlatformsStayInsideTheWorld() {
        for seed in seeds.prefix(60) {
            for row in rows(seed, to: 800) {
                for p in [row.platform, row.extra].compactMap({ $0 }) {
                    XCTAssertGreaterThanOrEqual(p.slide.middle - p.slide.sway - p.half, 0)
                    XCTAssertLessThanOrEqual(p.slide.middle + p.slide.sway + p.half, SkyHopRules.width)
                }
            }
        }
    }

    /// No cloud hangs anywhere a hopper going up the ordinary way has to be.
    func testCloudsKeepClearOfTheWayUp() {
        var clouds = 0
        var closest = Double.infinity
        for seed in seeds {
            let all = rows(seed, to: 1500)
            for cloud in all.compactMap(\.cloud) {
                clouds += 1
                XCTAssertGreaterThan(cloud.y, SkyHopCourse.cloudsFrom, "clouds come later")
                let low = cloud.y - SkyHopRules.apex - 2 * SkyHopRules.hopperRadius - SkyHopRules.cloudRadius
                let near = all.map(\.platform).filter { $0.y > low && $0.y < cloud.y + 1 }
                XCTAssertFalse(near.isEmpty)
                for p in near {
                    XCTAssertEqual(p.slide.sway, 0)
                    let off = abs(SkyHopRules.delta(from: p.slide.middle, to: cloud.slide.middle))
                    closest = min(closest, off - cloud.slide.sway - p.half - SkyHopRules.footing
                                    - SkyHopRules.cloudRadius - SkyHopRules.hurtRadius)
                }
            }
        }
        print("sky-hop clouds: \(clouds) checked, least clear air \(closest)")
        XCTAssertGreaterThan(clouds, 1000)
        XCTAssertGreaterThan(closest, 0.3)
    }

    func testTheSkyGetsHarderAndEverythingTurnsUp() {
        let low = SkyHopCourse.gap(at: 0), high = SkyHopCourse.gap(at: 600)
        XCTAssertLessThan(low.upperBound, high.upperBound)
        XCTAssertGreaterThan(SkyHopCourse.half(at: 0), SkyHopCourse.half(at: 600))
        var kinds: [SkyHopPlatform.Kind] = []
        var powers = Set<SkyHopPower>()
        for seed in seeds.prefix(20) {
            for row in rows(seed, to: 600) {
                let laid = [row.platform, row.extra].compactMap { $0 }
                for p in laid where !kinds.contains(p.kind) { kinds.append(p.kind) }
                for p in laid where p.y < SkyHopCourse.movingFrom { XCTAssertNotEqual(p.kind, .moving) }
                for p in laid where p.y < SkyHopCourse.crumblingFrom { XCTAssertNotEqual(p.kind, .crumbling) }
                if let gift = row.gift { powers.insert(gift.power) }
            }
        }
        for kind in [SkyHopPlatform.Kind.solid, .moving, .crumbling, .springy] { XCTAssertTrue(kinds.contains(kind)) }
        XCTAssertEqual(powers, Set(SkyHopPower.allCases))
    }

    // MARK: Climbing

    /// The pilot, with nothing but the way up: no extras, stars or power-ups.
    func testThePilotClimbsTheBareWayUp() {
        let heights = seeds.prefix(60).map { climb($0, bare: true, seconds: 240).metres }.sorted()
        print("sky-hop bare pilot, 60 seeds, 240 s: least \(heights[0]) m, middle \(heights[30]) m, most \(heights[59]) m")
        XCTAssertGreaterThan(heights[0], 300)
    }

    func testThePilotClimbsTheRealSky() {
        let heights = seeds.prefix(60).map { climb($0, seconds: 240).metres }.sorted()
        print("sky-hop pilot, 60 seeds, 240 s: least \(heights[0]) m, middle \(heights[30]) m, most \(heights[59]) m")
        XCTAssertGreaterThan(heights[30], 400)
        XCTAssertGreaterThan(heights[0], 100)
    }

    func testTheCameraOnlyGoesUpAndTheDropEndsIt() {
        var run = SkyHopRun(seed: 3)
        for _ in 0..<1200 { _ = run.advance(steer: SkyHopPilot.steer(for: run), dt: 1.0 / 60) }
        XCTAssertGreaterThan(run.camera, 10)
        var camera = run.camera
        var events: SkyHopEvents = []
        var turn = 0
        // Away from everything: steer hard, one way and then the other.
        while !run.isOver && turn < 60 * 600 {
            events = run.advance(steer: (turn / 37) % 2 == 0 ? 1 : -1, dt: 1.0 / 60)
            XCTAssertGreaterThanOrEqual(run.camera, camera)
            camera = run.camera
            turn += 1
        }
        XCTAssertTrue(run.isOver)
        XCTAssertTrue(events.contains(.over))
        let score = run.score
        XCTAssertEqual(run.advance(steer: 1, dt: 1), [], "an ended climb stays ended")
        XCTAssertEqual(run.score, score)
    }

    func testTheScoreIsMetresPlusStars() {
        let run = climb(5, seconds: 90)
        XCTAssertGreaterThan(run.starsTaken, 0)
        XCTAssertEqual(run.score, run.metres + run.starsTaken * SkyHopRules.starPoints)
        XCTAssertEqual(run.metres, Int(run.peak))
    }

    /// Frames of any length give the same climb, so a slow phone is no easier.
    func testFrameRateMakesNoDifference() {
        var fast = SkyHopRun(seed: 9)
        var slow = SkyHopRun(seed: 9)
        for _ in 0..<800 { _ = fast.advance(steer: 0.4, dt: 1.0 / 128) }
        for _ in 0..<100 { _ = slow.advance(steer: 0.4, dt: 1.0 / 16) }
        XCTAssertEqual(fast.hopper.x, slow.hopper.x, accuracy: 0.2)
        XCTAssertEqual(fast.time, slow.time, accuracy: 0.02)
        XCTAssertEqual(fast.peak, slow.peak, accuracy: 0.2)
    }

    func testALongPauseIsNotMadeUpInOneGo() {
        var run = SkyHopRun(seed: 9)
        _ = run.advance(steer: 0, dt: 30)
        XCTAssertLessThanOrEqual(run.time, SkyHopRules.longestFrame + 1e-9)
    }

    /// Over many climbs every kind of thing happens, and a shield and a cloud
    /// each do what they say.
    func testEverythingThatCanHappenDoes() {
        var seen: SkyHopEvents = []
        var heights: [Int] = []
        for seed in seeds.prefix(60) {
            var run = SkyHopRun(seed: seed)
            // A clumsy player: the pilot's hands, but every two seconds or so
            // they hold on the wrong way for more than half a second.
            var frame = 0
            while !run.isOver && run.time < 240 {
                let clumsy = frame % 125 > 85
                let had = run.hopper
                let events = run.advance(steer: clumsy ? (frame / 125 % 2 == 0 ? 1 : -1) : SkyHopPilot.steer(for: run), dt: 1.0 / 60)
                if events.contains(.saved) {
                    XCTAssertTrue(had.shield || events.contains(.gift))
                    XCTAssertFalse(run.hopper.shield)
                    XCTAssertFalse(run.isOver)
                }
                if events.contains(.zapped) { XCTAssertTrue(run.hopper.zapped) }
                seen.formUnion(events)
                frame += 1
            }
            heights.append(run.metres)
        }
        heights.sort()
        print("sky-hop clumsy player, 60 seeds: least \(heights[0]) m, middle \(heights[30]) m, most \(heights[59]) m, zapped \(seen.contains(.zapped))")
        for event in [SkyHopEvents.bounced, .sprang, .crumbled, .star, .gift, .saved, .over] {
            XCTAssertTrue(seen.contains(event), "never saw \(event.rawValue)")
        }
    }

    // MARK: The day's sky

    func testTheDayIsLondons() {
        // 23:30 UTC on 30 June is already 1 July in London.
        XCTAssertEqual(SkyHopDaily.key(for: Date(timeIntervalSince1970: 1_782_862_200)), "2026-07-01")
        // In winter the two agree.
        XCTAssertEqual(SkyHopDaily.key(for: Date(timeIntervalSince1970: 1_798_414_200)), "2026-12-27")
    }

    /// Pinned: if this changes, phones on two versions of the app get
    /// different skies on the same day.
    func testTheDaysSeedNeverChanges() {
        XCTAssertEqual(SkyHopDaily.seed(for: "2026-12-27"), 13_461_934_784_303_786_432)
        XCTAssertNotEqual(SkyHopDaily.seed(for: "2026-12-27"), SkyHopDaily.seed(for: "2026-12-28"))
        let sky = rows(SkyHopDaily.seed(for: "2026-12-27"), to: 200)
        XCTAssertEqual(sky.count, 95)
        XCTAssertEqual(sky.last?.platform.slide.middle ?? 0, 2.4420227282500973, accuracy: 1e-6)
    }

    // MARK: Records

    func testRecordsKeepEachModesBest() {
        var records = SkyHopRecords()
        let first = records.record(mode: .today, day: "2026-12-27", score: 120, metres: 100, stars: 4, zapped: false)
        XCTAssertTrue(first.newBest)
        XCTAssertEqual(first.day, "2026-12-27")
        // Higher, but fewer points: the line moves, the best score does not.
        let second = records.record(mode: .today, day: "2026-12-27", score: 115, metres: 110, stars: 1, zapped: true)
        XCTAssertFalse(second.newBest)
        XCTAssertEqual(second.best, 120)
        XCTAssertEqual(records.marker(.today, day: "2026-12-27"), 110)
        XCTAssertNil(records.marker(.today, day: "2026-12-28"), "a new day, a new line")
        XCTAssertNil(records.marker(.endless, day: "2026-12-27"))
        XCTAssertNil(records.record(mode: .endless, day: "2026-12-27", score: 0, metres: 0, stars: 0, zapped: false).day)
        XCTAssertEqual(records.climbs, 3)
        XCTAssertEqual(records.stars, 5)
        XCTAssertEqual(records.days["2026-12-27"]?.climbs, 2)
    }

    func testOnlyTheLatestDaysAreKept() {
        var records = SkyHopRecords()
        for day in 1...31 {
            _ = records.record(mode: .today, day: String(format: "2026-12-%02d", day), score: day, metres: day, stars: 0, zapped: false)
        }
        XCTAssertEqual(records.days.count, SkyHopRecords.daysKept)
        XCTAssertNil(records.days["2026-12-01"])
        XCTAssertEqual(records.days["2026-12-31"]?.score, 31)
    }

    func testRecordsSurviveARoundTripAndAnOlderShape() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "sky-hop-tests"))
        defaults.removePersistentDomain(forName: "sky-hop-tests")
        let store = SkyHopRecordStore(defaults: defaults)
        XCTAssertEqual(store.load(), SkyHopRecords())
        var records = SkyHopRecords()
        records.steering = .touch
        records.mode = .endless
        _ = records.record(mode: .endless, day: "2026-12-27", score: 50, metres: 45, stars: 1, zapped: false)
        store.save(records)
        XCTAssertEqual(store.load(), records)
        defaults.removePersistentDomain(forName: "sky-hop-tests")

        let old = try JSONDecoder().decode(SkyHopRecords.self, from: Data(#"{"climbs": 4, "steering": "wings"}"#.utf8))
        XCTAssertEqual(old.climbs, 4)
        XCTAssertEqual(old.steering, .tilt)
        XCTAssertEqual(old.mode, .today)
    }

    // MARK: On the shelf

    func testItIsOnTheShelf() {
        XCTAssertEqual(GameCategory.of("sky-hop"), .quick)
        XCTAssertEqual(GamesTileMotif.of("sky-hop"), .steps)
        XCTAssertTrue(GamesPagePlan.newGames.contains("sky-hop"))
    }
}
