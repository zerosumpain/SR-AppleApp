import XCTest
@testable import SRAppleApp

final class NewsLineTests: XCTestCase {
    private func pulse(_ popularity: Double?, _ velocity: Double?, perHour: Double? = 42, trend: String? = "rising") -> NewsPulse {
        NewsPulse(popularity: popularity, velocity: velocity, perHour: popularity == nil ? nil : perHour, measured: true, trend: trend, line: [1, 2, 4])
    }

    private func named(_ key: String, _ pulse: NewsPulse?, relevance: Double? = nil) -> NewsBriefStory {
        NewsBriefStory(key: key, source: "hn", sourceLabel: "Hacker News", id: key, title: "Title \(key)", url: "https://example.com/\(key)",
                       discussionUrl: "https://example.com/d", domain: "example.com", author: nil, publishedAt: "2026-12-28T08:00:00Z", score: 1,
                       commentCount: 2, pulse: pulse, relevance: relevance, read: nil, favourite: nil, vote: nil)
    }

    private func brief(lede: String = "Exams move to April, and teachers doubt there is time.", stories: [NewsBriefStory],
                       first: [NewsBrief.First] = [], headlines: [NewsBrief.Headline] = [], threads: [NewsBrief.Talk] = []) -> NewsBrief {
        NewsBrief(at: "2026-12-28T17:15:00Z", lede: lede, headlines: headlines, threads: threads, overall: "", first: first, stories: stories)
    }

    // MARK: The sentence

    func testTheSummaryIsTheSentenceAndItsFirstClauseIsTheLoudPart() {
        let said = NewsLine.sentence(brief(stories: []), stories: 40, new: 5)
        XCTAssertEqual(said.runs, [.init("Exams move to April", .strong), .init(", and teachers doubt there is time.")])
        XCTAssertEqual(LineSentence.opened("Today, exams move to April.").runs, [.init("Today, exams move to April.", .strong)], "one word is not a clause")
    }

    func testAnOlderSiteStillOpensOnASentence() {
        XCTAssertEqual(NewsLine.sentence(nil, stories: 40, new: 5).spoken, "40 stories on the wires, 5 new since you last looked.")
        XCTAssertEqual(NewsLine.sentence(nil, stories: 1, new: 0).spoken, "1 story on the wires.")
        XCTAssertEqual(NewsLine.sentence(nil, stories: 0, new: 0).spoken, "Nothing on the wires just now.")
    }

    func testARowSaysWhereItCameFromAndCountsOnlyWhatIsThere() {
        XCTAssertEqual(NewsLine.provenance(named("a", nil).story, ago: "2h"), "Hacker News, 2h, 1 point, 2 comments")
    }

    func testAFeedThatNeverCameSaysWhy() {
        XCTAssertEqual(NewsLine.sentence(nil, stories: 0, new: 0, trouble: "No signal.").spoken, "The news didn\u{2019}t come. No signal.")
    }

    func testItSaysWhenItWasWritten() {
        XCTAssertEqual(NewsLine.written(brief(stories: []), zone: TimeZone(identifier: "Europe/London")!), "Written at 17:15")
        XCTAssertNil(NewsLine.written(nil))
    }

    // MARK: The stops

    func testEachStopIsAStoryTheBriefBroughtWithIt() {
        let b = brief(stories: [named("a", pulse(1, 0.5)), named("b", nil)], first: [.init(key: "b", why: "You follow maps."), .init(key: "gone", why: "x")],
                      headlines: [.init(key: "a", line: "Exams move."), .init(key: "gone", line: "x")],
                      threads: [.init(key: "a", mood: "against", says: "Not enough time.", read: 12, of: 80), .init(key: "a", mood: "furious", says: "x", read: 1, of: 1)])
        XCTAssertEqual(NewsLine.firsts(b).map(\.detail), ["You follow maps. Hacker News."])
        let headline = NewsLine.headlines(b)
        XCTAssertEqual(headline.map(\.title), ["Exams move."])
        XCTAssertEqual(headline.first?.detail, "Hacker News, speeding up")
        XCTAssertEqual(headline.first?.figure, "+42/h")
        XCTAssertEqual(NewsLine.talk(b).map(\.mood), ["Mostly against"], "a mood it has no words for is left out")
        XCTAssertEqual(NewsLine.talk(b).first?.read, "Top 12 of 80 comments read")
        XCTAssertEqual(NewsLine.talk(b).first?.about, "Title a. Top 12 of 80 comments read.")
        XCTAssertEqual(NewsLine.talk(brief(stories: [named("a?", nil)], threads: [.init(key: "a?", mood: "split", says: "x", read: 2, of: 3)])).first?.about,
                       "Title a? Top 2 of 3 comments read.")
    }

    func testASourceThatCountsNothingHasNoFigureAndNoBar() {
        XCTAssertNil(NewsLine.perHour(pulse(nil, nil)))
        XCTAssertNil(NewsLine.perHour(pulse(1, 0, perHour: 0.2)))
        let meters = NewsLine.meters(named("a", pulse(nil, nil), relevance: 0.04).story)
        XCTAssertTrue(meters.isEmpty)
        XCTAssertEqual(NewsLine.meters(named("a", pulse(0.9, 0.25), relevance: 0.7).story).spoken, "Popularity 90 of 100, speed 25 of 100, about you 70 of 100")
    }

    // MARK: What is moving

    func testTheFieldPutsPopularUpAndQuickRightAndNumbersTheFirst() {
        let b = brief(stories: [named("b", pulse(0, 1), relevance: 0.8)], first: [.init(key: "b", why: "x")])
        let dots = NewsLine.field([named("a", pulse(1, 0)).story, named("c", pulse(nil, nil)).story], brief: b, gap: (0.08, 0.1))
        XCTAssertEqual(dots.map(\.id), ["b", "a"])
        XCTAssertEqual(dots[0].place, 1)
        XCTAssertTrue(dots[0].lit)
        XCTAssertEqual([dots[1].x, dots[1].y], [0, 1])
    }

    func testNoDotIsUnderAnother() {
        let stories = (0..<60).map { named("k\($0)", pulse(1, 1)).story }
        let dots = NewsLine.field(stories, brief: nil, gap: (0.08, 0.1))
        XCTAssertEqual(dots.count, NewsLine.dots)
        for (i, a) in dots.enumerated() {
            XCTAssertTrue((0...1).contains(a.x) && (0...1).contains(a.y))
            for b in dots.dropFirst(i + 1) {
                let dx = (a.x - b.x) / 0.08, dy = (a.y - b.y) / 0.1
                XCTAssertGreaterThanOrEqual(dx * dx + dy * dy, 0.999)
            }
        }
    }

    // MARK: From the site

    func testAFeedFromAnOlderSiteStillReads() throws {
        let old = #"{"view":"top","sort":"time","updatedAt":"x","cached":false,"newSinceLast":0,"anchorCount":0,"sources":[],"stories":[]}"#
        let feed = try JSONDecoder().decode(NewsFeed.self, from: Data(old.utf8))
        XCTAssertNil(feed.brief)
        XCTAssertNil(feed.leftOut)
    }

    func testTheBriefReadsAsTheSiteSendsIt() throws {
        let sent = #"""
        {"at":null,"lede":"","headlines":[{"key":"a","line":"x"}],"threads":[],"overall":"","first":[{"key":"a","why":"y"}],"stories":[
        {"key":"a","source":"hn","sourceLabel":"HN","id":"1","title":"t","url":"u","discussionUrl":"d","domain":"e","author":null,"publishedAt":"p","score":3,
         "commentCount":4,"pulse":{"popularity":0.9,"velocity":0.5,"perHour":12.5,"measured":false,"trend":null,"line":[]},"relevance":null,"read":true,"favourite":false,"vote":-1}]}
        """#
        let brief = try JSONDecoder().decode(NewsBrief.self, from: Data(sent.utf8))
        XCTAssertEqual(NewsLine.firsts(brief).first?.story.vote, -1)
        XCTAssertEqual(NewsLine.firsts(brief).first?.story.read, true)
    }

    func testTopicsSayWhatTheyAreHiding() {
        XCTAssertEqual(NewsLine.topicsSaid(nil), "Follow a topic, or leave one out")
        XCTAssertEqual(NewsLine.topicsSaid([.init(word: "golf", stories: 2), .init(word: "tennis", stories: 1)]), "3 stories left out for golf, tennis")
    }
}
