import XCTest
@testable import SRAppleApp

/// The voice on a run: what it says, when, and mostly what it doesn't.
final class WorkoutGuideTests: XCTestCase {
    private typealias Cue = WorkoutGuide.Cue
    private let easyBand: [Double] = [130, 148]

    private func guide(_ steps: [WristStep], sport: WristSport = .run, title: String = "Easy", max: Double? = 185) -> WorkoutGuide {
        WorkoutGuide(WorkoutChoice(sport: sport, indoors: false, title: title, steps: steps, heartMax: max))
    }

    /// Runs it a second at a time, and gives back what was said and when.
    private func run(_ g: inout WorkoutGuide, _ seconds: ClosedRange<Int>, bpm: (Int) -> Double? = { _ in 140 }, pace: (Int) -> Double? = { _ in nil }) -> [(at: Int, cue: Cue)] {
        seconds.flatMap { t in g.tick(.init(at: Double(t), bpm: bpm(t), pace: pace(t))).map { (t, $0) } }
    }

    private func easy(_ minutes: Double = 40) -> WristStep { WristStep(kind: .steady, seconds: minutes * 60, bpm: easyBand) }

    func testAQuietRunIsLeftAlone() {
        var g = guide([easy()])
        let said = run(&g, 0...2400)
        XCTAssertEqual(said.map(\.cue.kind), [.start, .time, .time, .soon, .done])
        XCTAssertEqual(said[0].cue.say, "Easy. 40 minutes. Keep your heart rate under 148.")
        XCTAssertEqual(said[1].at, 1200)
        XCTAssertEqual(said[2].at, 2100)
        XCTAssertEqual(said[4].at, 2400)
        XCTAssertEqual(said[4].cue.say, "That’s your 40 minutes. Well done. Walk for a few minutes, and end it when you’re ready.")
        XCTAssertNil(said[3].cue.say, "the count to the end is a tap on the wrist")
    }

    func testAHeartRateTooHighIsSaidOnceItHasLastedAndNotAtTheStart() {
        var g = guide([easy()])
        let said = run(&g, 0...1000, bpm: { _ in 160 }).filter { $0.cue.kind == .slower }
        XCTAssertEqual(said.first?.at, 120, "two minutes to settle")
        XCTAssertEqual(said.first?.cue.say, "Slow down a little. Heart rate 160, and you want under 148.")
        XCTAssertEqual(said.dropFirst().first?.cue.say, "Still 160. Walk for a minute if you need to. You want under 148.")
        XCTAssertEqual(said.dropFirst(2).first?.cue.say, "Heart rate 160. Still too high.")
        // Further apart every time.
        let gaps = zip(said.dropFirst(), said).map { $0.at - $1.at }
        XCTAssertEqual(gaps, [75, 150, 300])
    }

    func testOneHighReadingIsNothing() {
        var g = guide([easy()])
        let said = run(&g, 0...900, bpm: { $0 % 60 < 8 ? 175 : 140 })
        XCTAssertFalse(said.contains { $0.cue.kind == .slower })
    }

    func testComingBackIsPraisedOnceAndNotEveryTime() {
        var g = guide([easy()])
        let said = run(&g, 0...900, bpm: { (200...330).contains($0) || (480...610).contains($0) ? 160 : 140 })
        XCTAssertEqual(said.filter { $0.cue.kind == .good }.count, 1)
        XCTAssertGreaterThanOrEqual(said.filter { $0.cue.kind == .slower }.count, 2)
    }

    func testHoveringAtTheEdgeIsToldLessOften() {
        var g = guide([easy(60)])
        // Six minutes over, six under, for an hour.
        let said = run(&g, 0...3600, bpm: { $0 / 360 % 2 == 0 ? 156 : 140 }).filter { $0.cue.kind == .slower }
        XCTAssertEqual(said.map(\.at).prefix(5), [120, 195, 345, 750, 900])
        XCTAssertLessThanOrEqual(said.count, 12)
    }

    func testAnEasyOneIsNeverToldToHurry() {
        var g = guide([easy()])
        let said = run(&g, 0...2400, bpm: { _ in 105 }, pace: { _ in 700 })
        XCTAssertFalse(said.contains { $0.cue.kind == .faster })
    }

    private var repeats: [WristStep] {
        [WristStep(kind: .warm, seconds: 600, bpm: easyBand),
         WristStep(kind: .work, seconds: 240, bpm: [167, 176]), WristStep(kind: .ease, seconds: 180),
         WristStep(kind: .work, seconds: 240, bpm: [167, 176]), WristStep(kind: .ease, seconds: 180),
         WristStep(kind: .work, seconds: 240, bpm: [167, 176]), WristStep(kind: .cool, seconds: 300)]
    }

    func testRepeatsAreCountedInAndOut() {
        var g = guide(repeats, title: "Intervals")
        let said = run(&g, 0...1980, bpm: { t in t < 600 ? 140 : 170 })
        let steps = said.filter { $0.cue.kind == .step }
        XCTAssertEqual(steps.map(\.at), [600, 840, 1020, 1260, 1440, 1680])
        XCTAssertEqual(steps[0].cue.say, "Number 1 of 3. 4 minutes hard. Heart rate 167 to 176.")
        XCTAssertEqual(steps[0].cue.line, "1 of 3 · 4:00 · 167–176 bpm")
        XCTAssertEqual(steps[1].cue.say, "Easy for 3 minutes. Let it come down.")
        XCTAssertEqual(steps[4].cue.say, "Last one. 4 minutes hard. Heart rate 167 to 176.")
        XCTAssertEqual(steps[5].cue.say, "Hard part done. 5 minutes easy to finish.")
        XCTAssertEqual(said.last?.cue.kind, .done)
        // High between repeats is what a heart does, and nobody is told so.
        XCTAssertFalse(said.contains { $0.cue.kind == .slower })
    }

    func testAShortRepeatIsNeverJudgedByTheHeart() {
        var g = guide([WristStep(kind: .warm, seconds: 60, bpm: easyBand), WristStep(kind: .work, seconds: 120, bpm: [167, 176]), WristStep(kind: .cool, seconds: 120)])
        XCTAssertFalse(run(&g, 0...300, bpm: { _ in 130 }).contains { $0.cue.kind == .faster })
    }

    func testALongHardOneIsPushedOnceTheHeartHasHadTime() {
        var g = guide([WristStep(kind: .warm, seconds: 300, bpm: easyBand), WristStep(kind: .work, seconds: 1200, bpm: [160, 168]), WristStep(kind: .cool, seconds: 300)], title: "Tempo")
        let said = run(&g, 0...1000, bpm: { t in t < 300 ? 140 : 150 }).filter { $0.cue.kind == .faster }
        XCTAssertEqual(said.first?.at, 450)
        XCTAssertEqual(said.first?.cue.say, "Push on. Heart rate 150, and you’re after 160.")
    }

    func testPaceIsHeldWhereThereIsNoHeartRateAsked() {
        var g = guide([WristStep(kind: .work, seconds: 1500, pace: [280, 290])], title: "Goal pace")
        XCTAssertEqual(g.tick(.init(at: 0, bpm: 150, pace: nil)).first?.say, "Goal pace. 25 minutes. Between 4 minutes 40 and 4 minutes 50 a kilometre.")
        let quick = run(&g, 1...200, pace: { _ in 262 }).first { $0.cue.kind == .slower }
        XCTAssertEqual(quick?.at, 60)
        XCTAssertEqual(quick?.cue.say, "Too quick. That’s 4 minutes 22 a kilometre. Ease back to 4 minutes 40.")
        let slow = run(&g, 201...400, pace: { _ in 320 }).first { $0.cue.kind == .faster }
        XCTAssertEqual(slow?.cue.word, "Pick it up")
        XCTAssertEqual(slow?.cue.line, "5:20. You’re after 4:50")
    }

    func testALostPulseSaysNothing() {
        var g = guide([easy()])
        XCTAssertFalse(run(&g, 0...900, bpm: { $0 < 200 ? 160 : nil }).contains { $0.at > 225 && $0.cue.kind == .slower })
    }

    func testAnOutingNobodyPlannedOnlyHasItsKilometres() {
        var g = WorkoutGuide(.free(.run, indoors: false, minutes: nil, easy: false, heart: nil))
        XCTAssertEqual(g.tick(.init(at: 0)).first?.say, "Run. Off you go.")
        XCTAssertTrue(g.isOpen)
        let split = g.tick(.init(at: 370, bpm: 148, pace: 370, split: .init(n: 1, seconds: 370, bpm: 148.2)))
        XCTAssertEqual(split.first?.say, "1 kilometre. 6 minutes 10 for that one. Heart rate 148.")
        XCTAssertTrue(run(&g, 371...9000).isEmpty)
        XCTAssertFalse(g.finished)
    }

    func testKeptEasyWithNoTimeItHasNoEndAndStillSaysSlowDown() {
        let heart = WristPlan.Heart(rest: 50, max: 185, easy: easyBand)
        var g = WorkoutGuide(.free(.ride, indoors: false, minutes: nil, easy: true, heart: heart))
        XCTAssertNil(g.left(at: 0))
        XCTAssertEqual(g.tick(.init(at: 0)).first?.say, "Ride. Keep your heart rate under 148.")
        XCTAssertTrue(run(&g, 1...400, bpm: { _ in 165 }).contains { $0.cue.kind == .slower })
    }

    func testAsHighAsItGoesIsAlwaysSaidOnAnEasyOne() {
        var g = WorkoutGuide(.free(.run, indoors: false, minutes: nil, easy: false, heart: .init(rest: 50, max: 185, easy: nil)), settings: .init(corrections: false, splits: false))
        let said = run(&g, 0...400, bpm: { _ in 188 }).filter { $0.cue.kind == .high }
        XCTAssertEqual(said.map(\.at), [31, 212, 393])
        var hard = guide([WristStep(kind: .work, seconds: 900)])
        XCTAssertFalse(run(&hard, 0...400, bpm: { _ in 188 }).contains { $0.cue.kind == .high })
    }

    func testCorrectionsCanBeTurnedOff() {
        var g = WorkoutGuide(WorkoutChoice(sport: .run, indoors: false, title: "Easy", steps: [easy()], heartMax: 185), settings: .init(corrections: false, splits: true))
        XCTAssertFalse(run(&g, 0...900, bpm: { _ in 165 }).contains { $0.cue.kind == .slower })
    }

    func testAWatchHeldUpSaysOnlyWhereItIsNow() {
        var g = guide(repeats, title: "Intervals")
        _ = g.tick(.init(at: 0))
        let late = g.tick(.init(at: 1100))
        XCTAssertEqual(late.map(\.kind), [.step])
        XCTAssertEqual(late.first?.say, "Number 2 of 3. 4 minutes hard. Heart rate 167 to 176.")
        XCTAssertEqual(g.left(at: 1100), 160, "the step keeps its own time")
        XCTAssertEqual(g.leftOfAll(at: 1100), 160 + 180 + 240 + 300)
    }

    func testSkippingStartsTheNextFromNow() {
        var g = guide(repeats)
        _ = g.tick(.init(at: 0))
        XCTAssertEqual(g.skip(at: 200).first?.kind, .step)
        XCTAssertEqual(g.left(at: 200), 240)
        for _ in 0..<5 { _ = g.skip(at: 210) }
        XCTAssertEqual(g.skip(at: 220).first?.kind, .done)
        XCTAssertTrue(g.skip(at: 230).isEmpty)
    }

    func testItCarriesOnFromWhereItWasAfterARestart() throws {
        var g = guide(repeats)
        _ = run(&g, 0...700)
        var back = try JSONDecoder().decode(WorkoutGuide.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(back, g)
        XCTAssertTrue(back.tick(.init(at: 701, bpm: 150)).isEmpty, "it doesn't start again")
        // One with no end has to survive it too.
        let open = WorkoutGuide(.free(.run, indoors: false, minutes: nil, easy: true, heart: .init(rest: 50, max: 185, easy: easyBand)))
        XCTAssertEqual(try JSONDecoder().decode(WorkoutGuide.self, from: JSONEncoder().encode(open)), open)
    }

    // MARK: The sums

    func testPaceSpansItsWindowAndNotAStop() {
        var p = PaceWindow()
        for t in stride(from: 0.0, through: 60, by: 3) { p.add(at: t, metres: t * 2.5) }
        XCTAssertEqual(p.pace ?? 0, 400, accuracy: 0.5)
        // The distance comes in lumps, and the pace doesn't sag between them.
        for t in 61...68 { p.add(at: Double(t), metres: 150) }
        XCTAssertEqual(p.pace ?? 0, 400, accuracy: 0.5)
        for t in 69...80 { p.add(at: Double(t), metres: 150) }
        XCTAssertEqual(p.speed, 0, "nothing for a quarter of a minute is standing still")
        p.clear()
        XCTAssertNil(p.pace)
        for t in stride(from: 100.0, through: 130, by: 3) { p.add(at: t, metres: 150) }
        XCTAssertNil(p.pace, "standing still has no pace")
    }

    func testAFlatRunHasNoClimbAndAHillDoes() {
        var c = ClimbCounter()
        for i in 0..<600 { c.add(i % 2 == 0 ? 0 : 1) }
        XCTAssertEqual(c.up, 0)
        for i in 0...40 { c.add(Double(i) / 2) }
        XCTAssertEqual(c.up, 20, accuracy: 1.6)
        c.restart()
        c.add(-300)
        XCTAssertEqual(c.up, 20, accuracy: 1.6)
    }

    func testZonesAreCutWhereTheSiteCutsThem() {
        var z = ZoneClock()
        z.add(1, bpm: 80, max: 200)
        z.add(1, bpm: 100, max: 200)
        z.add(1, bpm: 139, max: 200)
        z.add(1, bpm: 180, max: 200)
        z.add(60, bpm: 150, max: 200)
        XCTAssertEqual(z.seconds, [1, 1, 0, 0, 1], "under half is rest, and a gap is not counted")
    }

    func testSplitsCarryTheirOwnTimeAndPulse() {
        var b = SplitBook(every: 1000)
        XCTAssertNil(b.add(at: 300, dt: 1, metres: 900, bpm: 140))
        XCTAssertEqual(b.add(at: 360, dt: 1, metres: 1001, bpm: 150), .init(n: 1, seconds: 360, bpm: 145))
        XCTAssertEqual(b.add(at: 1060, dt: 1, metres: 3000, bpm: nil)?.seconds, 350)
        XCTAssertEqual(b.splits.map(\.n), [1, 2, 3])
    }

    // MARK: What the site sends

    func testThePlanIsReadAsTheSiteWritesItAndWhatItCannotReadIsLeftOut() throws {
        let json = #"{"day":"2030-06-12","word":"Easy","line":"A run.","stop":false,"heart":{"rest":50,"max":186,"easy":[131,145]},"sessions":[{"id":"today","title":"Easy","label":null,"sport":"run","minutes":40,"km":6.1,"how":"Gentle.","first":null,"steps":[{"kind":"steady","seconds":2400,"bpm":[131,145],"pace":null},{"kind":"bounce","seconds":60,"bpm":[150,140],"pace":null}],"lifts":[]}]}"#
        let plan = try JSONDecoder().decode(WristPlan.self, from: Data(json.utf8))
        XCTAssertEqual(plan.sessions[0].steps[0], WristStep(kind: .steady, seconds: 2400, bpm: [131, 145]))
        XCTAssertEqual(plan.sessions[0].steps[1], WristStep(kind: .steady, seconds: 60), "a kind it has never heard of is only time, and a band the wrong way round is none")
        let c = WorkoutChoice.planned(plan.sessions[0], heart: plan.heart, indoors: false)
        XCTAssertEqual(c.sport, .run)
        XCTAssertEqual(c.heartMax, 186)
        var london = Calendar(identifier: .gregorian)
        london.timeZone = TimeZone(identifier: "Europe/London")!
        XCTAssertTrue(plan.isFor(Date(timeIntervalSince1970: 1_907_500_000), calendar: london))
    }

    func testThePhoneIsOnlyAskedToSpeakWhenItShould() {
        XCTAssertTrue(VoiceFrom.auto.asksPhone(reachable: true, watchHasHeadphones: false))
        XCTAssertFalse(VoiceFrom.auto.asksPhone(reachable: true, watchHasHeadphones: true))
        XCTAssertFalse(VoiceFrom.auto.asksPhone(reachable: false, watchHasHeadphones: false))
        XCTAssertTrue(VoiceFrom.iphone.asksPhone(reachable: true, watchHasHeadphones: true))
        XCTAssertFalse(VoiceFrom.watch.asksPhone(reachable: true, watchHasHeadphones: false))
    }

    func testFiguresAreShownOneWayAndSaidAnother() {
        XCTAssertEqual(WorkoutWords.clock(3725), "1:02:05")
        XCTAssertEqual(WorkoutWords.pace(370), "6:10")
        XCTAssertEqual(WorkoutWords.pace(nil), "—")
        XCTAssertEqual(WorkoutWords.spell(90), "90 seconds")
        XCTAssertEqual(WorkoutWords.spell(60), "1 minute")
        XCTAssertEqual(WorkoutWords.spell(4200), "1 hour 10")
        XCTAssertEqual(WorkoutWords.spellPace(360), "6 minutes")
    }

    // MARK: Coached on the way

    func testCoachedInTheMiddleOfAnOutingNobodyPlanned() {
        var guide = WorkoutGuide(.free(.walk, indoors: false, minutes: nil, easy: false, heart: .init(rest: 50, max: 180, easy: nil)))
        _ = guide.tick(.init(at: 0))
        XCTAssertTrue(guide.canCoach)
        XCTAssertEqual(guide.coach(.easy, at: 600).first?.word, "Easy")
        XCTAssertEqual(guide.step?.bpm, [108, 126])
        var said: [WorkoutGuide.Cue] = []
        for t in 601...900 { said += guide.tick(.init(at: Double(t), bpm: 150)) }
        XCTAssertEqual(said.first?.kind, .slower)
        XCTAssertTrue(guide.canCoach, "and it can be changed again")
        _ = guide.coach(nil, at: 901)
        said = []
        for t in 902...1500 { said += guide.tick(.init(at: Double(t), bpm: 150)) }
        XCTAssertTrue(said.isEmpty)
    }

    func testAPlanIsNotWrittenOver() {
        var guide = WorkoutGuide(WorkoutChoice(sport: .run, indoors: false, title: "Easy", steps: [WristStep(kind: .steady, seconds: 1800)], heartMax: 180))
        XCTAssertFalse(guide.canCoach)
        XCTAssertTrue(guide.coach(.hard, at: 10).isEmpty)
    }
}
