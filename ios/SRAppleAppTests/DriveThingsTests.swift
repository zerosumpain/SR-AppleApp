import XCTest
@testable import SRAppleApp

/// Drive's search over everything, and its graph (`DriveThingsLogic.swift`).
/// What these hold: the question is the one SR-Jkai-Core reads, its answer is
/// read whole, a thing opens where the phone has a screen for it, and the graph
/// is placed exactly as Drive places it on the site.
final class DriveThingsTests: XCTestCase {

    private func thing(_ ref: String, day: String? = nil, until: String? = nil, href: String? = nil) -> Thing {
        Thing(ref: ref, kind: String(ref.prefix { $0 != ":" }), title: "T", says: "", day: day, until: until, href: href, names: [], photos: nil, why: nil)
    }

    func testAsksWhatTheSiteAsks() {
        XCTAssertEqual(ThingsLogic.search(" ski & sun "), "api/jkai/intel/things?q=ski%20%26%20sun&limit=24")
        XCTAssertEqual(ThingsLogic.search("", names: ["a", "place-kraków"], any: true, kind: "email", from: 24),
                       "api/jkai/intel/things?names=a%2Cplace-krak%C3%B3w&match=any&kind=email&limit=24&from=24")
        XCTAssertEqual(ThingsLogic.search("x", names: ["a"], any: true), "api/jkai/intel/things?q=x&names=a&limit=24")
        XCTAssertEqual(ThingsLogic.search("knee", deeper: true), "api/jkai/intel/things?q=knee&limit=24&meaning=1")
        XCTAssertEqual(ThingsLogic.known(ThingName(id: "w", name: "Whitby", type: "location", group: "place", summary: nil, things: 1)), "Place, in 1 thing")
        XCTAssertEqual(ThingsLogic.search("ski", kind: "trip", since: "2026-12-01", until: "2027-02-28"),
                       "api/jkai/intel/things?q=ski&kind=trip&since=2026-12-01&until=2027-02-28&limit=24")
        XCTAssertEqual(ThingsLogic.about("trip:1"), "api/jkai/intel/things?about=trip%3A1")
    }

    func testKeepsToTheFilters() {
        let utc = TimeZone(identifier: "UTC")!
        XCTAssertEqual(ThingsLogic.day(Date(timeIntervalSince1970: 1_798_243_200), zone: utc), "2026-12-26")
        XCTAssertEqual(ThingsLogic.stretch("2026-12-01", nil), "since 1 Dec 2026")
        XCTAssertEqual(ThingsLogic.stretch(nil, "2026-12-01"), "up to 1 Dec 2026")
        XCTAssertEqual(ThingsLogic.stretch("2026-12-01", "2027-01-02"), "1 Dec 2026 to 2 Jan 2027")
        XCTAssertNil(ThingsLogic.stretch(nil, nil))
        let trip = thing("trip:1", day: "2027-02-11", until: "2027-02-15")
        XCTAssertTrue(ThingsLogic.fits(trip, kind: "trip", since: "2027-02-14", until: nil))
        XCTAssertFalse(ThingsLogic.fits(trip, kind: "trip", since: "2027-02-16", until: nil))
        XCTAssertFalse(ThingsLogic.fits(trip, kind: "email", since: nil, until: nil))
        XCTAssertTrue(ThingsLogic.fits(thing("note:1"), kind: nil, since: nil, until: nil))
        XCTAssertFalse(ThingsLogic.fits(thing("note:1"), kind: nil, since: nil, until: "2027-01-01"))
    }

    func testReadsTheAnswer() throws {
        let found = try JSONDecoder().decode(ThingsFound.self, from: Data(#"""
        {"q":"whitby","picked":[],"names":[{"id":"w","name":"Whitby","type":"location","group":"place","summary":null,"things":4}],
         "kinds":[{"kind":"photos","label":"Photos","count":2}],"total":2,"loose":false,"missing":[],"near":[],
         "things":[{"ref":"photos:p","kind":"photos","title":"Whitby with Sam","says":"","day":"2026-09-21","until":"2026-09-23","href":null,
                    "names":[{"id":"w","name":"Whitby","group":"place"}],"photos":{"count":48,"assets":["x"]}}]}
        """#.utf8))
        XCTAssertEqual(found.things[0].photos?.count, 48)
        XCTAssertEqual(found.near, [])
        XCTAssertEqual(ThingsLogic.when(found.things[0]), "21 to 23 Sept 2026")
        let about = try JSONDecoder().decode(ThingAbout.self, from: Data(#"""
        {"name":null,"thing":{"ref":"trip:1","kind":"trip","title":"Lisbon","says":"","day":null,"until":null,"href":"/trips/1","names":[]},
         "ties":[{"id":"email:2","label":"Flights","group":"thing","kind":"email","how":"both have Lisbon"},{"id":"w","label":"Whitby","group":"place","how":null}],
         "with":[{"ref":"email:2","kind":"email","title":"Flights","says":"","day":null,"until":null,"href":null,"names":[],"why":"both have Lisbon"}]}
        """#.utf8))
        XCTAssertEqual([about.id, about.group], ["trip:1", "thing"])
        XCTAssertEqual(about.ties.map(\.drawn), ["Email: Flights", "Whitby"])
        XCTAssertEqual(about.with[0].why, "both have Lisbon")
    }

    func testOpensWhereThePhoneHasAScreen() {
        XCTAssertEqual(ThingsLogic.place(thing("file:f1", href: "/drive?file=f1")), .file("f1"))
        XCTAssertEqual(ThingsLogic.place(thing("trip:t1", href: "/trips/t1")), .trip("t1"))
        XCTAssertEqual(ThingsLogic.place(thing("chat:c:1")), .chat("c:1"))
        XCTAssertEqual(ThingsLogic.place(thing("research:r", href: "/deepdive/r")), .page)
        XCTAssertEqual(ThingsLogic.place(thing("calendar:x")), .page)
        XCTAssertNil(ThingsLogic.thumb("../secrets"))
        XCTAssertEqual(ThingsLogic.thumb("11111111-1111-4111-8111-111111111111"), "api/native/drive/photos/thumb/11111111-1111-4111-8111-111111111111")
    }

    func testGoesToWhereItIsKept() throws {
        let utc = TimeZone(identifier: "UTC")!
        let read = try JSONDecoder().decode(ThingRead.self, from: Data(#"{"ref":"calendar:x","kind":"calendar","start":"2027-01-14T17:30:00+00:00","end":"2027-01-14T18:15:00.000Z","allDay":false,"where":"Oakfield"}"#.utf8))
        let event = thing("calendar:x", day: "2027-01-14")
        XCTAssertEqual(ThingsLogic.times(event, read, zone: utc), "Thu 14 Jan 2027, 17:30 to 18:15")
        XCTAssertEqual(ThingsLogic.times(event, nil), "14 Jan 2027")
        // Seconds since 2001, as the phone's calendar counts.
        XCTAssertEqual(ThingsLogic.source(event, read: read, zone: utc)?.link, "calshow:821640600")
        XCTAssertEqual(ThingsLogic.source(event, zone: utc)?.link, "calshow:821620800")
        XCTAssertNil(ThingsLogic.source(thing("calendar:x")))
        let often = Thing(ref: "calendar:x", kind: "calendar", title: "T", says: "Comes round often · Oakfield", day: nil, until: nil, href: nil, names: [], photos: nil, why: nil)
        XCTAssertEqual([ThingsLogic.saysBeside(often, read), ThingsLogic.saysBeside(often, nil)], ["Comes round often", "Comes round often · Oakfield"])
        XCTAssertEqual(ThingsLogic.source(thing("email:x", href: "https://mail.example.com/1")), ThingSource(label: "Open in Gmail", link: "https://mail.example.com/1"))
        XCTAssertEqual(ThingsLogic.source(thing("research:r", href: "/deepdive/r"))?.label, "Open it on the site")
        XCTAssertNil(ThingsLogic.source(thing("photos:p")))
        XCTAssertNil(ThingsLogic.map("https://meet.example.com/abc"))
        XCTAssertEqual(ThingsLogic.map("Mill Lane, Whitby"), "https://maps.apple.com/?q=Mill%20Lane%2C%20Whitby")
        XCTAssertEqual(ThingsLogic.read("email:1"), "api/jkai/intel/things?read=email%3A1")
        // A site without `read` answers with a search, which is not a reading.
        XCTAssertThrowsError(try JSONDecoder().decode(ThingRead.self, from: Data(#"{"q":"","names":[],"things":[]}"#.utf8)))
    }

    func testDaysReadAsTheyDoOnTheSite() {
        XCTAssertEqual(ThingsLogic.when(thing("x:1")), "")
        XCTAssertEqual(ThingsLogic.when(thing("x:1", day: "2026-12-02", until: "2026-12-02")), "2 Dec 2026")
        XCTAssertEqual(ThingsLogic.when(thing("x:1", day: "2025-12-31", until: "2026-01-01")), "31 Dec 2025 to 1 Jan 2026")
        XCTAssertEqual(ThingsLogic.wordsLeft("carmel term dates", picked: ["Carmel College"]), "term dates")
    }

    // MARK: - The graph

    private func ties(_ p: String, _ n: Int) -> [ThingGraph.Tie] {
        (0..<n).map { ThingGraph.Tie(id: "\(p)\($0)", label: $0 % 3 == 0 ? "A much longer name of \(p)\($0)" : "Name \(p)\($0)", group: $0 % 2 == 0 ? "person" : "place") }
    }

    /// The answers of SR-Drive's `graph.ts` to the same presses.
    func testPlacesAsTheSiteDoes() {
        var g = ThingGraph(id: "me", label: "Robin Rivers", group: "person", shape: .site)
        g.grow("me", ties("a", 10))
        XCTAssertEqual(g.node("me")?.more, 2)
        let known = ["me", "a3"].map { ThingGraph.Tie(id: $0, label: "", group: "person") }
        g.grow("a0", ties("b", 5) + known)
        g.grow("b2", ties("c", 4))
        g.grow("me", ties("a", 10))
        let expected: [(String, Double, Double)] = [
            ("me", 0, 0),
            ("a0", 0, -130),
            ("a1", 135.01, -78.2),
            ("a2", 169, 0),
            ("a3", 119.5, 91.92),
            ("a4", -23.58, 128.73),
            ("a5", -119.5, 91.92),
            ("a6", -169, 0),
            ("a7", -135.01, -78.2),
            ("b0", -150.61, -188.97),
            ("b1", -67.36, -249.23),
            ("b2", 23.58, -258.73),
            ("b3", 139.41, -203.49),
            ("b4", 168.78, -136.6),
            ("c0", -114.86, -333.29),
            ("c1", 8.95, -388.24),
            ("c2", 105.59, -372.4),
            ("c3", 183.42, -300.95),
            ("a8", 254.97, -63),
            ("a9", 37.37, 203.98),
        ]
        XCTAssertEqual(g.nodes.map(\.id), expected.map(\.0))
        for (n, e) in zip(g.nodes, expected) {
            XCTAssertEqual(n.x, e.1, accuracy: 0.01, n.id)
            XCTAssertEqual(n.y, e.2, accuracy: 0.01, n.id)
        }
        XCTAssertEqual(g.edges.map(\.id), ["me a0", "me a1", "me a2", "me a3", "me a4", "me a5", "me a6", "me a7", "a0 a3", "a0 b0", "a0 b1", "a0 b2", "a0 b3", "a0 b4", "b2 c0", "b2 c1", "b2 c2", "b2 c3", "me a8", "me a9"])
    }

    func testNamesBreakBetweenWords() {
        func rows(_ s: String) -> [String] { ThingGraph.lines(s, .phone) }
        XCTAssertEqual(rows("Whitby"), ["Whitby"])
        XCTAssertEqual(rows("Oakfield Road School"), ["Oakfield Road", "School"])
        XCTAssertEqual(rows("Email: Your cottage in Whitby is booked"), ["Email: Your", "cottage in W…"])
        XCTAssertEqual(rows("strangeramblings.example"), ["strangerambl…"])
        XCTAssertEqual(ThingGraph.lines("Email: Your cottage in Whitby", .site), ["Email: Your cottage i…"])
    }

    /// What a phone shows at first, above the drawer, is all there at full size.
    func testTheFirstEightFitAPhone() {
        let sets: [[String]] = [
            ["Ada Rivers", "Sam Rivers", "Jo Marsh", "Whitby", "Oakfield Road School", "Harbour Wheelers", "Department of Tides", "Tidewell"],
            ["Email: Your cottage in Whitby", "Photos: Whitby with Sam Rivers", "Trip: Lisbon at half term", "Note: Lisbon, things to remember",
             "File: Lisbon hotel booking.md", "Chat: Where shall we stay", "Email: Your Lisbon flights", "Saved article: Lisbon by tram"],
        ]
        for names in sets {
            for middle in ["Robin Rivers", "“lisbon”", "Photos: Whitby with Sam Rivers"] {
                var g = ThingGraph(id: "me", label: middle, group: "person")
                XCTAssertEqual(g.grow("me", names.map { ThingGraph.Tie(id: $0, label: $0, group: "thing") }).count, 8)
                let all = g.box(of: g.nodes)!
                XCTAssertLessThanOrEqual(all.x2 - all.x1, 380, middle)
                XCTAssertLessThanOrEqual(all.y2 - all.y1, 500, middle)
                for (i, a) in g.nodes.enumerated() { for b in g.nodes.dropFirst(i + 1) { XCTAssertFalse(g.box(a).overlaps(g.box(b)), "\(a.label) and \(b.label)") } }
            }
        }
    }

    func testOneAddedFromAListKeepsTheCount() {
        var g = ThingGraph(id: "me", label: "Me", group: "person")
        g.grow("me", ties("a", 10))
        let before = g.nodes
        g.add(ThingGraph.Tie(id: "z", label: "Z", group: "place"), to: "me")
        XCTAssertEqual(g.node("me")?.more, 2)
        XCTAssertEqual(g.nodes.dropLast().map(\.x), before.map(\.x))
        XCTAssertEqual(g.around("z").map(\.id), ["me", "z"])
    }
}
