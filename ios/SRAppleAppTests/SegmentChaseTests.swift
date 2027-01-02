import XCTest
@testable import SRAppleApp

/// A best, chased. All the ground here is invented.
final class SegmentChaseTests: XCTestCase {
    private let lat0 = 50.0
    private func lat(_ m: Double) -> Double { lat0 + m / 111_320 }
    private func lon(_ m: Double) -> Double { m / (111_320 * cos(lat0 * .pi / 180)) }

    /// A kilometre due north, ten minutes at its best: the first half quick and the second, uphill, slow.
    private func hill(id: Int = 1, from: Double = 100, metres: Double = 1000) -> LiveSegment {
        let line = stride(from: 0.0, through: metres, by: metres / 50).map { m -> [Double] in
            let half = metres / 2
            return [lat(from + m), 0, m, m <= half ? m / half * 200 : 200 + (m - half) / half * 400]
        }
        return LiveSegment(id: id, name: "one.two.three", metres: metres, climbM: 40, efforts: 4, best: .init(seconds: 600, bpm: 120), usual: 660, line: line)
    }

    private func chase(_ segments: [LiveSegment]) -> SegmentChase {
        var c = SegmentChase()
        c.take(segments, lat: lat(0), lon: 0)
        return c
    }

    /// Walks north, `slower` than the best by that much throughout, from 60 m short of it.
    private func walk(_ c: inout SegmentChase, _ s: LiveSegment, slower: Double, to: Double) -> (events: [SegmentChase.Event], at: Double) {
        var events: [SegmentChase.Event] = [], at = 0.0
        for m in stride(from: 40.0, to: 100, by: 10) { at += 5; events += c.add(lat: lat(m), lon: 0, at: at) }
        let began = at + 5
        for m in stride(from: 0.0, through: to, by: 10) {
            at = began + s.bestAt(m) * slower
            events += c.add(lat: lat(100 + m), lon: lon(m.truncatingRemainder(dividingBy: 20) == 0 ? 6 : -6), at: at)
        }
        return (events, at)
    }

    func testAWayBehindIsMeasuredWhereTheBestWas() throws {
        let s = hill()
        var c = chase([s])
        let out = walk(&c, s, slower: 1.1, to: 500)
        XCTAssertEqual(out.events, [.began(s)])
        let now = try XCTUnwrap(c.standing(at: out.at, speed: 2))
        XCTAssertNil(now.ahead)
        // 10% slow over the 200 s to halfway is twenty behind.
        XCTAssertEqual(now.gap ?? 0, 20, accuracy: 6)
        XCTAssertEqual(now.left, 500, accuracy: 15)
        // 400 s of it to come: 440 at this rate, in the 380 there are.
        XCTAssertEqual(now.quicker ?? 0, 0.16, accuracy: 0.06)
        XCTAssertNotEqual(now.hope, .gone)
    }

    func testABestAndAMiss() throws {
        for (slower, best) in [(0.95, true), (1.1, false)] {
            let s = hill()
            var c = chase([s])
            let out = walk(&c, s, slower: slower, to: 1000)
            guard case .ended(let which, _, let off)? = out.events.last else { return XCTFail("never ended") }
            XCTAssertEqual(off, (slower - 1) * 600, accuracy: 8)
            XCTAssertEqual(which.id, 1)
            XCTAssertEqual(off < 0, best)
            XCTAssertEqual(out.events.last?.cue.kind, best ? .best : .chase)
            XCTAssertNil(c.standing(at: out.at, speed: 2), "nothing else is about")
        }
    }

    func testGoneWhenTheTimeIsUp() throws {
        let s = hill()
        var c = chase([s])
        let out = walk(&c, s, slower: 2, to: 800)
        let now = try XCTUnwrap(c.standing(at: out.at, speed: 1))
        XCTAssertEqual(now.hope, .gone)
        XCTAssertNil(now.ask)
    }

    func testItHasToBeGoneTheRightWay() {
        var c = chase([hill()])
        var events: [SegmentChase.Event] = []
        for (i, m) in stride(from: 300.0, through: 0, by: -10).enumerated() { events += c.add(lat: lat(m), lon: 0, at: Double(i) * 5) }
        XCTAssertTrue(events.isEmpty)
        XCTAssertNil(c.standing(at: 200, speed: 2), "it's behind, and being walked away from")
    }

    func testLeavingItEndsItAndSaysNothing() {
        let s = hill()
        var c = chase([s])
        let out = walk(&c, s, slower: 1, to: 300)
        var events: [SegmentChase.Event] = []
        for i in 1...12 { events += c.add(lat: lat(400), lon: lon(Double(i) * 20), at: out.at + Double(i) * 6) }
        XCTAssertTrue(events.isEmpty)
        XCTAssertNil(c.standing(at: out.at + 80, speed: 2)?.gap)
    }

    func testOneToCome() throws {
        var c = chase([hill()])
        _ = c.add(lat: lat(-200), lon: 0, at: 0)
        _ = c.add(lat: lat(-190), lon: 0, at: 5)
        let now = try XCTUnwrap(c.standing(at: 5, speed: 1.5))
        XCTAssertEqual(now.ahead ?? 0, 290, accuracy: 2)
        // A kilometre in 600 s is 1.67 m/s.
        XCTAssertEqual(now.quicker ?? 0, 0.11, accuracy: 0.01)
        XCTAssertEqual(now.hope, .hard)
        XCTAssertEqual(now.ask, "11% quicker")
        XCTAssertEqual(now.pace ?? 0, 600, accuracy: 1)
    }

    func testTwoOnTheSameGroundAreSaidOnceAndBothFinished() {
        let long = hill(), short = hill(id: 2, metres: 500)
        var c = chase([short, long])
        let out = walk(&c, long, slower: 1, to: 1000)
        XCTAssertEqual(out.events.filter { if case .began = $0 { return true }; return false }.count, 2, "the short one is met first in the list, then gives way")
        XCTAssertEqual(out.events.filter { if case .ended = $0 { return true }; return false }.count, 2)
    }

    func testMoreAreAskedForFurtherOn() {
        let c = chase([hill()])
        XCTAssertFalse(c.wantsMore(lat: lat(1000), lon: 0))
        XCTAssertTrue(c.wantsMore(lat: lat(3000), lon: 0))
        XCTAssertTrue(SegmentChase().wantsMore(lat: 50, lon: 0))
    }

    func testAPointShortOfItsNumbersIsLeftOut() {
        let bad = LiveSegment(id: 3, name: "x", metres: 10, climbM: 0, efforts: 1, best: .init(seconds: 5, bpm: nil), usual: 5, line: [[50, 0], [50, 0, 10, 5]])
        XCTAssertEqual(LiveSegments(segments: [bad, hill()]).sound.map(\.id), [1])
    }

    func testTheRaceAndTheDial() throws {
        let s = LiveSegment(id: 1, name: "x", metres: 1000, climbM: 0, efforts: 2, best: .init(seconds: 500, bpm: nil), usual: 520, line: [[50, 0, 0, 0], [50, 0.01, 1000, 500]])
        let now = SegmentChase.Standing(segment: s, ahead: nil, left: 500, gap: 20, quicker: 0.1, pace: 460, hope: .hard)
        let race = try XCTUnwrap(now.race)
        XCTAssertEqual(race.you, 0.5, accuracy: 0.001)
        XCTAssertEqual(race.best, 0.54, accuracy: 0.001, "twenty seconds up, at two metres a second")
        XCTAssertEqual(now.gapWords, "+0:20")
        func dial(_ q: Double?) -> Double? { SegmentChase.Standing(segment: s, ahead: 90, left: 1000, gap: nil, quicker: q, pace: 500, hope: SegmentChase.hope(q)).dial }
        XCTAssertEqual(dial(0.1) ?? 0, 0.625, accuracy: 0.001)
        XCTAssertEqual(dial(-3) ?? 1, 0, accuracy: 0.001)
        XCTAssertEqual(dial(3) ?? 0, 1, accuracy: 0.001)
        XCTAssertNil(dial(nil))
    }

    func testTheLastFewMinutesAsAChart() {
        var story = WorkoutStory()
        for t in stride(from: 0.0, to: 600, by: 5) { story.add(WorkoutSample(at: t, bpm: 100 + t / 10)) }
        let drawn = story.recent(.heart, now: WorkoutSample(at: 600, bpm: 160))
        XCTAssertEqual(drawn.count, 30)
        XCTAssertLessThan(drawn[0], 0.2)
        XCTAssertGreaterThan(drawn[29], 0.8)
        XCTAssertEqual(story.recent(.power, now: WorkoutSample(at: 600)), [])
    }
}

final class WayHomeTests: XCTestCase {
    private func spot(_ x: Double, _ y: Double) -> (lat: Double, lon: Double) { (50 + y / 111_320, x / (111_320 * cos(50 * .pi / 180))) }

    /// A point every eight metres through these corners.
    private func track(_ corners: [(Double, Double)]) -> [(lat: Double, lon: Double)] {
        var out = [spot(corners[0].0, corners[0].1)]
        for (a, b) in zip(corners, corners.dropFirst()) {
            let long = hypot(b.0 - a.0, b.1 - a.1), n = max(1, Int(long / 8))
            for i in 1...n { let t = Double(i) / Double(n); out.append(spot(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)) }
        }
        return out
    }

    func testBackAlongItAndTurnedWhereItTurned() throws {
        // North 300, then east 200. So back is west, then left, to the south.
        var way = try XCTUnwrap(WayHome(track: track([(0, 0), (0, 300), (200, 300)])))
        XCTAssertEqual(way.length, 500, accuracy: 15)
        XCTAssertEqual(way.reading.bearing, 270, accuracy: 5)
        var events: [WayHome.Event] = []
        for p in track([(200, 300), (0, 300), (0, 0)]) { events += way.add(lat: p.lat, lon: p.lon) }
        XCTAssertEqual(events.count, 2)
        guard case .turn(let t)? = events.first else { return XCTFail("no turn") }
        XCTAssertEqual(t.word, "Left")
        XCTAssertLessThan(t.metres, 35)
        XCTAssertEqual(events.last, .home)
        XCTAssertTrue(way.reading.home)
    }

    func testALoopIsLeftOut() throws {
        // Out 200, round a 400 m square, and on another 200 from where it joined.
        let way = try XCTUnwrap(WayHome(track: track([(0, 0), (0, 200), (100, 200), (100, 300), (0, 300), (0, 200), (-200, 200)])))
        XCTAssertEqual(way.length, 400, accuracy: 40)
    }

    func testARoundWalkIsNotCutAcross() throws {
        // Three sides of a square. Straight home is 300; the way is 900.
        let way = try XCTUnwrap(WayHome(track: track([(0, 0), (0, 300), (300, 300), (300, 0)])))
        XCTAssertEqual(way.length, 900, accuracy: 30)
        XCTAssertEqual(way.reading.straight, 300, accuracy: 10)
    }

    func testOffItPointsBackToIt() throws {
        var way = try XCTUnwrap(WayHome(track: track([(0, 0), (0, 600)])))
        var events: [WayHome.Event] = []
        for p in track([(0, 600), (0, 500), (120, 500)]) { events += way.add(lat: p.lat, lon: p.lon) }
        XCTAssertEqual(events, [.astray])
        XCTAssertTrue(way.reading.astray)
        XCTAssertEqual(way.reading.bearing, 270, accuracy: 12)
        for p in track([(120, 500), (0, 490), (0, 400)]) { events += way.add(lat: p.lat, lon: p.lon) }
        XCTAssertEqual(events, [.astray, .back])
        XCTAssertEqual(way.reading.left, 400, accuracy: 15)
    }

    func testAWobbleIsNoTurnAndNoTrackIsNoWay() throws {
        var wobbly = track([(0, 0), (0, 600)])
        for i in wobbly.indices { wobbly[i].lon += (i.isMultiple(of: 2) ? 3 : -3) / 71_500 }
        XCTAssertNil(try XCTUnwrap(WayHome(track: wobbly)).turn)
        XCTAssertNil(WayHome(track: []))
        XCTAssertNil(WayHome(track: [spot(0, 0), spot(0, 1), spot(0, 2)].dropLast(1) + []))
    }

    func testKeptAndPickedUp() throws {
        var way = try XCTUnwrap(WayHome(track: track([(0, 0), (0, 600)])))
        for p in track([(0, 600), (0, 300)]) { _ = way.add(lat: p.lat, lon: p.lon) }
        XCTAssertEqual(try JSONDecoder().decode(WayHome.self, from: JSONEncoder().encode(way)).reading.left, way.reading.left, accuracy: 0.01)
    }
}
