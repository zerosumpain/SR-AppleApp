import XCTest
@testable import SRAppleApp

/// The coach and the goals: the site's answers read whole, and the little that
/// is worked out here. The answers are the demo's, which SR-Health writes from
/// its own rules over a made-up runner.
final class CoachTests: XCTestCase {
    private let today = ReadWords.Day(year: 2027, month: 1, day: 9)

    private func answers() throws -> [String: Any] {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent(), name = "health-reads-demo.json"
        let places = [here.appendingPathComponent(name),
                      here.deletingLastPathComponent().appendingPathComponent("SRAppleApp/Health/Reads/" + name)]
        return ReadDemo.all(try XCTUnwrap(places.lazy.compactMap { try? Data(contentsOf: $0) }.first))
    }

    private func read<T: Decodable>(_ path: String) throws -> T {
        let text = try XCTUnwrap(ReadDemo.text(XCTUnwrap(answers()[path], path), today: today), path)
        XCTAssertFalse(text.contains("{{"), path)
        return try JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    private func decode<T: Decodable>(_ text: String) throws -> T { try JSONDecoder().decode(T.self, from: Data(text.utf8)) }

    func testTheCoachIsReadWhole() throws {
        let read: CoachRead = try read("coach"), brief = read.brief
        XCTAssertFalse(brief.checked)
        XCTAssertFalse(brief.call.figures.isEmpty)
        XCTAssertFalse(brief.options.isEmpty)
        XCTAssertEqual(brief.week.count, 7)
        XCTAssertGreaterThan(brief.verdict.outings.count, 2)
        XCTAssertNotNil(brief.verdict.headline)
        XCTAssertNotNil(brief.verdict.track?.share)
        XCTAssertFalse(brief.verdict.changes.isEmpty)
        XCTAssertGreaterThan(brief.history?.points.count ?? 0, 1)
        XCTAssertGreaterThan(brief.review?.findings.count ?? 0, 3)
        XCTAssertEqual(read.profile?.kit, "dumbbells")
    }

    /// Nothing is held against anybody without a study that can be opened.
    func testAnythingFirmOrSternHasItsStudy() throws {
        let cards: [String: CoachCard] = try read("demo/evidence")
        for path in ["coach", "demo/coach/well", "demo/coach/tired", "demo/coach/sore", "demo/coach/ill", "demo/coach/stop"] {
            let v = (try read(path) as CoachRead).brief.verdict
            let said = [v.headline.map { ($0.tone, $0.evidence) }, v.track.map { ($0.tone, $0.evidence) }].compactMap { $0 } + v.outings.map { ($0.tone, $0.evidence) }
            for (tone, id) in said where tone != .good { XCTAssertNotNil(id.flatMap { cards[$0] }, "\(path) \(id ?? "nothing")") }
            for change in v.changes { XCTAssertNotNil(change.evidence.flatMap { cards[$0] }, change.day) }
        }
        for card in cards.values { XCTAssertTrue(card.url.hasPrefix("https://pubmed.ncbi.nlm.nih.gov/"), card.id) }
    }

    /// Offered and not on until it is asked for, and then every lift says what to do.
    func testTheWeightsRoutineIsReadWhole() throws {
        let plain: CoachRead = try read("coach"), stop: CoachRead = try read("demo/coach/stop")
        XCTAssertEqual(plain.brief.weights?.on, false)
        XCTAssertNil(stop.brief.weights)
        let cards: [String: CoachCard] = try read("demo/evidence")
        for path in ["demo/weights/gym", "demo/weights/dumbbells"] {
            let weights: CoachWeights = try read(path)
            XCTAssertTrue(weights.on)
            XCTAssertGreaterThan(weights.session.lifts.count, 3)
            XCTAssertFalse(weights.progress.isEmpty)
            for reason in weights.why { XCTAssertNotNil(reason.evidence.flatMap { cards[$0] }, reason.text) }
            for lift in weights.session.lifts { XCTAssertEqual(lift.swap == nil, path.hasSuffix("dumbbells"), lift.id) }
        }
    }

    func testAnyLiftCanBeSwappedAndBackAgain() throws {
        let weights: CoachWeights = try read("demo/weights/gym"), lift = try XCTUnwrap(weights.session.lifts.first)
        XCTAssertEqual(lift.shown(swapped: false).id, "leg-press")
        XCTAssertEqual(lift.other(than: lift.shown(swapped: false)), "Back squat")
        XCTAssertEqual(lift.shown(swapped: true).id, "back-squat")
        XCTAssertEqual(lift.other(than: lift.shown(swapped: true)), "Leg press")
    }

    func testAPhraseInASentenceKeepsItsNames() {
        XCTAssertEqual(CoachWords.within("All I had"), "all I had")
        XCTAssertEqual(CoachWords.within("Romanian deadlift"), "Romanian deadlift")
    }

    func testAWeightIsOnlyKeptOnceItIsSaidWhatWasLeft() throws {
        let weights: CoachWeights = try read("demo/weights/gym"), way = try XCTUnwrap(weights.session.lifts.first?.way)
        var entry = CoachWeightEntry(way)
        XCTAssertEqual(entry.text, "80")
        XCTAssertNil(entry.lifted(way.id))
        entry.left = 2
        entry.bump(way.step, least: way.step)
        XCTAssertEqual(entry.lifted(way.id), CoachLifted(id: "leg-press", kg: 85, reps: 6, left: 2))
        entry.text = "82,5"
        XCTAssertEqual(entry.lifted(way.id)?.kg, 82.5)
        for wrong in ["", "heavy", "0", "4000"] {
            entry.text = wrong
            XCTAssertNil(entry.lifted(way.id), wrong)
        }
        entry.bump(-way.step, least: way.step)
        XCTAssertEqual(entry.text, "5")
        XCTAssertEqual(CoachWeightEntry.counts(6), 1...10)
        XCTAssertEqual(CoachWeightEntry.counts(14), 9...18)
        XCTAssertEqual(CoachWeightEntry.kilos(22.5), "22.5 kg")
    }

    func testAMorningThatHurtsChangesTheWord() throws {
        let well: CoachRead = try read("demo/coach/well"), sore: CoachRead = try read("demo/coach/sore"), stop: CoachRead = try read("demo/coach/stop")
        XCTAssertNotEqual(well.brief.call.word, sore.brief.call.word)
        XCTAssertEqual(stop.brief.call.kind, "stop")
        XCTAssertEqual(sore.today.first?.place, "knee")
    }

    func testAPartThatHasChangedShapeIsLeftOutAndTheRestStands() throws {
        let read: CoachRead = try decode("""
        {"generatedAt":"2027-01-09T08:00:00Z","blind":false,"evidence":{},"today":null,"brief":{"day":"2027-01-09","checked":true,"goal":null,
        "call":{"kind":"train","ground":"mauve","word":"Easy","line":"Half an hour.","figures":[{"label":"Easy","value":"30m"},{"label":3}]},
        "reasons":"none","options":[],"watch":["Go slowly.",7],"history":{"title":4},"review":null,"advice":"Not medical advice.",
        "verdict":{"headline":{"word":"Odd","tone":"purple","line":"A line.","about":"Today"},"outings":null}}}
        """)
        XCTAssertEqual(read.brief.call.figures, [CoachFact(label: "Easy", value: "30m")])
        XCTAssertEqual(read.brief.watch, ["Go slowly."])
        XCTAssertNil(read.brief.history)
        XCTAssertNil(read.brief.strength)
        XCTAssertEqual(read.brief.week, [])
        // A tone it has not heard of is never read as a telling-off.
        XCTAssertEqual(read.brief.verdict.headline?.tone, .good)
        XCTAssertEqual(CoachWords.poster(read.brief.call.ground), .cream)
    }

    func testAWriteKeepsTheStudiesThePageAlreadyHas() throws {
        let cards: [String: CoachCard] = try read("demo/evidence"), read: CoachRead = try read("coach")
        XCTAssertNil(read.card("spike"))
        XCTAssertEqual(read.keeping(cards).card("spike")?.id, "spike")
        XCTAssertNil(read.keeping(cards).card(nil))
    }

    func testAnAnswerIsSentAsTheSiteTakesIt() throws {
        var log = CoachWords.answered(.morning) { $0.pain = 6 }
        log = CoachWords.answered(log) { $0.place = "knee" }
        log = CoachWords.answered(log) { $0.limp = true }
        XCTAssertEqual(log.place, "knee")
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? [String: Any]
        XCTAssertEqual(sent?["kind"] as? String, "morning")
        XCTAssertEqual(sent?["pain"] as? Int, 6)
        XCTAssertNil(sent?["energy"])
        // It stopped hurting, so nowhere does.
        let better = CoachWords.answered(log) { $0.pain = 0 }
        XCTAssertNil(better.place)
        XCTAssertEqual(better.limp, false)
    }

    func testEveryNumberOnAScaleCanBeHit() {
        XCTAssertEqual(CoachWords.rows(1...5), [[1, 2, 3, 4, 5]])
        XCTAssertEqual(CoachWords.rows(0...10), [[0, 1, 2, 3, 4, 5], [6, 7, 8, 9, 10]])
        XCTAssertEqual(CoachWords.rows(1...10), [[1, 2, 3, 4, 5], [6, 7, 8, 9, 10]])
    }

    func testWordsCanBeReadOnEveryGround() {
        for ground in CoachWords.grounds.map(\.id) {
            let poster = CoachWords.poster(ground)
            XCTAssertGreaterThanOrEqual(SRRGB.contrast(poster.words, poster.ground), 4.5, ground)
            XCTAssertGreaterThanOrEqual(SRRGB.contrast(poster.quiet, poster.ground), 4.5, ground)
        }
    }

    // MARK: - Goals

    func testTheGoalsAreReadWhole() throws {
        let read: GoalsRead = try read("goals")
        let goal = try XCTUnwrap(read.goals.first)
        XCTAssertEqual(goal.name, "10 km in 48:00")
        XCTAssertEqual(goal.said, "50:03")
        XCTAssertFalse(goal.facts.isEmpty)
        let chart = try XCTUnwrap(goal.road.flatMap { GoalRoadChart($0) })
        XCTAssertGreaterThan(chart.so.count, 20)
        XCTAssertFalse(chart.band.isEmpty)
        for spot in chart.so + chart.ahead + chart.band {
            XCTAssertTrue((0...1).contains(spot.x) && (0...1).contains(spot.y), "\(spot)")
        }
        XCTAssertGreaterThan(chart.target, chart.so.last?.y ?? 1, "quicker is further down")
        XCTAssertEqual(read.offers.map(\.weeks), [4, 8, 12])
        XCTAssertEqual(read.races.count, 4)
        XCTAssertGreaterThan(read.aims.count, 10)
    }

    func testAGoalThereIsNoTimeForSaysWhatWouldDo() throws {
        guard case .no(let refusal) = try read("demo/goals/no") as GoalTried else { return XCTFail("it was let through") }
        XCTAssertNotNil(refusal.due)
        XCTAssertNotNil(refusal.targetWords)
        XCTAssertTrue(refusal.error.contains("long enough"), refusal.error)
        guard case .yes(let card) = try read("demo/goals/yes") as GoalTried else { return XCTFail("it was turned down") }
        XCTAssertNil(card.id)
    }

    func testATargetIsSaidAsTheSiteSaysIt() throws {
        XCTAssertEqual(GoalWords.say("race", 2820), "47:00")
        XCTAssertEqual(GoalWords.say("weight", 78), "78.0 kg")
        XCTAssertEqual(GoalWords.say("bed", -1.5), "22:30")
        XCTAssertEqual(GoalWords.say("sleep", 7.5), "7h 30m")
        XCTAssertEqual(GoalWords.joined([["7", "h"], ["30", "m"]]), "7h 30m")
        XCTAssertEqual(GoalWords.joined([["400", "m"]]), "400 m")
        // And today's own figure comes out the same from both.
        for aim in (try read("goals") as GoalsRead).aims {
            guard let now = aim.now, let words = aim.nowWords, aim.metric != "steps" else { continue }
            XCTAssertEqual(GoalWords.say(aim.metric, now), words, aim.id)
        }
    }

    func testTheSliderStaysInsideWhatIsTaken() throws {
        for aim in (try read("goals") as GoalsRead).aims {
            let reach = GoalWords.reach(aim), first = GoalWords.first(aim)
            XCTAssertGreaterThanOrEqual(reach.lowerBound, aim.min, aim.id)
            XCTAssertLessThanOrEqual(reach.upperBound, aim.max, aim.id)
            XCTAssertTrue(reach.contains(first), "\(aim.id) \(first) \(reach)")
        }
        let spec = GoalWords.start(try XCTUnwrap((try read("goals") as GoalsRead).aims.first), today: "2027-01-09")
        XCTAssertEqual(spec.due, "2027-03-06")
        XCTAssertEqual(spec.sport, "run")
    }

    func testAGoalIsSentBackAsItCame() throws {
        let card = try XCTUnwrap((try read("goals") as GoalsRead).goals.first)
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(card.spec)) as? [String: Any]
        XCTAssertEqual(sent?["metric"] as? String, "race")
        XCTAssertEqual(sent?["target"] as? Double, 2880)
        XCTAssertEqual(sent?["metres"] as? Double, 10_000)
    }
}
