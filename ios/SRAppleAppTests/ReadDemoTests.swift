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
        XCTAssertEqual(ReadDemo.filled("{{y:0}} and {{y:-1}}, {{my:-2}}, {{dmy:-400}}", today: today), "2027 and 2026, November 2026, 5 December 2025")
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

    func testTheYearHasAWholePage() throws {
        let read: TrainingRead = try read("training")
        XCTAssertEqual(read.year.label, "2027")
        XCTAssertEqual(read.months.count, 24)
        XCTAssertEqual(read.sports.map(\.sport), ["run", "walk", "ride"])
        XCTAssertNotNil(read.year.ahead)
        for link in read.links {
            XCTAssertNotEqual(link.each, "days", link.key)
            XCTAssertTrue(link.against.hasPrefix("Each figure is pace against") || link.against.hasPrefix("Each figure is speed against"), link.against)
        }
    }

    /// The pages about an outing and a segment come from the site's half of the
    /// demo, and the lists that open them from the app's: they are one story.
    func testItsListsAndItsPagesAgree() throws {
        let answers = try answers()
        XCTAssertGreaterThan(ReadDemo.outings(in: answers).count, 200)
        for id in [41, 57, 63, 72, 88] {
            let goes = try XCTUnwrap(ReadDemo.goes(id, in: answers), "\(id)")
            let trend: SegmentRead = try read("segments/\(id)/trend")
            XCTAssertEqual(trend.years.map(\.efforts).reduce(0, +), goes.goes.count, "\(id)")
            XCTAssertEqual(trend.years.map(\.best).min(), goes.goes.map(\.seconds).min(), "\(id)")
            XCTAssertNotEqual(trend.next == nil, trend.nextShort == nil, "\(id)")
            XCTAssertEqual(goes.goes.map(\.daysAgo), goes.goes.map(\.daysAgo).sorted(), "\(id)")
        }
        let overview: SegmentsRead = try read("segments/overview")
        let forms = try XCTUnwrap(overview.forms)
        XCTAssertEqual(forms.total, 5)
        XCTAssertEqual(forms.improving, ["improving"].flatMap { way in [41, 57, 63, 72, 88].filter { ReadDemo.goes($0, in: answers)?.direction == way } }.count)
        let beside: OutingRead = try read("activities/apple:6F1C2A9E-1B2C-4D5E-8F90-ABCDEF012345/beside")
        XCTAssertEqual(beside.places.map(\.key), ["pace", "heart", "climb", "load"])
        XCTAssertEqual(beside.like?.outings.last?.me, true)
        let known = Set(ReadDemo.outings(in: answers).map(\.id))
        for other in beside.like?.outings ?? [] where other.id.contains("DEMO") { XCTAssertTrue(known.contains(other.id), other.id) }
    }
}
