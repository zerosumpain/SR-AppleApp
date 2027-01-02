import XCTest
@testable import SRAppleApp

final class SegmentPackTests: XCTestCase {
    private func segment(_ id: Int) -> LiveSegment {
        let line = (0..<60).map { i in [50 + Double.random(in: 0...1), Double.random(in: 0...1), Double(i) * 10, Double(i) * 4] }
        return LiveSegment(id: id, name: "one.two.three", metres: 590, climbM: 3, efforts: 2, best: .init(seconds: 236, bpm: nil), usual: 250, line: line)
    }

    func testItFitsInOneMessageAndKeepsTheNearest() throws {
        let all = (1...80).map(segment), packed = try XCTUnwrap(SegmentPack.pack(LiveSegments(segments: all)))
        XCTAssertLessThan(packed.count, 60_000)
        let back = try XCTUnwrap(SegmentPack.unpack(packed))
        XCTAssertEqual(back, Array(all.prefix(back.count)))
        XCTAssertGreaterThan(back.count, 10)
    }

    func testNoneIsNoneAndNotAFailure() throws {
        XCTAssertEqual(SegmentPack.unpack(try XCTUnwrap(SegmentPack.pack(LiveSegments(segments: [])))), [])
        XCTAssertNil(SegmentPack.unpack(Data([1, 2, 3])))
    }
}
