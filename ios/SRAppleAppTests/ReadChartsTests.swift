import XCTest
@testable import SRAppleApp

/// The health pages behind the front one: what the site sends, and the
/// pictures worked out from it. Every figure here is made up.
final class ReadChartsTests: XCTestCase {
    // MARK: - What the site sends

    private func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    /// `count` days to `last`, with whatever else a test needs.
    private func measure(_ values: [Double?], from: String = "2026-01-01", mean: [Double?]? = nil, low: Double? = nil, high: Double? = nil,
                         format: String = "percent", fromZero: Bool = false, over: Int = 7, lately: String? = nil, extra: String = "") throws -> MeasureRead {
        func list(_ all: [Double?]) -> String { "[" + all.map { $0.map { "\($0)" } ?? "null" }.joined(separator: ",") + "]" }
        let same = { (v: Double?) in list(values.map { _ in v }) }
        let usual = """
        [{"key":"latest","title":"This morning","detail":"9 below your normal","figure":"45%","tone":"none","trend":null},
         {"key":"week","title":"The last seven days","detail":"Level with the four weeks before","figure":"53%","tone":"watch",
          "trend":{"kind":"days","values":[1,2,3]}}]
        """
        return try decode("""
        {"key":"recovery","label":"Recovery","format":"\(format)","fromZero":\(fromZero),"higherIsBetter":true,
         "lead":[{"text":"Recovery has averaged ","weight":"plain"},{"text":"53%","weight":"strong"},{"text":" this week.","weight":"plain"}],
         "days":{"from":"\(from)","values":\(list(values)),"mean":\(list(mean ?? values)),"over":\(over),"low":\(same(low)),"high":\(same(high))},
         "lately":\(lately ?? usual)\(extra)}
        """)
    }

    func testAPageDecodesWithMostOfItMissing() throws {
        let read = try measure([50, nil, 52])
        XCTAssertEqual(LineSentence(read.lead).spoken, "Recovery has averaged 53% this week.")
        XCTAssertEqual(read.days.values, [50, nil, 52])
        XCTAssertEqual(read.lately.map(\.tone), [.plain, .watch])
        XCTAssertEqual(read.lately[1].line, .days([1, 2, 3]))
        XCTAssertNil(read.lately[0].line)
        XCTAssertEqual(read.lately[0].spoken, "This morning, 45%. 9 below your normal")
        XCTAssertTrue(read.links.isEmpty)
        XCTAssertNil(read.ahead)
        XCTAssertNil(read.about)
    }

    func testAPartInAShapeThisBuildHasNotMetIsLeftOut() throws {
        let read = try measure([50, 51], extra: #","months":"later","links":[{"key":7}],"normal":3,"format":"furlongs""#)
        XCTAssertTrue(read.months.isEmpty)
        XCTAssertTrue(read.links.isEmpty)
        XCTAssertNil(read.normal)
        let format: [ReadFormat] = try decode(#"["furlongs","hours"]"#)
        XCTAssertEqual(format, [.number, .hours])
    }

    func testAShortAverageIsNotDrawnOnTheWrongDays() throws {
        let read: MeasureRead = try decode(#"{"key":"rhr","label":"Resting heart rate","days":{"from":"2026-01-01","values":[50,51,52],"mean":[50],"low":[],"high":[60,60,60]}}"#)
        XCTAssertEqual(read.days.mean, [nil, nil, nil])
        XCTAssertEqual(read.days.high, [60, 60, 60])
    }

    func testAnEdgeOfTheWebNeedsBothItsEnds() throws {
        let read: MeasuresRead = try decode("""
        {"nodes":[{"key":"sleep","label":"Sleep","opens":"sleep"},{"key":"bed","label":"Bedtime","opens":null}],
         "links":[{"from":"bed","to":"sleep","strength":"strong","rises":false,"detail":"","figure":""},
                  {"from":"bed","to":"moon","strength":"strong","rises":false,"detail":"","figure":""}],"tried":9}
        """)
        XCTAssertEqual(read.links.map(\.id), ["bed|sleep"])
        XCTAssertEqual(read.tried, 9)
    }

    // MARK: - Words

    func testAValueIsWrittenAsTheSiteWritesIt() {
        XCTAssertEqual(ReadWords.figure(52.6, .percent), "53%")
        XCTAssertEqual(ReadWords.figure(7.4, .hours), "7h 24m")
        XCTAssertEqual(ReadWords.figure(45, .minutes), "45m")
        XCTAssertEqual(ReadWords.figure(-1.4, .clock), "22:36")
        XCTAssertEqual(ReadWords.figure(8240.4, .steps), "8,240")
        XCTAssertEqual(ReadWords.figure(331, .pace), "5:31 /km")
        XCTAssertEqual(ReadWords.figure(3871, .duration), "1:04:31")
        XCTAssertEqual(ReadWords.figure(1409.6, .km), "1,410 km")
        XCTAssertEqual(ReadWords.figure(9.42, .km), "9.4 km")
        XCTAssertEqual(ReadWords.figure(-3, .degrees), "−3°")
        XCTAssertEqual(ReadWords.figure(.nan, .bpm), "—")
        XCTAssertEqual(ReadWords.tick(10_000, .steps), "10k")
        XCTAssertEqual(ReadWords.tick(7500, .steps), "7.5k")
        XCTAssertEqual(ReadWords.tick(60, .bpm), "60")
        XCTAssertEqual(ReadWords.tick(6, .hours), "6h")
    }

    func testADayIsADayInAnyZone() {
        for iso in ["1969-12-31", "1970-01-01", "2000-02-29", "2024-12-31", "2026-03-01", "2100-02-28"] {
            let day = ReadWords.Day(iso)!
            XCTAssertEqual(ReadWords.Day(number: day.number), day, iso)
        }
        XCTAssertEqual(ReadWords.Day("1970-01-01")?.number, 0)
        XCTAssertEqual(ReadWords.Day("2026-12-23T09:00:00Z")?.number, 20_810)
        XCTAssertEqual(ReadWords.short(ReadWords.Day("2026-12-23")!), "Wed 23 Dec")
        XCTAssertEqual(ReadWords.month("2026-12"), "December 2026")
        XCTAssertNil(ReadWords.Day("yesterday"))
    }

    // MARK: - Scales

    func testAScaleIsRoundNumbersWithAirRoundThem() {
        let scale = ReadScale([12, 93], format: .percent)
        XCTAssertLessThan(scale.floor, 12)
        XCTAssertGreaterThan(scale.top, 93)
        XCTAssertLessThanOrEqual(scale.top, 100)
        XCTAssertEqual(scale.ticks, [25, 50, 75])
        XCTAssertTrue((2...5).contains(scale.ticks.count), "\(scale.ticks)")
        XCTAssertTrue(scale.ticks.allSatisfy { $0 > scale.floor && $0 < scale.top })
    }

    func testAnAverageNeverStartsAtNoughtAndATotalAlwaysDoes() {
        XCTAssertGreaterThan(ReadScale([48, 61], format: .bpm).floor, 40)
        XCTAssertEqual(ReadScale([4000, 12_000], format: .steps, fromZero: true).floor, 0)
        let hours = ReadScale([3.1, 8.9], format: .hours)
        XCTAssertTrue(hours.ticks.allSatisfy { ($0 * 4).truncatingRemainder(dividingBy: 1) == 0 })
        XCTAssertEqual(ReadScale([8, 8, 8], format: .hours).up(8), 0.5, accuracy: 0.01)
        XCTAssertTrue(ReadScale([5, 9], format: .number, level: 0).floor < 0)
    }

    /// Four goes within three seconds of each other, and a week of nights within
    /// twenty minutes: one line across a picture is nothing to judge it by.
    func testCloseTogetherStillHasLines() {
        XCTAssertGreaterThan(ReadScale([63.5, 64.9, 66.1], format: .duration).ticks.count, 1)
        XCTAssertGreaterThan(ReadScale([417, 419.4, 420], format: .duration).ticks.count, 1)
        XCTAssertGreaterThan(ReadScale([331, 334], format: .pace).ticks.count, 1)
        XCTAssertGreaterThan(ReadScale([7.31, 7.62], format: .hours).ticks.count, 1)
        XCTAssertGreaterThan(ReadScale([-1.4, -1.1], format: .clock).ticks.count, 1)
        XCTAssertGreaterThan(ReadScale([61, 68], format: .minutes).ticks.count, 1)
    }

    /// Written to a place or two at most, so it must be on a value that can be:
    /// 8,250 is neither 8.2k nor 8.3k, and 12.5 degrees is not 13.
    func testALineIsOnWhatItSays() {
        let formats: [ReadFormat] = [.percent, .ms, .bpm, .steps, .count, .strain, .breaths, .vo2, .km, .speed, .degrees, .metres, .number]
        for format in formats {
            for low in [0.0, 3.3, 14.2, 61, 960, 7600, 11_900] {
                for wide in [0.7, 3, 8.5, 13, 45, 260, 900, 1700, 4300] {
                    let ticks = ReadScale([low, low + wide], format: format).ticks, said = ticks.map { ReadWords.tick($0, format) }
                    XCTAssertEqual(Set(said).count, said.count, "\(format) \(low) \(wide): \(said)")
                    for (tick, words) in zip(ticks, said) {
                        XCTAssertEqual(Self.read(words), tick, accuracy: 1e-6 * max(1, abs(tick)), "\(format) \(low) \(wide): \(tick) is written \(words)")
                    }
                }
            }
        }
    }

    /// "8.5k" as the number it stands for.
    private static func read(_ words: String) -> Double {
        let thousands = words.hasSuffix("k"), digits = words.filter { "0123456789.-".contains($0) }
        return (Double(digits) ?? .nan) * (thousands ? 1000 : 1)
    }

    func testAScaleOfNothingIsStillAScale() {
        let scale = ReadScale([], format: .percent)
        XCTAssertGreaterThan(scale.top, scale.floor)
        XCTAssertTrue(ReadScale([.infinity, 4, 6], format: .number).top < 100)
    }

    // MARK: - A measure over its days

    func testAFortnightIsTheDaysAndAQuarterIsTheWeeks() throws {
        let values: [Double?] = (0..<200).map { Double(40 + $0 % 7) }
        let read = try measure(values, mean: values.map { _ in 43 }, low: 40, high: 46)
        let near = MeasureChart(read, span: .fortnight)
        XCTAssertEqual(near.line.count, 14)
        XCTAssertEqual(near.last?.day, 199)
        XCTAssertTrue(near.days.isEmpty)
        XCTAssertEqual(near.across(near.to), 1)
        let far = MeasureChart(read, span: .quarter)
        XCTAssertEqual(Set(far.line.map(\.value)), [43])
        XCTAssertEqual(far.days.count, 91)
        XCTAssertEqual(far.band.count, 91)
        XCTAssertTrue(MeasureChart(read, span: .year).days.isEmpty)
        XCTAssertEqual(MeasureChart(read, span: .year).from, 0)
    }

    func testDaysNobodyMeasuredAreAGap() throws {
        let read = try measure([50, 51, nil, 52, nil, nil, 53, 54])
        let chart = MeasureChart(read, span: .fortnight)
        // One missed day is stepped over; two are a gap.
        XCTAssertEqual(chart.line.map(\.run), [0, 0, 0, 1, 1])
        XCTAssertEqual(chart.nearest(4.4)?.day, 3)
        XCTAssertEqual(chart.nearest(99)?.day, 7)
    }

    func testTheRightHandEndIsLeftForTheLine() throws {
        let read = try measure((0..<400).map { _ in 50 })
        for span in MeasureChart.Span.allCases {
            let chart = MeasureChart(read, span: span)
            XCTAssertFalse(chart.dates.isEmpty, span.rawValue)
            XCTAssertTrue(chart.dates.allSatisfy { chart.across($0.day) <= 0.87 }, span.rawValue)
        }
        XCTAssertEqual(MeasureChart(read, span: .year).dates.map(\.text), ["Apr", "Jul", "Oct"])
    }

    func testWhatIsWrittenOverAChart() throws {
        let read = try measure((0..<100).map { Double(40 + $0 % 5) }, mean: (0..<100).map { _ in 42 }, low: 38, high: 47)
        let near = MeasureChart(read, span: .fortnight)
        XCTAssertEqual(near.reading(nil), .init(figure: "44%", when: "This morning", note: "9 below your normal"))
        XCTAssertEqual(near.reading(near.line.last), .init(figure: "44%", when: "Fri 10 Apr", note: "Normal then was 38% to 47%"))
        let far = MeasureChart(read, span: .quarter)
        XCTAssertEqual(far.reading(nil)?.when, "The last seven days")
        XCTAssertEqual(far.reading(far.line.last), .init(figure: "42%", when: "The week to Fri 10 Apr", note: "44% on the day itself"))
    }

    /// VO₂max: its line is of four weeks, and the site has no week to give it.
    func testASlowMeasuresLineIsOfFourWeeks() throws {
        let values = (0..<180).map { $0 % 9 == 0 ? 41.0 : nil }
        let stops = #"[{"key":"latest","title":"Latest reading","figure":"41.0"},{"key":"month","title":"The last four weeks","detail":"Level","figure":"42.0"}]"#
        let read = try measure(values, mean: values.map { _ in 42 }, format: "vo2", over: 28, lately: stops)
        let chart = MeasureChart(read, span: .quarter)
        XCTAssertEqual(chart.stop, "month")
        XCTAssertEqual(chart.reading(nil), .init(figure: "42.0", when: "The last four weeks", note: "Level"))
        XCTAssertEqual(chart.reading(chart.line.last)?.when, "The four weeks to Mon 29 Jun")
        // And a week the site has not named is read as any other is.
        let bare = MeasureChart(try measure((0..<100).map { _ in 44 }, mean: (0..<100).map { _ in 42 }, lately: "[]"), span: .quarter)
        XCTAssertEqual(bare.reading(nil)?.when, "The week to Fri 10 Apr")
    }

    func testSteppingThroughAChartGoesOverTheGaps() throws {
        let chart = MeasureChart(try measure([50, 51, nil, nil, nil, 52, 53]), span: .fortnight)
        XCTAssertEqual(chart.step(-1, from: nil)?.day, 5, "from the newest, where nothing is touched")
        XCTAssertEqual(chart.step(-1, from: chart.nearest(5))?.day, 1)
        XCTAssertEqual(chart.step(1, from: chart.nearest(1))?.day, 5)
        XCTAssertEqual(chart.step(1, from: chart.line.last)?.day, 6)
        XCTAssertEqual(chart.step(-1, from: chart.line.first)?.day, 0)
        XCTAssertNil(MeasureChart(try measure([]), span: .fortnight).step(1, from: nil))
    }

    func testAMonthWithAFewDaysInItWasMeasured() {
        let months: [ReadMonth] = [.init(month: "2026-11", value: 40, days: 30), .init(month: "2026-12", value: 60, days: 31),
                                   .init(month: "2027-01", value: 71, days: 3), .init(month: "2027-02", value: nil, days: 0)]
        let columns = ReadColumns.months(months, format: .percent, fromZero: false)
        XCTAssertEqual(columns.columns.map { columns.spoken($0) },
                       ["November 2026, 40%", "December 2026, 60%", "January 2027, too few days to say", "February 2027, nothing measured"])
        XCTAssertEqual(columns.spoken, "November 2026, 40%. December 2026, 60%")
    }

    /// "This morning" is only this morning's to say.
    func testAnAnswerFromAnotherDaySaysWhichDay() throws {
        var london = Calendar(identifier: .gregorian)
        london.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        let morning = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-23T07:10:00Z"))
        func asOf(_ iso: String, _ now: Date) -> String? { ReadWords.asOf(iso, now: now, calendar: london) }
        XCTAssertEqual(asOf("2026-12-22T22:14:05.120Z", morning), "Tue 22 Dec at 22:14")
        XCTAssertEqual(asOf("2026-12-22T22:14:05Z", morning), "Tue 22 Dec at 22:14")
        XCTAssertNil(asOf("2026-12-23T00:05:00.000Z", morning))
        XCTAssertNil(asOf("", morning), "one that does not say is not called old")
        // Either side of midnight is one evening.
        XCTAssertNil(asOf("2026-12-22T23:58:00.000Z", try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-23T00:20:00Z"))))
        // In summer the day turns an hour before it does in Greenwich.
        let summer = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-08-15T07:00:00Z"))
        XCTAssertEqual(asOf("2026-08-14T22:30:00.000Z", summer), "Fri 14 Aug at 23:30")
        XCTAssertNil(asOf("2026-08-14T23:30:00.000Z", summer))
        XCTAssertEqual(ReadWords.day(try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-08-14T23:30:00Z")), calendar: london), ReadWords.Day(year: 2026, month: 8, day: 15))
    }

    func testOnlyStretchesWithEnoughInThem() throws {
        XCTAssertEqual(MeasureChart.spans(try measure((0..<10).map { _ in 50 })), [.fortnight])
        XCTAssertEqual(MeasureChart.spans(try measure((0..<365).map { _ in 50 })), [.fortnight, .quarter, .year])
        // Read every nine days or so.
        XCTAssertEqual(MeasureChart.spans(try measure((0..<180).map { $0 % 9 == 0 ? 41 : nil })), [.quarter, .year])
        XCTAssertEqual(MeasureChart.spans(try measure([])), [])
        XCTAssertNil(MeasureChart(try measure([]), span: .fortnight).last)
        // What somebody chose, where there is enough of it.
        let ten = try measure((0..<10).map { _ in 50 }), year = try measure((0..<365).map { _ in 50 })
        XCTAssertEqual(MeasureChart.span(.year, of: ten), .fortnight)
        XCTAssertEqual(MeasureChart.span(.year, of: year), .year)
        XCTAssertEqual(MeasureChart.span(nil, of: year), .fortnight)
        XCTAssertEqual(MeasureChart.span(nil, of: try measure([])), .fortnight)
    }

    // MARK: - Ahead

    func testWhatIsAheadStartsFromWhatWas() throws {
        let ahead: ReadAhead = try decode("""
        {"points":[{"date":"2026-12-23","value":50,"low":50,"high":50},{"date":"2026-12-30","value":52,"low":44,"high":60},
                   {"date":"2027-01-06","value":53,"low":43,"high":62}],"stops":[],"record":"","method":""}
        """)
        let chart = AheadChart(ahead, mean: (0..<200).map { _ in 50 }, format: .percent, fromZero: false)
        XCTAssertEqual(chart?.ahead.map(\.day), [0, 7, 14])
        XCTAssertEqual(chart?.behind.last?.day, 0)
        XCTAssertEqual(chart?.from, -56)
        XCTAssertEqual(chart?.to, 14)
        XCTAssertLessThan(chart?.scale.floor ?? 99, 43)
        let nothing: ReadAhead = try decode(#"{"points":[]}"#)
        XCTAssertNil(AheadChart(nothing, mean: [], format: .percent, fromZero: false))
    }

    // MARK: - Columns

    /// At the largest type there is no room for seven names, and a week with
    /// two days missing from under it is not a week.
    func testAWeekHasLettersAndNothingElseDoes() {
        func columns(_ labels: [String]) -> ReadColumns {
            ReadColumns(labels.enumerated().map { .init(id: "\($0.offset)", label: $0.element, name: $0.element, value: Double($0.offset)) },
                        format: .percent, fromZero: false)
        }
        XCTAssertEqual(columns(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]).letters, ["M", "T", "W", "T", "F", "S", "S"])
        XCTAssertNil(columns(["2024", "2025", "2026"]).letters)
        XCTAssertNil(columns(["N", "D", "J"]).letters)
        XCTAssertNil(columns(["1", "2", "10"]).letters)
    }

    func testAMonthOfThreeDaysIsAGap() {
        let columns = ReadColumns.months([.init(month: "2026-10", value: 60, days: 31), .init(month: "2026-11", value: 40, days: 30),
                                          .init(month: "2026-12", value: 99, days: 3)], format: .percent, fromZero: false)
        XCTAssertEqual(columns.columns.map(\.value), [60, 40, nil])
        XCTAssertEqual(columns.columns.map(\.label), ["O", "N", "D"])
        XCTAssertEqual(columns.ends, ["2026-10", "2026-11"])
        XCTAssertTrue(columns.columns[2].lit)
        XCTAssertEqual(columns.spoken, "October 2026, 60%. November 2026, 40%")
        XCTAssertTrue(columns.drawable)
        XCTAssertTrue(ReadColumns([.init(id: "a", label: "a", name: "a", value: 5), .init(id: "b", label: "b", name: "b", value: 5)],
                                  format: .count, fromZero: true).ends.isEmpty)
    }

    /// Two years of them, as Activities draws: which ones have a word under
    /// them, and which have a number over them.
    func testTwoYearsOfMonths() {
        let months: [ReadMonth] = (0..<24).map { index in
            let month = index % 12 + 1, year = 2025 + index / 12
            return ReadMonth(month: String(format: "%d-%02d", year, month), value: Double([3: 90, 14: 400, 20: 120, 23: 10][index] ?? 200), days: 12)
        }
        let all = ReadColumns.months(months, format: .km, fromZero: true, few: 0)
        XCTAssertEqual(all.columns.map(\.label).filter { !$0.isEmpty }, ["Apr", "Jul", "Oct", "2026", "Apr", "Jul", "Oct"])
        XCTAssertEqual(all.columns.first?.label, "", "no room for one at the edge")
        // The words over it are about the last twelve whole months, so the
        // number is on the one they name and not on one from the year before.
        let told = ReadColumns.months(months, format: .km, fromZero: true, few: 0, told: ReadColumns.judgedWhole(months))
        XCTAssertEqual(ReadColumns.judgedWhole(months).count, 12)
        XCTAssertFalse(ReadColumns.judgedWhole(months).contains("2026-12"), "it is not over")
        XCTAssertEqual(told.ends, ["2026-03"], "and a low one's would be written across its neighbours")
        // A dozen dots have room for both.
        let year = Array(months.suffix(12)), dots = ReadColumns.months(year, format: .percent, fromZero: false, told: ReadColumns.judged(year, least: 12))
        XCTAssertEqual(dots.ends, ["2026-03", "2026-12"])
        XCTAssertEqual(ReadColumns.judged(year), [], "none of them has fifteen days in it")
    }

    // MARK: - Two measures

    func testOneStrangeDayDoesNotSquashTheRest() throws {
        let points = (0..<200).map { "[\(6 + Double($0 % 20) / 10),\(Double($0 % 9) - 4)]" } + ["[40,0]"]
        let third = #"{"label":"","value":2,"figure":"","days":67}"#
        let link: ReadLink = try decode("""
        {"key":"slept","title":"Hours asleep","strength":"clear","rises":true,"points":[\(points.joined(separator: ","))],
         "thirds":[\(third),\(third),\(third)],"x":{"label":"Asleep","format":"hours"},"y":{"label":"","format":"percent"}}
        """)
        let chart = ReadScatter(link)
        XCTAssertEqual(chart.outside, 1)
        XCTAssertEqual(chart.note, "One of the days falls outside the picture.")
        XCTAssertLessThan(chart.x.top, 10)
        XCTAssertTrue(chart.y.ticks.contains(0), "\(chart.y.ticks)")
        XCTAssertEqual(chart.steps.count, 3)
        XCTAssertEqual(chart.steps[0].to, chart.steps[1].from, accuracy: 0.2)
        XCTAssertLessThanOrEqual(chart.steps[2].to, chart.x.top)
        XCTAssertEqual(link.strength, .clear)
    }

    // MARK: - A year

    private func year(_ label: String, days: Int, ahead: Bool = true, daily: Int = 3) throws -> TrainingRead.Year {
        let now = (0..<days).map { "\($0 * daily)" }.joined(separator: ","), last = (0..<365).map { "\($0 * 4)" }.joined(separator: ",")
        return try decode("""
        {"label":"\(label)","lastLabel":"\(Int(label)! - 1)","days":[\(now)],"last":[\(last)],"figure":"",
         "against":null,"ahead":\(ahead ? #"{"value":1200,"low":1100,"high":1500,"detail":""}"# : "null")}
        """)
    }

    func testAYearClimbsFromNoughtToToday() throws {
        let chart = YearChart(try year("2026", days: 100))
        XCTAssertEqual(chart.scale.floor, 0)
        XCTAssertGreaterThanOrEqual(chart.scale.top, 1500)
        XCTAssertEqual(chart.today, .init(day: 99, value: 297))
        XCTAssertEqual(chart.across, 99.0 / 364, accuracy: 0.0001)
        XCTAssertEqual(chart.length, 365)
        XCTAssertEqual(YearChart(try year("2028", days: 10)).length, 366)
        // April's letter is where the line comes down.
        XCTAssertEqual(chart.letters.map(\.text).joined(), "JFMMJJASOND")
    }

    func testLastYearsNameIsOnTheSideThisYearIsNot() throws {
        let behind = try XCTUnwrap(YearChart(try year("2026", days: 300)).named)
        XCTAssertEqual(behind.dot.day, 147)
        XCTAssertFalse(behind.under)
        let before = try XCTUnwrap(YearChart(try year("2026", days: 300, daily: 5)).named)
        XCTAssertEqual(before.dot.day, 147)
        XCTAssertTrue(before.under)
        // Under the line and just left of today, the page's line would come
        // down through it.
        let close = try XCTUnwrap(YearChart(try year("2026", days: 160, daily: 5)).named)
        XCTAssertEqual(close.dot.day, 240)
        // Not there yet: by where it is heading, 1,200 km by the end of it.
        XCTAssertFalse(try XCTUnwrap(YearChart(try year("2026", days: 40)).named).under)
        XCTAssertTrue(try XCTUnwrap(YearChart(try year("2026", days: 100, daily: 9)).named).under)
        XCTAssertFalse(try XCTUnwrap(YearChart(try year("2026", days: 100, ahead: false, daily: 9)).named).under)
    }

    func testAFingerOnAYearReadsBothOfThem() throws {
        let read = try year("2026", days: 100), chart = YearChart(read)
        XCTAssertEqual(chart.reading(50, read), .init(figure: "150 km", when: "20 Feb", note: "200 km by then in 2025"))
        XCTAssertEqual(chart.reading(200, read), .init(figure: "800 km", when: "20 Jul 2025"))
        XCTAssertEqual(chart.reading(9999, read)?.figure, "1,456 km")
        XCTAssertEqual(chart.atRest(read).when, "2026 so far")
        XCTAssertEqual(chart.atRest(read).note, chart.reading(99, read)?.note, "the same thing said the same way")
    }

    // MARK: - The web, and a route

    func testTheWebHasOneAtTheFootForTheLineToLeaveFrom() {
        // A phone, a small one, and the smallest.
        for width in [402.0, 375.0, 320.0] {
            for count in 1...14 {
                let (mark, name) = WebLayout.fit(count, in: width), radius = WebLayout.radius(in: width, mark: mark, name: name)
                let size = CGSize(width: width, height: WebLayout.tall(radius, mark: mark, name: name))
                let spots = WebLayout.spots(count, in: size, radius: radius, mark: mark, name: name)
                XCTAssertEqual(spots.count, count)
                XCTAssertEqual(spots[0].at.x, width / 2, accuracy: 0.01)
                XCTAssertEqual(spots[0].at.y, size.height / 2 + radius, accuracy: 0.01)
                XCTAssertTrue(spots.allSatisfy { $0.at.y <= spots[0].at.y + 0.01 })
                let names = spots.map { CGRect(x: $0.name.x - name.width / 2, y: $0.name.y - name.height / 2, width: name.width, height: name.height) }
                for box in names { XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: 0, dy: -0.5).contains(box), "\(count) at \(width)") }
                // Thirteen is everything there is to link.
                if count <= (width > 330 ? 13 : 11) { XCTAssertTrue(WebLayout.clear(spots, mark: mark, name: name), "\(count) at \(width)") }
                // The page's line goes down from the foot, and nothing is in it.
                let line = CGRect(x: width / 2 - 2, y: spots[0].at.y + mark / 2, width: 4, height: 60)
                XCTAssertFalse(names.contains { $0.intersects(line) })
            }
        }
        XCTAssertEqual(WebLayout.fit(11, in: 402).name.height, 31)
        XCTAssertEqual(WebLayout.fit(11, in: 402).mark, 34)
        XCTAssertEqual(WebLayout.fit(11, in: 375).name.height, 16)
        let bend = WebLayout.bend(CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), centre: CGPoint(x: 50, y: 100), pull: 0.5)
        XCTAssertEqual(bend, CGPoint(x: 50, y: 50))
    }

    func testARouteKeepsItsProportions() {
        // Twice as far north as it goes east, at sixty degrees north, where a
        // degree of longitude is half of one of latitude.
        let shape = RouteShape.points([(60, 10), (60.02, 10), (60.02, 10.02)])
        XCTAssertEqual(shape.map(\.y).max()! - shape.map(\.y).min()!, 1, accuracy: 0.001)
        XCTAssertEqual(shape.map(\.x).max()! - shape.map(\.x).min()!, 0.5, accuracy: 0.01)
        XCTAssertLessThan(shape.last!.y, shape.first!.y)
        XCTAssertTrue(RouteShape.points([(51, 0), (51, 0), (51, 0)]).isEmpty)
        XCTAssertTrue(RouteShape.points([(51, 0)]).isEmpty)
        XCTAssertLessThanOrEqual(RouteShape.points((0..<5000).map { (51 + Double($0) / 1e4, 0.1) }).count, 145)
    }
}
