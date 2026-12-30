import XCTest
@testable import SRAppleApp

/// The real stores over a pretend site: what they ask for, and when they stop.
/// Run by `research-check.sh` only.
@MainActor
final class ResearchStoreTests: XCTestCase {
    private var site: SiteClient { SiteClient.shared }

    private func run(_ status: String, live: Bool) -> String {
        #"{"changed":true,"version":"v-\#(status)","run":{"id":"R1","status":"\#(status)","live":\#(live),"updates":[{"id":"U1","headline":"h","isNew":true}]}}"#
    }

    override func setUp() async throws { site.asked = [] }

    func testFollowsWithSinceAndStopsWhenTheRunEnds() async {
        var reads = 0
        site.answer = { [self] ask in
            if ask.method == "POST" { return (200, #"{"ok":true}"#) }
            reads += 1
            if reads == 1 { return (200, run("working", live: true)) }
            if reads == 2 { return (200, #"{"changed":false,"version":"v-working"}"#) }
            return (200, run("complete", live: false))
        }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        await store.follow()
        try? await Task.sleep(for: .milliseconds(200))
        let gets = site.asked.filter { $0.method == "GET" }.map(\.path)
        XCTAssertEqual(gets, ["api/native/research/R1", "api/native/research/R1?since=v-working", "api/native/research/R1?since=v-working"])
        // Once when opened, and once more when it finished on the screen.
        XCTAssertEqual(site.asked.filter { $0.path == "api/native/research/R1/seen" }.count, 2)
        XCTAssertEqual(store.run?.status, "complete")
        XCTAssertEqual(store.updates.first?.isNew, true)
    }

    /// Marking it seen changes its version, so a change alone must not mark it again.
    func testMarkedSeenAgainOnlyForSomethingNew() async {
        var updates = #"{"id":"U1","headline":"h"}"#
        var reads = 0
        site.answer = { ask in
            if ask.method == "POST" { return (200, #"{"ok":true}"#) }
            reads += 1
            return (200, #"{"changed":true,"version":"v\#(reads)","run":{"id":"R1","status":"working","live":true,"updates":[\#(updates)]}}"#)
        }
        func seen() async -> Int {
            try? await Task.sleep(for: .milliseconds(100))
            return site.asked.filter { $0.path.hasSuffix("/seen") }.count
        }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        await store.load()
        var marks = await seen()
        XCTAssertEqual(marks, 1)
        updates += #",{"id":"U2","headline":"i"}"#
        await store.load()
        await store.load()
        marks = await seen()
        XCTAssertEqual(marks, 2)
    }

    func testAFailedReadIsForgottenWhenTheNextWorks() async {
        var failing = false
        site.answer = { [self] ask in
            if failing { return (503, "Down for a moment") }
            return ask.method == "POST" ? (200, #"{"ok":true,"status":"paused","note":"Paused."}"#) : (200, run("working", live: true))
        }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        failing = true
        await store.load()
        XCTAssertEqual(store.said, "Down for a moment")
        failing = false
        await store.load()
        XCTAssertNil(store.said)
        // The read after an action leaves the action's own words.
        await store.control("pause")
        XCTAssertEqual(store.said, "Paused.")

        let connections = ResearchConnectionsStore(id: "R1")
        failing = true
        await connections.load()
        XCTAssertNotNil(connections.said)
        failing = false
        await connections.load()
        XCTAssertNil(connections.said)
    }

    func testARefusedFollowUpIsNotTaken() async {
        site.answer = { [self] ask in
            if ask.path.hasSuffix("/follow-up") { return (409, "This rests on a private file.") }
            return ask.method == "POST" ? (200, "{}") : (200, run("complete", live: false))
        }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        let refused = await store.follow(up: "And at weekends?")
        XCTAssertEqual(refused, .init(taken: false, newRun: nil))
        XCTAssertEqual(store.said, "This rests on a private file.")
        site.answer = { [self] ask in
            ask.method == "POST" ? (200, #"{"ok":true,"runId":"R1","newRun":false,"message":"Added to this run."}"#) : (200, run("complete", live: false))
        }
        let joined = await store.follow(up: "And at weekends?")
        XCTAssertEqual(joined, .init(taken: true, newRun: nil))
    }

    func testMoreOfAnOldListIsDropped() async {
        let store = ResearchBoardStore()
        site.answer = { ask in
            if ask.path.contains("cursor=") { return (200, #"{"runs":[{"id":"OLD"}],"nextCursor":"c2"}"#) }
            return (200, #"{"owner":true,"runs":[{"id":"R1"}],"nextCursor":"c1"}"#)
        }
        await store.load()
        let answer = site.answer
        site.answer = { ask in
            // The filter changes while the next page is on its way.
            if ask.path.contains("cursor=") { store.status = "done" }
            return answer(ask)
        }
        await store.more()
        XCTAssertEqual(store.runs.map(\.id), ["R1"])
        XCTAssertEqual(store.next, "c1")
        site.answer = answer
        await store.more()
        XCTAssertEqual(store.runs.map(\.id), ["R1", "OLD"])
        XCTAssertEqual(store.next, "c2")
    }

    func testADisputesFindingsAreReadById() async {
        site.answer = { ask in (200, #"{"finding":{"id":"\#(ask.path.suffix(2))","text":"t","standing":"contradicted"}}"#) }
        let store = ResearchFindingsStore(id: "R1", only: ["F1", "F2"])
        await store.load()
        XCTAssertEqual(site.asked.map(\.path), ["api/native/research/R1/findings?id=F1", "api/native/research/R1/findings?id=F2"])
        XCTAssertEqual(store.items.map(\.id), ["F1", "F2"])
        XCTAssertNil(store.next)
    }

    func testAChecksRefusalStopsTheAsking() async {
        site.answer = { ask in
            ask.method == "POST" ? (202, #"{"check":{"id":"C1","claim":"Trains run often","status":"queued"}}"#) : (401, "")
        }
        let store = ResearchChecksStore()
        _ = await store.ask("Trains run often")
        await store.follow()
        XCTAssertEqual(site.asked.filter { $0.method == "GET" }.count, 1)
    }

    func testFollowingEndsWithItsScreen() async {
        site.answer = { [self] _ in (200, run("working", live: true)) }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        let following = Task { await store.follow() }
        try? await Task.sleep(for: .milliseconds(100))
        following.cancel()
        await following.value
        XCTAssertEqual(site.asked.filter { $0.method == "GET" }.count, 1)
    }

    func testARunThatIsGoneIsNotAskedForAgain() async {
        site.answer = { _ in (404, "no") }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        await store.follow()
        XCTAssertTrue(store.gone)
        XCTAssertEqual(store.said, "That is not there any more.")
        XCTAssertEqual(site.asked.count, 1)
    }

    func testAnOlderSiteIsSaidSo() async {
        site.answer = { _ in (404, "404 from /api/native/research") }
        let store = ResearchBoardStore()
        await store.load()
        XCTAssertNil(store.board)
        XCTAssertEqual(store.said, "This needs the site to be updated first.")
    }

    func testARefusalIsSaidInTheSitesWords() async {
        site.answer = { [self] ask in
            if ask.path.hasSuffix("/control") { return (409, "This run has already finished.") }
            return ask.method == "POST" ? (200, "{}") : (200, run("complete", live: false))
        }
        let store = ResearchRunStore(id: "R1")
        await store.load()
        await store.control("pause")
        XCTAssertEqual(store.message, "This run has already finished.")
    }

    func testAClaimIsFollowedUntilAnswered() async {
        var reads = 0
        site.answer = { ask in
            if ask.method == "POST" { return (202, #"{"check":{"id":"C1","claim":"Trains run often","status":"queued"}}"#) }
            reads += 1
            return (200, #"{"check":{"id":"C1","claim":"Trains run often","status":"done","verdictLabel":"Supported"}}"#)
        }
        let store = ResearchChecksStore()
        let taken = await store.ask(" Trains run often ")
        XCTAssertTrue(taken)
        await store.follow()
        XCTAssertEqual(reads, 1)
        XCTAssertEqual(store.items.first?.verdictLabel, "Supported")
    }

    func testAThingIsFollowedUntilMade() async {
        var reads = 0
        site.answer = { _ in
            reads += 1
            let status = reads == 1 ? "queued" : "ready"
            return (200, #"{"thing":{"id":"T1","kind":"chart","status":"\#(status)"},"content":null}"#)
        }
        let store = ResearchThingStore(id: "T1")
        await store.load()
        await store.follow()
        XCTAssertEqual(reads, 2)
        XCTAssertEqual(store.thing?.status, "ready")
    }

    func testAMemberAllowedNothingNewSeesNoLine() async {
        site.answer = { _ in (200, #"{"runs":1,"latest":{"id":"R1","topic":"t","line":"l"}}"#) }
        await ResearchNewStore.shared.load(allowed: true)
        XCTAssertEqual(ResearchNewStore.shared.new?.runs, 1)
        await ResearchNewStore.shared.load(allowed: false)
        XCTAssertNil(ResearchNewStore.shared.new)
        XCTAssertEqual(site.asked.count, 1)
        // Signed out while the answer was on its way: not the next person's.
        site.answer = { _ in
            ResearchNewStore.shared.reset()
            return (200, #"{"runs":1,"latest":{"id":"R1","topic":"t","line":"l"}}"#)
        }
        await ResearchNewStore.shared.load(allowed: true)
        XCTAssertNil(ResearchNewStore.shared.new)
    }

    /// Every reply the demo makes is read by the shape that asks for it.
    func testTheDemoAnswersInTheSitesShapes() async throws {
        func read<T: Decodable>(_ type: T.Type, _ under: String, _ method: String = "GET", _ query: [String: String] = [:]) throws -> T {
            let parts = "api/native/research\(under)".split(separator: "/").map(String.init)
            let body = try XCTUnwrap(SRDemoFixtures.researchRoute(method: method, parts: parts, query: query), under)
            return try JSONDecoder().decode(T.self, from: Data(body.utf8))
        }
        let board = try read(ResearchBoard.self, "")
        XCTAssertEqual(board.ways.count, 5)
        XCTAssertEqual(board.runs.count, 2)
        XCTAssertEqual(board.live.count, 1)
        XCTAssertNotNil(board.lead)
        XCTAssertEqual(try read(ResearchLibrary.self, "", "GET", ["q": "trains"]).runs.count, 1)
        XCTAssertEqual(try read(ResearchStarted.self, "", "POST").id, "demo-trains")
        XCTAssertEqual(try read(ResearchNew.self, "/new").runs, 1)
        XCTAssertEqual(try read(ResearchRunReply.self, "/demo-trains").run?.refs.count, 2)
        XCTAssertEqual(try read(ResearchRunReply.self, "/demo-pay").run?.live, true)
        XCTAssertEqual(try read(ResearchFindingPage.self, "/demo-trains/findings").items.count, 1)
        struct One: Decodable { let finding: ResearchFinding }
        XCTAssertFalse(try read(One.self, "/demo-trains/findings", "GET", ["id": "F1"]).finding.text.isEmpty)
        XCTAssertEqual(try read(ResearchSourcePage.self, "/demo-trains/sources").items.count, 1)
        XCTAssertEqual(try read(ResearchSourceReply.self, "/demo-trains/sources/demo-source").source.quotes.count, 1)
        XCTAssertEqual(try read(ResearchConnections.self, "/demo-trains/connections").runs.count, 1)
        XCTAssertEqual(try read(ThingAbout.self, "/demo-trains/graph").ties.count, 2)
        XCTAssertEqual(try read(ResearchControlled.self, "/demo-trains/control", "POST").note, "Paused.")
        XCTAssertEqual(try read(ResearchAdded.self, "/demo-trains/add", "POST").added, 1)
        XCTAssertFalse(try read(ResearchFollowed.self, "/demo-trains/follow-up", "POST").newRun)
        XCTAssertEqual(try read(ResearchThingPage.self, "/things").items.count, 1)
        XCTAssertEqual(try read(ResearchThingReply.self, "/things/demo-report").content?.type, "markdown")
        XCTAssertEqual(try read(ResearchRunThings.self, "/demo-trains/things").things.count, 1)
        XCTAssertEqual(try read(ResearchStudio.self, "/studio").findings?.items.count, 1)
    }
}
