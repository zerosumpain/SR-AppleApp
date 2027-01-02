import XCTest
@testable import SRAppleApp

/// A workout as a line: where the dot is, which way the line bends, and what
/// the stops along it say.
final class WorkoutStoryTests: XCTestCase {
    private let reps: [WristStep] = [
        WristStep(kind: .warm, seconds: 600, bpm: [130, 146]), WristStep(kind: .work, seconds: 240, bpm: [166, 176]),
        WristStep(kind: .ease, seconds: 180), WristStep(kind: .work, seconds: 240, bpm: [166, 176]), WristStep(kind: .cool, seconds: 300),
    ]

    private func told(_ steps: [WristStep], to end: Int, sport: WristSport = .run, bpm: (Int) -> Double = { _ in 140 }) -> (WorkoutGuide, WorkoutStory) {
        var guide = WorkoutGuide(WorkoutChoice(sport: sport, indoors: false, title: "Intervals", steps: steps, heartMax: 186))
        var story = WorkoutStory()
        for t in 0...end {
            _ = guide.tick(.init(at: Double(t), bpm: bpm(t)))
            story.entered(guide.index, at: guide.stepBegan)
            story.add(WorkoutSample(at: Double(t), metres: Double(t) * 2.5, bpm: bpm(t)))
        }
        return (guide, story)
    }

    func testTheLengthOnTheScreenIsTheStepItIsIn() {
        let (guide, _) = told(reps, to: 660)
        let s = WorkoutStory.stretch(guide: guide, sport: .run, title: "Intervals", at: 660, metres: 1650, speed: 2.5, splits: [])
        XCTAssertEqual(s, WorkoutStretch(title: "Hard 1 of 2", from: 600, done: 0.25, next: "Easy", left: 180))
    }

    func testWithNoPlanItIsTheKilometreAndThenTenMinutes() {
        let split = SplitBook.Split(n: 1, seconds: 400, bpm: nil)
        let run = WorkoutStory.stretch(guide: nil, sport: .run, title: "Run", at: 500, metres: 1250, speed: 2.5, splits: [split])
        XCTAssertEqual(run, WorkoutStretch(title: "1 km", from: 400, done: 0.25, next: "2 km", left: 300))
        XCTAssertNil(WorkoutStory.stretch(guide: nil, sport: .run, title: "Run", at: 500, metres: 1250, speed: 0, splits: [split]).left, "stood still, nobody knows")
        let ride = WorkoutStory.stretch(guide: nil, sport: .ride, title: "Ride", at: 100, metres: 1000, speed: 8, splits: [])
        XCTAssertEqual([ride.title, ride.next], ["Ride", "5 km"])
        let yoga = WorkoutStory.stretch(guide: nil, sport: .yoga, title: "Yoga", at: 750, metres: 0, speed: nil, splits: [])
        XCTAssertEqual(yoga, WorkoutStretch(title: "10 min", from: 600, done: 0.25, next: "20 min", left: 450))
    }

    func testTheLineBendsOutOfTheChannelWhenItIsTooHard() {
        let step = reps[1], story = told(reps, to: 700, bpm: { $0 < 600 ? 140 : 171 }).1
        func last(_ bpm: Double) -> Double { story.bends(.heart, step: step, from: 600, now: .init(at: 701, bpm: bpm)).last ?? 9 }
        XCTAssertEqual(last(171), 0, accuracy: 0.001, "the middle of what's asked")
        XCTAssertEqual(last(176), WorkoutStory.edge, accuracy: 0.001)
        XCTAssertGreaterThan(last(181), WorkoutStory.edge)
        XCTAssertEqual(last(230), 1, "as far as it goes")
        XCTAssertLessThan(last(150), -WorkoutStory.edge)
    }

    func testQuickerIsTheSameWayAsHarder() {
        let step = WristStep(kind: .work, seconds: 600, pace: [280, 300])
        let story = WorkoutStory()
        XCTAssertTrue(WorkoutLens.pace.holds(step))
        XCTAssertFalse(WorkoutLens.heart.holds(step))
        XCTAssertGreaterThan(story.bends(.pace, step: step, from: 0, now: .init(at: 9, pace: 265)).last ?? 0, WorkoutStory.edge)
        XCTAssertLessThan(story.bends(.pace, step: step, from: 0, now: .init(at: 9, pace: 330)).last ?? 0, -WorkoutStory.edge)
    }

    func testASteadyHeartIsAStraightLineAndNothingIsOffTheScreen() {
        let (_, story) = told([], to: 600, bpm: { 140 + Double($0 % 3) })
        let bends = story.bends(.heart, step: nil, from: 0, now: .init(at: 601, bpm: 141))
        XCTAssertEqual(bends.count, 40)
        XCTAssertLessThan(bends.map(abs).max() ?? 9, 0.1)
        let (_, wild) = told([], to: 600, bpm: { Double(90 + $0 / 6) })
        XCTAssertLessThanOrEqual(wild.bends(.heart, step: nil, from: 0, now: .init(at: 601, bpm: 190)).map(abs).max() ?? 9, 0.81)
        XCTAssertEqual(WorkoutStory().bends(.climb, step: nil, from: 0, now: .init(at: 0)), Array(repeating: 0, count: 40))
    }

    func testItsColourIsHowHardTheHeartWent() {
        let story = told(reps, to: 720, bpm: { $0 < 660 ? 120 : 172 }).1
        let zones = story.zones(from: 600, now: .init(at: 721, bpm: 172), max: 186)
        XCTAssertEqual(zones.first, 1)
        XCTAssertEqual(zones.last, 4)
    }

    func testTheWholeLineSaysWhatWasDoneWhatIsNowAndWhenItEnds() {
        let (guide, story) = told(reps, to: 900, bpm: { $0 < 600 ? 138 : 170 })
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let stops = story.stops(guide: guide, sport: .run, at: 900, metres: 2250, splits: [], heartMax: 186, clock: Date(timeIntervalSince1970: 1_800_000_000), calendar: utc)
        XCTAssertEqual(stops.map(\.title), ["Warm up", "Hard 1", "Easy", "Hard 2", "Cool down", "Done"])
        XCTAssertEqual(stops.map(\.state), [.done, .done, .now, .later, .later, .later])
        XCTAssertEqual(stops[0].detail, "6:40 /km · 138 bpm")
        XCTAssertEqual(stops[0].figure, "10:00")
        XCTAssertEqual(stops[2].figure, "2:00")
        XCTAssertEqual(stops[5].detail, "in 11:00")
        // 08:00 and eleven minutes.
        XCTAssertEqual(stops[5].figure, "8:11")
    }

    func testOneLongStepIsItsKilometres() {
        let (guide, story) = told([WristStep(kind: .steady, seconds: 3000, bpm: [130, 146])], to: 900)
        let splits = [SplitBook.Split(n: 1, seconds: 400, bpm: 139), SplitBook.Split(n: 2, seconds: 398, bpm: 141)]
        let stops = story.stops(guide: guide, sport: .run, at: 900, metres: 2250, splits: splits, heartMax: 186, clock: Date())
        XCTAssertEqual(stops.map(\.title), ["1 km", "2 km", "Now", "Done"])
        XCTAssertEqual(stops[2].figure, "2.25 km")
    }

    func testOnlyWhatCanBeMeasuredIsOffered() {
        XCTAssertEqual(WorkoutLens.all(for: .run, indoors: false, hasPower: true), [.heart, .zones, .pace, .form, .power, .climb])
        XCTAssertEqual(WorkoutLens.all(for: .run, indoors: true, hasPower: false), [.heart, .zones, .pace, .form])
        XCTAssertEqual(WorkoutLens.all(for: .ride, indoors: false, hasPower: false), [.heart, .zones, .pace, .climb])
        XCTAssertEqual(WorkoutLens.all(for: .strength, indoors: true, hasPower: false), [.heart, .zones])
        XCTAssertEqual(WorkoutLens.all(for: .walk, indoors: false, hasPower: false, hasSegments: true), [.heart, .zones, .pace, .chase, .climb])
    }

    func testAnHoursWorthIsSmallEnoughToKeep() throws {
        let story = told([], to: 3600).1
        XCTAssertEqual(story.samples.count, 721)
        XCTAssertEqual(try JSONDecoder().decode(WorkoutStory.self, from: JSONEncoder().encode(story)), story)
    }
}
