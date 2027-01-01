import XCTest
@testable import SRAppleApp

/// The phone's half of a spoken note: the only copy there is once the Watch has
/// handed it over, so what matters is when it is let go.
@MainActor
final class NoteQueueTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "NoteQueueTests-\(UUID().uuidString)")
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func arrive(_ id: String, _ words: String = "audio") throws {
        let delivered = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data(words.utf8).write(to: delivered)
        NoteQueue.take(delivered, as: WristNote(id: id, seconds: 12), into: folder)
        XCTAssertFalse(FileManager.default.fileExists(atPath: delivered.path))
    }

    private let a = "00000000-0000-4000-8000-00000000000a", b = "00000000-0000-4000-8000-00000000000b"

    func testOneGoesOnlyWhenTheSiteHasIt() async throws {
        try arrive(a)
        var signal = false
        let queue = NoteQueue(folder: folder, allowed: { true }) { _, _ in if !signal { throw URLError(.notConnectedToInternet) } }
        XCTAssertEqual(queue.waiting, 1)
        await queue.send()
        XCTAssertEqual(queue.waiting, 1)
        signal = true
        await queue.send()
        XCTAssertEqual(queue.waiting, 0)
        XCTAssertEqual(WristNote.all(in: folder), [])
    }

    func testARefusedOneDoesntHoldUpTheRest() async throws {
        try arrive(a)
        try arrive(b)
        var sent: [String] = []
        let queue = NoteQueue(folder: folder, allowed: { true }) { [a] note, _ in
            if note.id == a { throw SiteError.status(415, "Not a recording") }
            sent.append(note.id)
        }
        await queue.send()
        XCTAssertEqual(sent, [b])
        XCTAssertEqual(WristNote.all(in: folder).map(\.id), [a], "and it isn't thrown away")
    }

    func testTheSameOneTwiceIsOne() async throws {
        try arrive(a, "first")
        try arrive(a, "again")
        var sent: [String] = []
        let queue = NoteQueue(folder: folder, allowed: { true }) { _, audio in sent.append(String(decoding: audio, as: UTF8.self)) }
        await queue.send()
        XCTAssertEqual(sent, ["again"])
    }

    func testNothingGoesFromAPhoneThatIsntTheOwners() async throws {
        try arrive(a)
        let queue = NoteQueue(folder: folder, allowed: { false }) { _, _ in XCTFail("sent") }
        await queue.send()
        XCTAssertEqual(queue.waiting, 1)
    }
}
