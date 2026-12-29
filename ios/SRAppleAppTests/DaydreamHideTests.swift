import XCTest
@testable import SRAppleApp

/// Hiding a card, the count that has to agree with the list, and the one press
/// a note suggests: the 2026-12-29 fixes.
final class DaydreamHideTests: XCTestCase {

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func note(_ id: String, bucket: DaydreamBucket, createdAt: String = "2026-12-01T09:00:00Z",
                      solution: DaydreamSolution? = nil) -> DaydreamNote {
        DaydreamNote(id: id, outcome: .research, channel: .health, title: id, body: "", createdAt: createdAt,
                     bucket: bucket, solution: solution, detailed: true)
    }

    func testTheHideRequest() throws {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(DaydreamShelfRequest.hide("n1"))) as? [String: String])
        XCTAssertEqual(object, ["id": "n1", "op": "hide"])
    }

    func testTheCountsLoseOnlyTheNoteThatWent() {
        let counts = DaydreamPipeline(decide: 4, motion: 1, done: 63)
        XCTAssertEqual(counts.total, 68)
        XCTAssertEqual(counts.without(.decide), DaydreamPipeline(decide: 3, motion: 1, done: 63))
        XCTAssertEqual(counts.without(.done), DaydreamPipeline(decide: 4, motion: 1, done: 62))
        XCTAssertEqual(DaydreamPipeline(decide: 0, motion: 0, done: 0).without(.decide).decide, 0)
    }

    /// The pinned plan was done for him and answered by nobody: it still goes,
    /// and Today's copy of it does not bring it back.
    @MainActor func testAHiddenNoteLeavesAndStaysGone() async {
        ReviewDemo.shared.enter()
        defer { ReviewDemo.shared.leave() }
        let store = DaydreamStore.shared
        let plan = note("hide-plan-\(UUID())", bucket: .done)
        let feed = DaydreamFeed(notes: [plan])
        store.seed(feed)
        XCTAssertTrue(store.notes.contains { $0.id == plan.id })

        await DaydreamShelf.shared.hide(plan)
        XCTAssertNil(DaydreamShelf.shared.message[plan.id])
        XCTAssertTrue(DaydreamShelf.shared.isFiled(plan))
        XCTAssertFalse(store.notes.contains { $0.id == plan.id })

        store.seed(feed)
        XCTAssertFalse(store.notes.contains { $0.id == plan.id })
    }

    /// Home named the newest note beside "4 to decide", though it was answered.
    @MainActor func testHomeNamesANoteThatIsWaiting() {
        let store = DaydreamStore.shared
        let answered = note("named-done-\(UUID())", bucket: .done, createdAt: "2999-01-02T09:00:00Z")
        let waiting = note("named-waiting-\(UUID())", bucket: .decide, createdAt: "2999-01-01T09:00:00Z")
        store.seed(DaydreamFeed(notes: [answered, waiting]))
        defer { store.drop(answered); store.drop(waiting) }
        XCTAssertEqual(store.notes.first?.id, answered.id)
        XCTAssertEqual(store.firstToDecide?.id, waiting.id)
    }

    func testASolutionDecodes() throws {
        let json = #"{"id": "n", "title": "Lights", "bucket": "decide", "solution": {"kind": "open", "label": "Open the listing", "explain": "Opens it.", "state": "ready", "href": "https://example.org/garden", "at": null, "message": null, "undoable": false, "auto": false}}"#
        let solution = try XCTUnwrap(decode(DaydreamNote.self, json).solution)
        XCTAssertEqual(solution.label, "Open the listing")
        XCTAssertEqual(solution.href, "https://example.org/garden")
        XCTAssertTrue(solution.canPress)
    }

    func testNoSolutionOrABadOneCostsOnlyTheButton() throws {
        for extra in ["", #", "solution": null"#, #", "solution": "soon""#, #", "solution": {"label": "X", "state": "maybe"}"#] {
            let n = try decode(DaydreamNote.self, #"{"id": "n", "title": "Lights", "bucket": "decide""# + extra + "}")
            XCTAssertNil(n.solution)
            XCTAssertEqual(n.title, "Lights")
        }
    }

    @MainActor func testAPressIsDoneAndCanBeTakenBack() async {
        ReviewDemo.shared.enter()
        defer { ReviewDemo.shared.leave() }
        let n = note("solve-\(UUID())", bucket: .decide, solution: DaydreamSolution(kind: "track", label: "Track it"))
        let solutions = DaydreamSolutions.shared
        let done = await solutions.run(for: n)
        XCTAssertEqual(done?.state, .done)
        XCTAssertEqual(done?.undoable, true)
        XCTAssertTrue(solutions.pressedHere(n))
        // It stays where it is, showing what happened, until the next read.
        XCTAssertEqual(DaydreamStore.shared.bucket(for: n, feedback: .shared, commissions: .shared), .decide)
        let undone = await solutions.run(undo: true, for: n)
        XCTAssertEqual(undone?.state, .undone)
        XCTAssertEqual(undone?.canPress, true)
    }
}
