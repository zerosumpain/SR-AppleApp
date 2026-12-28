import XCTest
@testable import SRAppleApp

/// At a place on the plan: the reminder of what is next, staying longer, and
/// the idea for afterwards. Foundation only: the Linux harness runs this file.
///
/// The day, in Rome: the hotel until 09:00, the Pantheon 09:10–10:00, Trevi
/// (nice) 10:20–10:50, the Colosseum with a ticket for 12:00, then lunch-free
/// back at the hotel.
final class TripNextStepTests: XCTestCase {
    private let clock = TripClock("Europe/Rome")
    private let date = "2026-10-27"
    private let hotel = TripLatLng(lat: 41.8955, lng: 12.4722)
    private let pantheon = TripLatLng(lat: 41.8986, lng: 12.4769)
    private let trevi = TripLatLng(lat: 41.9009, lng: 12.4833)
    private let colosseum = TripLatLng(lat: 41.8902, lng: 12.4922)
    private let cloister = TripLatLng(lat: 41.8979, lng: 12.4790)

    private func wish(_ id: String, _ title: String, _ at: TripLatLng, _ minutes: Double, must: Bool = false) -> TripWish {
        TripWish(id: id, title: title, place: TripPlace(name: title, location: at, osmId: nil, address: nil),
                 priority: must ? .must : .nice, durationSec: minutes * 60, partOfDay: .any, fixedDate: nil, fixedStartMin: nil,
                 locked: false, suggested: false, skipped: false, facts: open(), note: nil, sortHint: 0)
    }

    private func open(_ from: Double = 480, _ to: Double = 1200) -> TripFacts {
        let week = Dictionary(uniqueKeysWithValues: (1...7).map { (String($0), [TripOpenRange(openMin: from, closeMin: to)]) })
        return TripFacts(openingHoursText: nil, hours: week, closedDates: [], bookingRequired: nil, bookAheadDays: nil, bookingUrl: nil,
                         officialUrl: nil, priceText: nil, typicalVisitSec: nil, summary: nil, sources: [], checkedAt: nil, depth: "brief", unknown: [])
    }

    private func stop(_ id: String, _ title: String, _ kind: StopKind, _ at: TripLatLng, _ a: Double, _ d: Double,
                      wait: Double = 0, locked: Bool = false) -> PlannedStop {
        PlannedStop(id: id, kind: kind, wishId: kind == .wish ? id : nil, title: title, location: at, arriveMin: a, departMin: d,
                    waitSec: wait * 60, locked: locked, bookingId: nil, warnings: [])
    }

    private func leg(_ from: String, _ to: String, _ minutes: Double) -> PlannedLeg {
        PlannedLeg(fromStopId: from, toStopId: to, mode: .walk, durationSec: minutes * 60, distanceM: nil, estimated: false, line: nil)
    }

    private func day() -> PlannedDay {
        let s = "stay:\(date):start", e = "stay:\(date):end"
        return PlannedDay(date: date, stayId: "h", stops: [
            stop(s, "Hotel Artemide", .stay, hotel, 540, 540),
            stop("pantheon", "Pantheon", .wish, pantheon, 550, 600),
            stop("trevi", "Trevi Fountain", .wish, trevi, 620, 650),
            stop("colosseum", "Colosseum", .wish, colosseum, 680, 810, wait: 40, locked: true),
            stop(e, "Hotel Artemide", .stay, hotel, 850, 850),
        ], legs: [leg(s, "pantheon", 10), leg("pantheon", "trevi", 10), leg("trevi", "colosseum", 20), leg("colosseum", e, 30)], warnings: [])
    }

    private func bundle(places later: [TripWish] = [], laterDate: String = "2026-10-28") -> TripBundle {
        let trip = Trip(id: "t", title: "Rome", destination: "Rome, Italy", timeZone: "Europe/Rome", startDate: date, endDate: "2026-10-29",
                        pace: .normal, modes: [.walk, .transit], status: .active, notes: nil)
        let wishes = [wish("pantheon", "Pantheon", pantheon, 50, must: true), wish("trevi", "Trevi Fountain", trevi, 30),
                      wish("colosseum", "Colosseum", colosseum, 90, must: true)] + later
        let booked = TripBooking(id: "b", wishId: "colosseum", title: "Colosseum", date: date, startMin: 720, endMin: 810, reference: nil,
                                 url: nil, status: .booked)
        let points: [(String, TripLatLng)] = [("stay:h", hotel)] + wishes.map { ($0.id, $0.place!.location) }
        func table(_ mode: TravelMode, _ pick: (Double, Double) -> Double) -> [[Double?]] {
            points.map { a in points.map { b in let l = TripReplan.estimateLeg(a.1, b.1, mode); return pick(l.seconds, l.metres) } }
        }
        let matrix = TravelMatrix(points: points.map(\.0),
                                  seconds: ["walk": table(.walk) { s, _ in s }, "transit": table(.transit) { s, _ in s }],
                                  metres: ["walk": table(.walk) { _, m in m }, "transit": table(.transit) { _, m in m }],
                                  estimated: ["walk": false, "transit": false])
        var days = [day()]
        if !later.isEmpty {
            var t = 560.0
            let s = "stay:\(laterDate):start"
            var stops = [stop(s, "Hotel Artemide", .stay, hotel, 540, 540)]
            for w in later { stops.append(stop(w.id, w.title, .wish, w.place!.location, t, t + 40)); t += 60 }
            days.append(PlannedDay(date: laterDate, stayId: "h", stops: stops,
                                   legs: zip(stops, stops.dropFirst()).map { leg($0.id, $1.id, 15) }, warnings: []))
        }
        return TripBundle(
            trip: trip,
            stays: [TripStay(id: "h", name: "Hotel Artemide", address: nil, location: hotel, fromDate: date, toDate: "2026-10-29", checkInMin: nil, checkOutMin: nil)],
            wishes: wishes, bookings: [booked],
            plan: TripPlanVersion(id: "p", version: 1, createdAt: "", plan: SolvedPlan(days: days, dropped: [], warnings: [], score: 0), changes: []),
            matrices: [date: matrix], etag: "e", tripMatrix: matrix
        )
    }

    private func place(_ id: String, _ name: String, _ at: TripLatLng, kind: String = "church", minutes: Double = 20,
                       facts: TripFacts?? = nil, indoor: Bool? = true, booking: Bool? = nil, status: String = "candidate") -> PackPlace {
        PackPlace(id: id, name: name, kind: kind, tags: [], place: TripPlace(name: name, location: at, osmId: nil, address: nil),
                  why: "A quiet cloister most people walk past. It is free.", neighbourhood: nil, durationMin: minutes, indoor: indoor, kidFriendly: nil,
                  costText: nil, lessVisited: true, bookingRequired: booking, bookAheadDays: nil, facts: facts ?? open(), image: nil, wikidata: nil,
                  sources: [], status: status, rejectReason: nil, wishId: nil, checkedAt: nil)
    }

    private func at(_ minutes: Double) -> Date { clock.date(date, minutes: minutes)! }

    private func atPantheon() -> [String: TripStopMark] {
        ["stay:\(date):start": TripStopMark(leftAt: at(541)), "pantheon": TripStopMark(arrivedAt: at(552))]
    }

    private func step(_ now: Double = 590) throws -> TripNextStep.Step {
        try XCTUnwrap(TripNextStep.step(day: day(), marks: atPantheon(), seen: nil, nowMin: now, clock: clock))
    }

    private func context() -> TripReplan.Context { TripReplan.Context(trip: bundle().trip, stays: bundle().stays, wishes: bundle().wishes, bookings: bundle().bookings, matrix: bundle().tripMatrix!) }

    // MARK: Being there

    func testAnArrivalSaysWhatIsNext() throws {
        let s = try step()
        XCTAssertEqual([s.stopId, s.nextId], ["pantheon", "trevi"])
        XCTAssertEqual(s.remindMin, 595)
        XCTAssertEqual(TripNextStep.reminder(s), .init(title: "Next: Trevi Fountain", body: "Leave Pantheon by 10:00. 10 min walk, there for 10:20."))
    }

    func testNothingIsSaidOnSilence() {
        XCTAssertNil(TripNextStep.step(day: day(), marks: [:], seen: nil, nowMin: 535, clock: clock), "a day with no evidence")
        let left = ["pantheon": TripStopMark(arrivedAt: at(552), leftAt: at(601))]
        XCTAssertNil(TripNextStep.step(day: day(), marks: left, seen: nil, nowMin: 605, clock: clock), "on the way")
        let gone = TripNextStep.Seen(at: colosseum, minute: 595)
        XCTAssertNil(TripNextStep.step(day: day(), marks: atPantheon(), seen: gone, nowMin: 596, clock: clock), "seen well away")
    }

    func testTheMorningStartsAtTheStay() throws {
        var d = day()
        d.stops.insert(stop("meal:\(date):breakfast", "Breakfast", .meal, hotel, 510, 540), at: 1)
        d.legs.insert(leg("a", "b", 0), at: 0)
        let s = try XCTUnwrap(TripNextStep.step(day: d, marks: [:], seen: .init(at: hotel, minute: 520), nowMin: 530, clock: clock))
        XCTAssertEqual(s.nextId, "pantheon", "breakfast at the hotel is not somewhere to go")
        XCTAssertEqual(s.leaveMin, 540)
        XCTAssertNil(TripNextStep.step(day: d, marks: [:], seen: .init(at: colosseum, minute: 520), nowMin: 530, clock: clock))
    }

    func testStandingAtAStopIsBeingThere() {
        func at(_ p: TripLatLng, _ m: Double) -> TripNextStep.Seen { .init(at: p, minute: m) }
        let d = day()
        XCTAssertEqual(TripNextStep.standing(day: d, marks: [:], fixes: [at(hotel, 540), at(pantheon, 552)], nowMin: 560, earlyLimitMin: 90, ahead: 1), 1)
        XCTAssertNil(TripNextStep.standing(day: d, marks: [:], fixes: [at(pantheon, 552)], nowMin: 555, earlyLimitMin: 90, ahead: 1), "passing")
        XCTAssertNil(TripNextStep.standing(day: d, marks: [:], fixes: [at(pantheon, 552), at(trevi, 558)], nowMin: 560, earlyLimitMin: 90, ahead: 1))
        XCTAssertNil(TripNextStep.standing(day: d, marks: [:], fixes: [at(colosseum, 552)], nowMin: 562, earlyLimitMin: 90, ahead: 1), "two hours early")
        XCTAssertNil(TripNextStep.standing(day: d, marks: atPantheon(), fixes: [at(pantheon, 552)], nowMin: 562, earlyLimitMin: 90, ahead: 1), "already known")
    }

    // MARK: Staying

    func testABookingCapsTheStay() throws {
        let last = try XCTUnwrap(TripNextStep.lastLeave(day: day(), here: 1, context: context()))
        XCTAssertEqual(last.slotMin, 720)
        // Over the pace's walking limit, so by transit, and ten minutes in hand.
        let ride = js.ceil(TripReplan.estimateLeg(pantheon, colosseum, .transit).seconds / 60)
        XCTAssertEqual(last.minute, 720 - ride - 10)
        let s = try step(596)
        let half = try XCTUnwrap(TripNextStep.until(minutes: 30, step: s, day: day(), nowMin: 596, last: last))
        XCTAssertEqual(half, .init(minute: 626, heldBy: nil))
        let long = try XCTUnwrap(TripNextStep.until(minutes: 120, step: s, day: day(), nowMin: 596, last: last))
        XCTAssertEqual(long.minute, last.minute)
        XCTAssertTrue(TripNextStep.stayingLine(long).hasSuffix("to make Colosseum at 12:00"))
        XCTAssertNil(TripNextStep.until(minutes: 15, step: s, day: day(), nowMin: last.minute, last: last), "no time to give")
        XCTAssertEqual(TripNextStep.until(minutes: nil, step: s, day: day(), nowMin: 596, last: nil)?.minute, 850, "as long as we like")
    }

    func testAskedEarlyItIsLongerThanThePlan() throws {
        XCTAssertEqual(TripNextStep.until(minutes: 15, step: try step(560), day: day(), nowMin: 560, last: nil)?.minute, 615)
    }

    func testAShortStayMovesTheDayAndKeepsEveryStop() throws {
        let s = try step()
        guard case .fits(let option) = TripNextStep.staying(day: day(), step: s, until: 610, marks: atPantheon(), context: context()) else {
            return XCTFail("ten minutes more fits")
        }
        XCTAssertEqual(TripNextStep.toCome(option.day, after: "pantheon"), ["trevi", "colosseum"])
        XCTAssertEqual(option.day.stops.first { $0.id == "pantheon" }?.departMin, 610)
        let ticket = try XCTUnwrap(option.day.stops.first { $0.id == "colosseum" })
        XCTAssertEqual(ticket.arriveMin + ticket.waitSec / 60, 720, "the ticket has not moved")
    }

    func testALongStayIsOfferedNotDone() throws {
        let last = try XCTUnwrap(TripNextStep.lastLeave(day: day(), here: 1, context: context()))
        guard case .costs(let option) = TripNextStep.staying(day: day(), step: try step(), until: last.minute, marks: atPantheon(), context: context()) else {
            return XCTFail("Trevi cannot fit any more")
        }
        let best = try XCTUnwrap(option)
        XCTAssertEqual(TripNextStep.toCome(best.day, after: "pantheon"), ["colosseum", "trevi"])
        let idea = try XCTUnwrap(TripNextIdeas.carryOn(best, bundle: bundle(), step: try step()))
        XCTAssertEqual(idea.title, "On to Colosseum")
        XCTAssertTrue(idea.line.hasSuffix("Trevi Fountain comes later, and everything still fits."), idea.line)
        var without = best
        without.day.stops.removeAll { $0.id == "trevi" }
        without.dropped = ["trevi"]
        XCTAssertTrue(try XCTUnwrap(TripNextIdeas.carryOn(without, bundle: bundle(), step: try step())).line.contains("Leaves out Trevi Fountain"))
    }

    // MARK: Ideas

    private func input(_ b: TripBundle, _ places: [PackPlace], leave: Double = 610, wet: Bool = false, refused: Set<String> = []) throws -> TripNextIdeas.Input {
        TripNextIdeas.Input(bundle: b, dayFor: { b.day($0) }, day: day(), step: try step(), marks: atPantheon(), leaveMin: leave,
                            places: places, refused: refused, wet: wet, newId: { "new" })
    }

    func testANearbyPlaceThatFitsIsOffered() throws {
        let idea = try XCTUnwrap(TripNextIdeas.best(try input(bundle(), [place("c", "Quiet Cloister", cloister)])))
        XCTAssertEqual(idea.title, "Quiet Cloister")
        XCTAssertEqual(idea.placeId, "c")
        let new = try XCTUnwrap(idea.option.days.first)
        XCTAssertEqual(TripNextStep.toCome(new, after: "pantheon"), ["new", "trevi", "colosseum"])
        let ticket = try XCTUnwrap(new.stops.first { $0.id == "colosseum" })
        XCTAssertLessThanOrEqual(ticket.arriveMin, 720)
        XCTAssertTrue(idea.line.contains("A quiet cloister most people walk past."), idea.line)
        XCTAssertTrue(idea.line.hasSuffix("Everything else today still fits."), idea.line)
        XCTAssertFalse(idea.line.contains("It is free"), "one sentence")
    }

    func testAnIdeaMayTakeTheNextStopsPlaceAndSaysSo() throws {
        let idea = try XCTUnwrap(TripNextIdeas.best(try input(bundle(), [place("c", "Quiet Cloister", cloister, minutes: 45)], leave: 625)))
        XCTAssertEqual(idea.option.dropped, ["trevi"])
        XCTAssertTrue(idea.line.contains("Instead of Trevi Fountain"), idea.line)
        XCTAssertEqual(TripNextStep.toCome(idea.option.days[0], after: "pantheon"), ["new", "colosseum"])
    }

    func testWhatDoesNotFitIsNeverOffered() throws {
        let far = TripLatLng(lat: 41.93, lng: 12.45)
        let bad = [
            place("long", "A whole museum", cloister, minutes: 200),
            place("far", "Far away", far),
            place("shut", "Shut", cloister, facts: open(1000, 1200)),
            place("book", "Needs booking", cloister, booking: true),
            place("used", "Used", cloister, status: "planned"),
            place("meal", "A trattoria", cloister, kind: "food"),
        ]
        XCTAssertNil(TripNextIdeas.best(try input(bundle(), bad)))
        XCTAssertNil(TripNextIdeas.best(try input(bundle(), [place("c", "Quiet Cloister", cloister)], refused: ["place:c"])))
    }

    func testUnknownHoursAreSaid() throws {
        let idea = try XCTUnwrap(TripNextIdeas.best(try input(bundle(), [place("c", "Quiet Cloister", cloister, facts: .some(nil))])))
        XCTAssertTrue(idea.line.contains("Opening hours aren't on record."), idea.line)
    }

    func testRainPrefersIndoors() throws {
        let garden = place("a", "Garden", cloister, kind: "park", indoor: false)
        let church = place("b", "Church", TripLatLng(lat: 41.8972, lng: 12.4795), indoor: true)
        XCTAssertEqual(try XCTUnwrap(TripNextIdeas.best(try input(bundle(), [garden, church], wet: true))).title, "Church")
    }

    func testALaterDaysStopNearbyComesForward() throws {
        let b = bundle(places: [wish("minerva", "Santa Maria sopra Minerva", cloister, 20), wish("other", "Villa", TripLatLng(lat: 41.93, lng: 12.45), 40)])
        let idea = try XCTUnwrap(TripNextIdeas.best(try input(b, [])))
        XCTAssertEqual(idea.source, .laterDay)
        XCTAssertNil(idea.wish)
        XCTAssertEqual(idea.option.days.map(\.date), [date, "2026-10-28"])
        XCTAssertFalse(idea.option.days[1].stops.contains { $0.wishId == "minerva" })
    }

    func testAnIdeaIsWorkedOutAgainWhenTaken() throws {
        let i = try input(bundle(), [place("c", "Quiet Cloister", cloister)])
        let idea = try XCTUnwrap(TripNextIdeas.best(i))
        var later = i
        later.leaveMin = 614
        later.newId = { "another" }
        later.refused = ["place:c"]
        let taken = try XCTUnwrap(TripNextIdeas.again(idea, later))
        XCTAssertEqual(taken.wish?.id, "new", "one place, one id")
        XCTAssertEqual(taken.option.days[0].stops.first { $0.id == "pantheon" }?.departMin, 614)
        later.leaveMin = 700
        XCTAssertNil(TripNextIdeas.again(idea, later), "too late now")
    }

    func testAfterTheStay() throws {
        let s = try step()
        let idea = try XCTUnwrap(TripNextIdeas.best(try input(bundle(), [place("c", "Quiet Cloister", cloister)])))
        let both = TripNextStep.after(s, fits: true, idea: idea)
        XCTAssertEqual(both.title, "Ready to move on?")
        XCTAssertTrue(both.body.hasPrefix("Trevi Fountain: 10 min walk, there for 10:20. Or Quiet Cloister: "), both.body)
        XCTAssertEqual(TripNextStep.after(s, fits: true, idea: nil).title, "Time for Trevi Fountain?")
        XCTAssertTrue(TripNextStep.after(s, fits: false, idea: nil).body.contains("no longer fits today"))
    }

    func testAnIdeaSurvivesBeingKept() throws {
        let idea = try XCTUnwrap(TripNextIdeas.best(try input(bundle(), [place("c", "Quiet Cloister", cloister)])))
        XCTAssertEqual(try JSONDecoder().decode(TripNextIdeas.Idea.self, from: JSONEncoder().encode(idea)), idea)
    }
}
