import XCTest
@testable import SRAppleApp

/// A spoken note's name and its passage from the Watch: what one end writes the
/// other must read. Foundation only, so it runs on Linux too.
final class WristNoteTests: XCTestCase {
    private let id = "5f0c2a8e-3a51-4c0e-9d0b-6f1f2b7c9a10"

    func testItSurvivesTheHandover() {
        let note = WristNote(id: id, seconds: 23.4)
        XCTAssertEqual(WristNote(metadata: note.metadata), note)
    }

    func testSomethingElseHandedOverIsNotANote() {
        XCTAssertNil(WristNote(metadata: nil))
        XCTAssertNil(WristNote(metadata: [:]))
        XCTAssertNil(WristNote(metadata: [WristNote.key: "../../etc", "seconds": 3.0]), "the id becomes a file's name")
    }

    func testTheSiteIsGivenTheIdInOneSpelling() {
        XCTAssertEqual(WristNote(metadata: [WristNote.key: id.uppercased(), "seconds": 1.0])?.id, id)
    }

    func testAFileLeftBehindSaysWhatItIs() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("WristNoteTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let note = WristNote(id: id, seconds: 23.4)
        for name in [note.name, "recording.m4a", ".DS_Store", "notes_12.m4a"] {
            try Data([1]).write(to: folder.appendingPathComponent(name))
        }
        XCTAssertEqual(WristNote.all(in: folder), [WristNote(id: id, seconds: 23)], "and the one being spoken isn't one yet")
        XCTAssertEqual(WristNote.all(in: folder.appendingPathComponent("none")), [])
    }
}
