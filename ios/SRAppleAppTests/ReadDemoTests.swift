import XCTest
@testable import SRAppleApp

/// The demo behind the health pages: what App Review and the screenshots see,
/// and the nearest thing here to an answer from the site.
final class ReadDemoTests: XCTestCase {
    private let today = ReadWords.Day(year: 2027, month: 1, day: 9)

    func testItsDatesAreWrittenForToday() {
        XCTAssertEqual(ReadDemo.filled("Best since {{dm:-11}}, and {{wd:-3}}", today: today), "Best since 29 December, and Wednesday")
        XCTAssertEqual(ReadDemo.filled("{{mn:0}} at 68%, {{mn:-3}} at 53%", today: today), "January at 68%, October at 53%")
        XCTAssertEqual(ReadDemo.filled("{{iso:-9}} {{ym:-1}} {{ym:-13}} {{iso:28}}", today: today), "2026-12-31 2026-12 2025-12 2027-02-06")
        XCTAssertEqual(ReadDemo.filled("Nothing to fill", today: today), "Nothing to fill")
    }

    /// Beside this file in the Linux harness, and beside the app's own code
    /// anywhere else.
    private func answers() throws -> [String: Any] {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent(), name = "health-reads-demo.json"
        let places = [here.appendingPathComponent(name),
                      here.deletingLastPathComponent().appendingPathComponent("SRAppleApp/Health/Reads/" + name)]
        let data = try XCTUnwrap(places.lazy.compactMap { try? Data(contentsOf: $0) }.first)
        return ReadDemo.all(data)
    }

    private func read<T: Decodable>(_ path: String) throws -> T {
        let text = try XCTUnwrap(ReadDemo.text(XCTUnwrap(answers()[path], path), today: today), path)
        XCTAssertFalse(text.contains("{{"), path)
        return try JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    func testEveryMeasureHasAWholePage() throws {
        for key in ["recovery", "hrv", "rhr", "sleep", "strain", "steps", "breathing", "vo2max"] {
            let read: MeasureRead = try read("measures/\(key)")
            XCTAssertEqual(read.key, key)
            XCTAssertNotEqual(read.format, .number, key)
            XCTAssertFalse(read.lead.isEmpty, key)
            XCTAssertFalse(read.lately.isEmpty, key)
            XCTAssertNotNil(read.about, key)
            XCTAssertNotNil(ReadWords.Day(read.days.from), key)
            for span in MeasureChart.spans(read) {
                let chart = MeasureChart(read, span: span)
                XCTAssertNotNil(chart.last, "\(key) \(span)")
                XCTAssertGreaterThanOrEqual(chart.scale.ticks.count, 2, "\(key) \(span)")
                XCTAssertFalse(chart.dates.isEmpty, "\(key) \(span)")
            }
            // Something is always said about what comes next.
            XCTAssertNotEqual(read.ahead == nil, read.aheadShort == nil, key)
            if let ahead = read.ahead {
                XCTAssertNotNil(AheadChart(ahead, mean: read.days.mean, format: read.format, fromZero: read.fromZero), key)
            }
            for link in read.links {
                XCTAssertEqual(ReadScatter(link).steps.count, 3, "\(key) \(link.key)")
                XCTAssertGreaterThan(ReadScatter(link).dots.count, 50, "\(key) \(link.key)")
            }
        }
    }

    func testTheWebHasNoLooseEnds() throws {
        let read: MeasuresRead = try read("measures")
        XCTAssertGreaterThan(read.links.count, 3)
        XCTAssertGreaterThan(read.nodes.count, 4)
        XCTAssertEqual(read.measures.count, 8)
    }
}
