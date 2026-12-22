import XCTest
import CoreLocation
import MapKit
@testable import SRAppleApp

/// The Family tab's model: what the site files for this person, and the few
/// things the phone decides for itself — where a line may be drawn, how a
/// figure reads, what a battery level says.
final class FamilyTests: XCTestCase {

    private func person(_ json: String) throws -> FamilyPerson {
        try JSONDecoder().decode(FamilyPerson.self, from: Data(json.utf8))
    }

    // MARK: - Decoding

    func testAPersonDecodesWithSelfRenamed() throws {
        let p = try person(#"{"subject":"sam","name":"Sam","self":true,"status":"out","line":"At School · seen 3m ago","batteryPct":64,"lastSeenAt":"2026-09-26T09:00:00Z","position":{"lat":40.77,"lon":-73.97,"at":"2026-09-26T09:00:00Z"},"today":{"firstOut":"08:12","minutesOut":125,"distanceKm":4.26,"stops":["Home","School"],"trail":[[40.77,-73.97,1790000000]]}}"#)
        XCTAssertTrue(p.isSelf)
        XCTAssertEqual(p.initial, "Sa")
        XCTAssertEqual(p.position?.coordinate.latitude, 40.77)
        XCTAssertEqual(p.today?.stops, ["Home", "School"])
    }

    func testSomebodyNotSharingDecodesWithNothingButTheirName() throws {
        let p = try person(#"{"subject":"pat","name":"Pat","self":false,"status":"off","line":"Not sharing their location.","batteryPct":null,"lastSeenAt":null,"position":null,"today":null}"#)
        XCTAssertFalse(p.sharing)
        XCTAssertNil(p.position)
        XCTAssertNil(p.batteryPct)
        XCTAssertNil(p.today)
    }

    func testNoViewYetDecodesAsNil() throws {
        let r = try JSONDecoder().decode(HouseholdViewResponse.self, from: Data(#"{"view":null,"updated":null}"#.utf8))
        XCTAssertNil(r.view)
    }

    func testTheDemoHouseholdDecodesAndCoversEveryState() {
        let view = SRDemoFixtures.householdView(now: Date()).view
        XCTAssertNotNil(view)
        XCTAssertEqual(Set(view?.people.map(\.status) ?? []), ["out", "home", "unknown", "off"])
        XCTAssertEqual(view?.people.first?.isSelf, true)
        XCTAssertEqual(view?.placed.count, 4, "somebody not sharing has no pin")
    }

    // MARK: - Where a line may be drawn

    func testATrailBreaksAtAGapAndDropsALoneFix() {
        let today = FamilyPerson.Today(firstOut: nil, minutesOut: 0, distanceKm: 0, stops: [], trail: [
            [51.0, 0, 1000], [51.001, 0, 1060], [51.002, 0, 1120],
            // Twenty minutes later: a new stretch.
            [51.1, 0, 2320], [51.101, 0, 2380],
            // And a lone fix after another hole draws nothing.
            [51.3, 0, 5000],
        ])
        let segments = today.segments()
        XCTAssertEqual(segments.map(\.count), [3, 2])
    }

    func testTheDemoWalkBreaksWhereItsHoleIs() {
        let walker = SRDemoFixtures.householdView(now: Date()).view?.people.first
        XCTAssertEqual(walker?.today?.segments().count, 2)
    }

    // MARK: - Figures

    func testTimeOutAndDistanceRead() {
        let make = { (mins: Int, km: Double) in FamilyPerson.Today(firstOut: nil, minutesOut: mins, distanceKm: km, stops: [], trail: []) }
        XCTAssertEqual(make(0, 0).timeOut, "—")
        XCTAssertEqual(make(40, 0).timeOut, "40m")
        XCTAssertEqual(make(125, 0).timeOut, "2h 05m")
        XCTAssertEqual(make(0, 0).distance, "—")
        XCTAssertEqual(make(0, 4.25).distance, "4.2 km")
        XCTAssertEqual(make(0, 12.4).distance, "12 km")
    }

    func testTheSummaryNamesOnlyStatesSomebodyHas() throws {
        let view = try XCTUnwrap(SRDemoFixtures.householdView(now: Date()).view)
        XCTAssertEqual(view.summary, "1 home · 2 out · 1 not seen lately · 1 not sharing")
        let empty = HouseholdView(generatedAt: "", viewer: "owner", people: [])
        XCTAssertEqual(empty.summary, "Nobody yet")
    }

    // MARK: - Battery

    func testBatteryGlyphAndLowThreshold() {
        XCTAssertEqual(BatteryReading.symbol(5), "battery.0percent")
        XCTAssertEqual(BatteryReading.symbol(50), "battery.50percent")
        XCTAssertEqual(BatteryReading.symbol(100), "battery.100percent")
        XCTAssertTrue(BatteryReading.isLow(20))
        XCTAssertFalse(BatteryReading.isLow(21))
    }

    @MainActor func testAFixCarriesWholePercentOrNothing() {
        XCTAssertEqual(LocationCollector.batteryPercent(level: 0.644), 64)
        XCTAssertEqual(LocationCollector.batteryPercent(level: 1), 100)
        XCTAssertNil(LocationCollector.batteryPercent(level: -1), "the simulator answers -1")
    }

    func testAQueuedFixFromBeforeBatteryStillDecodes() throws {
        // The outbox persists LocationRecords: an upgrade must not throw away
        // what an older build queued.
        let old = try JSONDecoder().decode(LocationRecord.self, from: Data(#"{"id":"a","recorded":"2026-09-26T09:00:00Z","latitude":51,"longitude":0,"accuracy":5,"speed":0,"moving":false}"#.utf8))
        XCTAssertNil(old.battery)
        let encoded = String(decoding: try JSONEncoder().encode(old), as: UTF8.self)
        XCTAssertFalse(encoded.contains("battery"), "no battery is sent as no key, which every pilot accepts")
    }

    // MARK: - Who is moving

    func testMovingDecodesAndIsOptional() throws {
        let json = #"{"subject":"sam","name":"Sam","self":false,"status":"out","line":"x","batteryPct":null,"lastSeenAt":null,"position":{"lat":1,"lon":2,"at":"2026-09-26T09:00:00Z"},"moving":{"mode":"vehicle","speedKmh":48,"since":"2026-09-26T08:55:00Z"},"today":null}"#
        let sam = try JSONDecoder().decode(FamilyPerson.self, from: Data(json.utf8))
        XCTAssertEqual(sam.moving?.verb, "travelling")
        XCTAssertEqual(sam.movingLead, "Sam is travelling")
        let older = #"{"subject":"sam","name":"Sam","self":true,"status":"home","line":"x","batteryPct":null,"lastSeenAt":null,"position":null,"today":null}"#
        XCTAssertNil(try JSONDecoder().decode(FamilyPerson.self, from: Data(older.utf8)).moving, "a site older than moving")
    }

    func testTheDemoHouseholdHasSomebodyMoving() {
        let view = SRDemoFixtures.householdView(now: Date()).view
        XCTAssertEqual(view?.moving.map(\.subject), ["alex"])
        XCTAssertEqual(view?.moving.first?.movingLead, "You are walking", "your own card says you")
    }

    func testAPlaceIsPhrasedStreetThenTownWithoutRepeats() {
        XCTAssertEqual(PlaceNamer.phrase(street: "Station Road", area: "Bank Top", town: "Darlington"), "Station Road, Darlington")
        XCTAssertEqual(PlaceNamer.phrase(street: nil, area: "Bank Top", town: "Darlington"), "Bank Top, Darlington")
        XCTAssertEqual(PlaceNamer.phrase(street: nil, area: nil, town: "Darlington"), "Darlington")
        XCTAssertEqual(PlaceNamer.phrase(street: "Darlington", area: nil, town: "Darlington"), "Darlington")
        XCTAssertNil(PlaceNamer.phrase(street: nil, area: " ", town: nil))
        XCTAssertEqual(PlaceNamer.key(lat: 54.52345, lon: -1.55432), "54.523,-1.554")
    }

    // MARK: - Today's places

    /// A person at a spot, for the grouping tests. `moving` makes them a walker.
    private func at(_ name: String, _ line: String, status: String = "out", lat: Double = 51, lon: Double = 0,
                    isSelf: Bool = false, moving: Bool = false) throws -> FamilyPerson {
        let walk = moving ? #","moving":{"mode":"walking","speedKmh":5,"since":"2026-09-27T08:00:00Z"}"# : ""
        return try person(#"{"subject":"\#(name.lowercased())","name":"\#(name)","self":\#(isSelf),"status":"\#(status)","line":"\#(line)","batteryPct":80,"lastSeenAt":"2026-09-27T08:10:00Z","position":{"lat":\#(lat),"lon":\#(lon),"at":"2026-09-27T08:10:00Z"},"today":null\#(walk)}"#)
    }

    /// The Family page's sentence, from the words the site sends.
    @MainActor func testTheFamilysSentenceInTheSitesOwnWords() throws {
        func ago(_ minutes: Double) -> String { ISO8601DateFormatter().string(from: Date().addingTimeInterval(-minutes * 60)) }
        func one(_ name: String, _ line: String, _ status: String, _ minutes: Double, me: Bool = false, at lat: Double) -> String {
            #"{"subject":"\#(name.lowercased())","name":"\#(name)","self":\#(me),"status":"\#(status)","line":"\#(line)","batteryPct":80,"lastSeenAt":"\#(ago(minutes))","position":{"lat":\#(lat),"lon":0,"at":"\#(ago(minutes))"},"today":null}"#
        }
        func said(_ people: [String]) throws -> String {
            let json = #"{"generatedAt":"2026-12-22T09:00:00Z","viewer":"owner","people":[\#(people.joined(separator: ","))]}"#
            return FamilyLine.sentence(FamilyLine.places(try JSONDecoder().decode(HouseholdView.self, from: Data(json.utf8)))).spoken
        }
        let alex = one("Alex", "At home · location just now", "home", 1, me: true, at: 51)
        // Half an hour without a word is "unknown" to the site. A phone lying
        // still sends nothing: under two hours it is taken to be there yet.
        XCTAssertEqual(try said([alex, one("Sam", "Last at home · location 47m ago", "unknown", 47, at: 51)]), "Everyone is home.")
        XCTAssertEqual(try said([alex, one("Sam", "Last at School · location 1h ago", "unknown", 70, at: 52)]), "Sam is at School. You’re home.")
        XCTAssertEqual(try said([alex, one("Sam", "Last at home · location 9h ago", "unknown", 540, at: 51)]), "Sam was last at home. You’re home.")
        XCTAssertEqual(try said([alex, one("Sam", "2.5 km from home · location 12m ago", "out", 12, at: 52)]), "Sam is 2.5 km from home. You’re home.")
        XCTAssertEqual(try said([alex, one("Sam", "Last 4 km from home · location 3h ago", "unknown", 180, at: 52)]),
                       "Sam was last 4 km from home. You’re home.")
    }

    func testTheSitesPlaceIsReadFromTheLine() throws {
        XCTAssertEqual(try at("Sam", "At School · seen 6m ago").placeName, "School")
        XCTAssertEqual(try at("Alex", "Bethesda Terrace · seen 2m ago").placeName, "Bethesda Terrace")
        XCTAssertEqual(try at("Robin", "At home · seen 4m ago", status: "home").placeName, "Home")
        XCTAssertEqual(try at("Kit", "Last at The Reservoir · 2h ago", status: "unknown").placeName, "The Reservoir")
        XCTAssertNil(try at("Pat", "Not sharing their location.", status: "off").placeName)
        XCTAssertEqual(try at("Sam", "At School · seen 6m ago").seenLine, "Seen 6m ago")
        // Nowhere the site has a name for, now and a while ago.
        XCTAssertEqual(try at("Sam", "2.5 km from home · location 12m ago").placeName, "2.5 km from home")
        XCTAssertEqual(try at("Kit", "Last 4 km from home · location 3h ago", status: "unknown").placeName, "4 km from home")
    }

    func testTheDemoHouseholdGroupsYouFirstThenHome() {
        let view = SRDemoFixtures.householdView(now: Date()).view
        // Kit has not been heard from for two hours: placed where last seen,
        // the circle's edge saying how long ago, not left out as "unknown".
        XCTAssertEqual(view?.places().map(\.name), ["Bethesda Terrace", "Home", "School", "The Reservoir"])
        XCTAssertEqual(view?.absent.map(\.name), ["Pat"])
        XCTAssertEqual(view?.absentLines, ["Pat isn't sharing their location."])
    }

    func testAStillPhoneAtHomeIsHomeNotUnseen() throws {
        // A phone lying still sends nothing, and the site calls that unknown.
        let me = try at("Alex", "Last at home · 3h ago", status: "unknown", isSelf: true)
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [me])
        XCTAssertEqual(view.places().map(\.name), ["Home"])
        XCTAssertEqual(view.places().first?.isHome, true)
        XCTAssertTrue(view.absent.isEmpty)
    }

    func testNobodyIsPlacedWithoutAPlace() throws {
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("Kit", "Not seen lately.", status: "unknown"),
            try at("Pat", "Not sharing their location.", status: "off"),
        ])
        XCTAssertTrue(view.places().isEmpty)
        XCTAssertEqual(view.absent.map(\.name), ["Kit", "Pat"])
    }

    func testTheEdgeSaysHowLongAgo() throws {
        let seen = ISO8601DateFormatter().date(from: "2026-09-27T08:10:00Z")!
        let p = try at("Sam", "At School · seen 6m ago")
        XCTAssertEqual(p.freshness(now: seen.addingTimeInterval(59 * 60)), .fresh)
        XCTAssertEqual(p.freshness(now: seen.addingTimeInterval(61 * 60)), .aging)
        XCTAssertEqual(p.freshness(now: seen.addingTimeInterval(2 * 3600)), .stale)
        let never = try person(#"{"subject":"pat","name":"Pat","self":false,"status":"off","line":"Not sharing their location.","batteryPct":null,"lastSeenAt":null,"position":null,"today":null}"#)
        XCTAssertEqual(never.freshness(now: seen), .unknown)
    }

    func testTwoPeopleAtOneSavedPlaceAreOneGroup() throws {
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("Sam", "At School · seen 6m ago", lat: 51),
            try at("Kit", "At school · seen 1m ago", lat: 52),
        ])
        XCTAssertEqual(view.places().map(\.name), ["School"])
        XCTAssertEqual(view.places().first?.people.map(\.name), ["Sam", "Kit"])
    }

    func testPeopleStandingTogetherMergeUnderTheSavedPlacesName() throws {
        // ~55 m apart: one matched to a saved place, one not.
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("Robin", "Station Road · seen 1m ago", lat: 51.0005, isSelf: true),
            try at("Sam", "At Café Nero · seen 2m ago", lat: 51.0),
        ])
        let places = view.places()
        XCTAssertEqual(places.map(\.name), ["Café Nero"])
        XCTAssertEqual(places.first?.people.map(\.name), ["Robin", "Sam"], "you first within a place")
    }

    func testHomeAndWalkersNeverMergeByDistance() throws {
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("Robin", "At home · seen 4m ago", status: "home", lat: 51.0),
            try at("Sam", "At The Park · seen 2m ago", lat: 51.0005),
            try at("Alex", "Park Lane · seen 1m ago", lat: 51.0004, moving: true),
        ])
        XCTAssertEqual(view.places().map(\.name), ["Home", "The Park", "Park Lane"])
        XCTAssertEqual(view.places().last?.isMoving, true)
    }

    func testFarApartPeopleStaySeparateAndBiggerGroupsComeFirst() throws {
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("Kit", "At The Gym · seen 3m ago", lat: 52),
            try at("Sam", "At School · seen 6m ago", lat: 51),
            try at("Pat", "At School · seen 5m ago", lat: 51.0001),
        ])
        XCTAssertEqual(view.places().map(\.name), ["School", "The Gym"])
    }

    // MARK: - Initials

    func testInitialsTellAFamilyApart() throws {
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("Karen Kelly", "At home · seen 4m ago", status: "home"),
            try at("John Kelly", "At home · seen 2m ago", status: "home", isSelf: true),
            try at("Jennifer Kelly", "At home · seen 3m ago", status: "home"),
            try at("Finn Kelly", "At School · seen 6m ago"),
        ])
        let initials = view.initials
        // Two letters of the first name: Jo, Ka, Je, Fi.
        XCTAssertEqual(initials["john kelly"], "Jo")
        XCTAssertEqual(initials["karen kelly"], "Ka")
        XCTAssertEqual(initials["jennifer kelly"], "Je")
        XCTAssertEqual(initials["finn kelly"], "Fi")
    }

    func testTwoNamesThatStartAlikeStillReadDifferently() throws {
        let view = HouseholdView(generatedAt: "", viewer: "owner", people: [
            try at("John Kelly", "At home · seen 2m ago", status: "home", isSelf: true),
            try at("Joan Kelly", "At home · seen 3m ago", status: "home"),
            try at("Jonah Kelly", "At home · seen 4m ago", status: "home"),
        ])
        let initials = view.initials
        XCTAssertEqual(initials["john kelly"], "Jo", "you keep the plain form")
        XCTAssertEqual(initials["joan kelly"], "JK")
        XCTAssertEqual(initials["jonah kelly"], "Jon")
    }

    func testOneWordNamesAreTwoLettersAndTheDemoIsUnique() {
        let view = SRDemoFixtures.householdView(now: Date()).view
        let initials = view?.initials ?? [:]
        XCTAssertEqual(initials["alex"], "Al")
        XCTAssertEqual(Set(initials.values).count, initials.count, "every person reads differently")
    }

    func testThePastDaysDecodeAndRead() throws {
        let p = try person("""
        {"subject":"sam","name":"Sam","self":false,"status":"home","line":"At home","batteryPct":null,"lastSeenAt":null,
         "position":null,"today":null,
         "days":[{"date":"2026-09-26","firstOut":"07:48","minutesOut":125,"distanceKm":4.26,"stops":["Home","School"]},
                 {"date":"2026-09-24","firstOut":null,"minutesOut":0,"distanceKm":0,"stops":[]}]}
        """)
        XCTAssertEqual(p.days?.count, 2)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let now = ISO8601DateFormatter().date(from: "2026-09-27T10:00:00Z")!
        XCTAssertEqual(p.days?[0].label(now: now, calendar: calendar), "Yesterday")
        XCTAssertEqual(p.days?[0].timeOut, "2h 05m")
        XCTAssertEqual(p.days?[0].distance, "4.3 km")
        XCTAssertEqual(p.days?[1].timeOut, "—")
    }

    func testAPersonFromAnOlderSiteHasNoDays() throws {
        let p = try person("""
        {"subject":"sam","name":"Sam","self":false,"status":"home","line":"At home","batteryPct":null,"lastSeenAt":null,"position":null,"today":null}
        """)
        XCTAssertNil(p.days)
    }
}

/// The family view a cold start opens on, and what counts as the server
/// refusing this phone (the only failure that takes the family off the map).
final class FamilyViewCacheTests: XCTestCase {
    private var file: URL!

    override func setUp() {
        super.setUp()
        file = FileManager.default.temporaryDirectory.appendingPathComponent("family-view-\(UUID().uuidString).json")
    }

    override func tearDown() {
        FamilyViewCache.clear(at: file)
        super.tearDown()
    }

    func testAViewComesBackAsItWasSaved() throws {
        let demo = SRDemoFixtures.householdView(now: Date())
        let view = try XCTUnwrap(demo.view)
        let now = Date()
        FamilyViewCache.save(view: view, updated: demo.updated, now: now, to: file)
        let entry = try XCTUnwrap(FamilyViewCache.load(now: now, from: file))
        XCTAssertEqual(entry.view, view, "every person, position and trail survives the round trip")
        XCTAssertEqual(entry.updated, demo.updated)
    }

    func testAViewOlderThanTwelveHoursIsNotShown() throws {
        let view = try XCTUnwrap(SRDemoFixtures.householdView(now: Date()).view)
        let saved = Date()
        FamilyViewCache.save(view: view, updated: nil, now: saved, to: file)
        XCTAssertNotNil(FamilyViewCache.load(now: saved.addingTimeInterval(FamilyViewCache.maxAge - 60), from: file))
        XCTAssertNil(FamilyViewCache.load(now: saved.addingTimeInterval(FamilyViewCache.maxAge + 60), from: file))
    }

    func testNothingSavedOrSomethingUnreadableIsNoView() throws {
        XCTAssertNil(FamilyViewCache.load(from: file))
        try Data("not json".utf8).write(to: file)
        XCTAssertNil(FamilyViewCache.load(from: file))
    }

    func testClearingRemovesIt() throws {
        let view = try XCTUnwrap(SRDemoFixtures.householdView(now: Date()).view)
        FamilyViewCache.save(view: view, updated: nil, to: file)
        FamilyViewCache.clear(at: file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testOnlyARefusalTakesTheFamilyAway() {
        XCTAssertTrue(FamilyStore.isRefusal(CompanionError.response(401, "expired")))
        XCTAssertTrue(FamilyStore.isRefusal(CompanionError.response(403, "not in the family")))
        XCTAssertFalse(FamilyStore.isRefusal(CompanionError.response(502, "bad gateway")))
        XCTAssertFalse(FamilyStore.isRefusal(URLError(.networkConnectionLost)), "the first request after a wake")
        XCTAssertFalse(FamilyStore.isRefusal(URLError(.timedOut)))
    }
}

/// How the family maps frame their people: never closer than a neighbourhood
/// (one pin used to zoom to the rooftops), never fitted to the trails.
final class FamilyMapFramingTests: XCTestCase {
    private let home = CLLocationCoordinate2D(latitude: 54.5196, longitude: -1.5720)

    private func metresAcross(_ region: MKCoordinateRegion) -> (ns: Double, ew: Double) {
        (region.span.latitudeDelta * 111_320,
         region.span.longitudeDelta * 111_320 * cos(region.center.latitude * .pi / 180))
    }

    func testOnePersonOpensAtTheirMinimumNotTheRooftops() throws {
        let region = try XCTUnwrap(FamilyMapFraming.region([home], minSpanMetres: FamilyMapFraming.personSpan))
        let across = metresAcross(region)
        XCTAssertEqual(across.ns, 2_000, accuracy: 1)
        XCTAssertEqual(across.ew, 2_000, accuracy: 1)
        XCTAssertEqual(region.center.latitude, home.latitude, accuracy: 1e-9)
    }

    func testEveryoneAtHomeIsANeighbourhoodNotAHouse() throws {
        let region = try XCTUnwrap(FamilyMapFraming.region([home, home, home], minSpanMetres: FamilyMapFraming.familySpan))
        XCTAssertEqual(metresAcross(region).ns, 1_500, accuracy: 1)
    }

    func testPeopleSpreadOutAreAllInWithAMargin() throws {
        let school = CLLocationCoordinate2D(latitude: 54.5600, longitude: -1.5200) // about 5 km away
        let region = try XCTUnwrap(FamilyMapFraming.region([home, school], minSpanMetres: FamilyMapFraming.familySpan))
        XCTAssertEqual(region.span.latitudeDelta, (school.latitude - home.latitude) * FamilyMapFraming.margin, accuracy: 1e-9)
        XCTAssertEqual(region.span.longitudeDelta, (school.longitude - home.longitude) * FamilyMapFraming.margin, accuracy: 1e-9)
        XCTAssertEqual(region.center.latitude, (home.latitude + school.latitude) / 2, accuracy: 1e-9)
    }

    func testNoPeopleNoRegion() {
        XCTAssertNil(FamilyMapFraming.region([], minSpanMetres: FamilyMapFraming.familySpan))
    }

    func testTheCameraIgnoresJitterButNotARealMove() throws {
        func person(_ lat: Double, _ lon: Double) throws -> FamilyPerson {
            try JSONDecoder().decode(FamilyPerson.self, from: Data("""
            {"subject":"sam","name":"Sam","self":false,"status":"out","line":"x","batteryPct":null,"lastSeenAt":null,
             "position":{"lat":\(lat),"lon":\(lon),"at":"2026-10-20T18:00:00Z"},"today":null}
            """.utf8))
        }
        let here = FamilyMapFraming.key([try person(54.51960, -1.57200)])
        XCTAssertEqual(FamilyMapFraming.key([try person(54.51962, -1.57203)]), here, "a few metres of GPS wobble")
        XCTAssertNotEqual(FamilyMapFraming.key([try person(54.52300, -1.57200)]), here, "about 400 m north")
    }
}
