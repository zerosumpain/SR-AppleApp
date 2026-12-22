import XCTest
@testable import SRAppleApp

/// Home's Orbit: no name on a face, a name, the house or the line.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class HomeOrbitLayoutTests: XCTestCase {
    private let label = CGSize(width: 84, height: 36)

    private func frame(width: CGFloat = 370, height: CGFloat = 262) -> HomeOrbitLayout.Frame {
        .init(size: CGSize(width: width, height: height), face: 40, sun: 46, end: CGPoint(x: 22, y: height + 36))
    }

    private func face(_ id: String, _ x: Double = 0, _ y: Double = 0, home: Bool = false) -> HomeOrbitLayout.Face {
        .init(id: id, x: x, y: y, atHome: home, label: label)
    }

    private func check(_ faces: [HomeOrbitLayout.Face], in frame: HomeOrbitLayout.Frame, _ what: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        let spots = HomeOrbitLayout.place(faces, in: frame)
        XCTAssertEqual(spots.map(\.id), faces.map(\.id), what, file: file, line: line)
        let bounds = CGRect(origin: .zero, size: frame.size)
        for (i, a) in spots.enumerated() {
            let disc = CGRect(x: a.centre.x - a.size / 2, y: a.centre.y - a.size / 2, width: a.size, height: a.size)
            XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(disc), "\(what): \(a.id) is off the picture", file: file, line: line)
            for b in spots.dropFirst(i + 1) {
                XCTAssertGreaterThan(HomeOrbitLayout.distance(a.centre, b.centre), (a.size + b.size) / 2 - 2,
                                     "\(what): \(a.id) sits on \(b.id)", file: file, line: line)
            }
            guard let rect = a.label else { continue }
            let slack = rect.width * rect.height * 0.05
            XCTAssertGreaterThan(HomeOrbitLayout.overlap(rect, bounds), rect.width * rect.height - slack, "\(what): \(a.id)'s name is cut", file: file, line: line)
            for b in spots where b.id != a.id {
                let other = CGRect(x: b.centre.x - b.size / 2, y: b.centre.y - b.size / 2, width: b.size, height: b.size)
                XCTAssertLessThan(HomeOrbitLayout.overlap(rect, other), slack, "\(what): \(a.id)'s name is on \(b.id)", file: file, line: line)
                if let theirs = b.label {
                    XCTAssertLessThan(HomeOrbitLayout.overlap(rect, theirs), slack, "\(what): \(a.id)'s name is on \(b.id)'s", file: file, line: line)
                }
            }
        }
    }

    func testTheDesignsAfternoon() {
        let faces = [face("alex", 0.45, -0.7), face("sam", -0.65, -0.3), face("robin", home: true), face("kit", 0.7, 0.5)]
        check(faces, in: frame(), "afternoon")
        XCTAssertTrue(HomeOrbitLayout.place(faces, in: frame()).allSatisfy { $0.label != nil }, "four people are all named")
    }

    func testFourAtHomeAreAllNamedReadingOutward() {
        let faces = ["alex", "sam", "robin", "kit"].map { face($0, home: true) }
        check(faces, in: frame(), "quiet")
        let spots = HomeOrbitLayout.place(faces, in: frame())
        XCTAssertTrue(spots.allSatisfy { $0.label != nil })
        for spot in spots { XCTAssertEqual(spot.trailing, spot.centre.x < frame().centre.x, "\(spot.id) reads away from the house") }
    }

    func testAnyoneAnywhereNeverCollides() {
        // Every mix of home and away, at a spread of bearings and distances,
        // on a small phone and a large one.
        for (width, height) in [(343.0, 210.0), (370.0, 262.0), (408.0, 290.0)] {
            for home in 0...4 {
                for away in 0...4 {
                    for turn in 0..<8 {
                        let out = (0..<away).map { i -> HomeOrbitLayout.Face in
                            let bearing = Double(turn) * .pi / 4 + Double(i * i) * 0.7
                            let r = 0.3 + 0.7 * Double((i * 3 + turn) % 4) / 3
                            return face("out\(i)", r * sin(bearing), -r * cos(bearing))
                        }
                        check((0..<home).map { face("home\($0)", home: true) } + out, in: frame(width: width, height: height),
                              "\(home) home, \(away) out, turn \(turn), \(Int(width)) wide")
                    }
                }
            }
        }
    }

    func testTwoAtOneSchoolStandApart() {
        check([face("sam", 0.5, -0.5), face("kit", 0.5, -0.5)], in: frame(), "same place")
    }

    func testTheSamePeopleGiveTheSamePicture() {
        let faces = [face("a", 0.5, 0.5), face("b", 0.5, 0.45), face("c", home: true)]
        XCTAssertEqual(HomeOrbitLayout.place(faces, in: frame()), HomeOrbitLayout.place(faces, in: frame()))
    }

    func testTheLineKeepsClearOfFaces() {
        // Somebody south-west, right where the line goes.
        let f = frame()
        let spot = HomeOrbitLayout.place([face("sam", -0.3, 0.6)], in: f)[0]
        let nearest = HomeOrbitLayout.samples(from: f.centre, to: f.end!).map { HomeOrbitLayout.distance($0, spot.centre) }.min()!
        XCTAssertGreaterThan(nearest, spot.size / 2)
    }

    // MARK: - The outer ring's distance

    private let scale = CGSize(width: 46, height: 15)

    /// Clear of every face and name, on the picture and on its ring.
    private func checkScale(_ faces: [HomeOrbitLayout.Face], in frame: HomeOrbitLayout.Frame, _ what: String) {
        let spots = HomeOrbitLayout.place(faces, in: frame)
        let rect = HomeOrbitLayout.scale(scale, spots: spots, in: frame)
        XCTAssertGreaterThan(HomeOrbitLayout.overlap(rect, CGRect(origin: .zero, size: frame.size)), rect.width * rect.height * 0.98, "\(what): cut off")
        let across = (rect.midX - frame.centre.x) / frame.radii.width, down = (rect.midY - frame.centre.y) / frame.radii.height
        XCTAssertEqual(across * across + down * down, 1, accuracy: 0.01, "\(what): not on the outer ring")
        for spot in spots {
            let disc = CGRect(x: spot.centre.x - spot.size / 2, y: spot.centre.y - spot.size / 2, width: spot.size, height: spot.size)
            XCTAssertLessThan(HomeOrbitLayout.overlap(rect, disc), 1, "\(what): on \(spot.id)")
            if let name = spot.label { XCTAssertLessThan(HomeOrbitLayout.overlap(rect, name), 1, "\(what): on \(spot.id)'s name") }
        }
    }

    func testTheOuterRingSaysHowFarLowOnTheRight() {
        let rect = HomeOrbitLayout.scale(scale, spots: [], in: frame())
        XCTAssertGreaterThan(rect.midX, frame().centre.x)
        XCTAssertGreaterThan(rect.midY, frame().centre.y)
        checkScale([], in: frame(), "nobody")
    }

    func testTheDistanceKeepsClearOfEverybody() {
        for (width, height) in [(343.0, 210.0), (370.0, 262.0), (408.0, 290.0)] {
            for home in 0...4 {
                for away in 0...4 {
                    for turn in 0..<8 {
                        let out = (0..<away).map { i -> HomeOrbitLayout.Face in
                            let bearing = Double(turn) * .pi / 4 + Double(i * i) * 0.7
                            let r = 0.3 + 0.7 * Double((i * 3 + turn) % 4) / 3
                            return face("out\(i)", r * sin(bearing), -r * cos(bearing))
                        }
                        checkScale((0..<home).map { face("home\($0)", home: true) } + out, in: frame(width: width, height: height),
                                   "\(home) home, \(away) out, turn \(turn), \(Int(width)) wide")
                    }
                }
            }
        }
    }

    func testTheLineIsNotWrittenOver() {
        let f = frame()
        // Somebody where it would rather be, so it has to look elsewhere.
        let spots = HomeOrbitLayout.place([face("kit", 0.7, 0.7)], in: f)
        let rect = HomeOrbitLayout.scale(scale, spots: spots, in: f)
        XCTAssertFalse(HomeOrbitLayout.samples(from: f.centre, to: f.end!).contains { rect.contains($0) })
    }

    func testNobodyIsNothing() {
        XCTAssertEqual(HomeOrbitLayout.place([], in: frame()), [])
    }
}
