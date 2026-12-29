import XCTest
@testable import SRAppleApp

final class NewsTests: XCTestCase {
    private func story(favourite: Bool?) throws -> NewsStory {
        var json: [String: Any] = [
            "key": "hn:1", "source": "hn", "sourceLabel": "Hacker News", "id": "1",
            "title": "A story", "url": "https://example.com", "discussionUrl": "https://example.com/d",
            "domain": "example.com", "publishedAt": "2026-10-26T08:00:00Z",
            "score": 10, "commentCount": 2, "heat": 1.5, "rank": 1, "read": false, "kept": false, "alsoOn": [],
        ]
        if let favourite { json["favourite"] = favourite }
        return try JSONDecoder().decode(NewsStory.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// The favourite action is a toggle: a saved story drawn unsaved on Top
    /// is one tap from being un-saved by somebody trying to save it.
    @MainActor func testASavedStoryShowsSavedOnEveryView() throws {
        let store = NewsStore()
        XCTAssertTrue(store.isSaved(try story(favourite: true)))
        XCTAssertFalse(store.isSaved(try story(favourite: false)))
        XCTAssertFalse(store.isSaved(try story(favourite: nil)), "an older site: Top says nothing about saved")
        store.view = .favourites
        XCTAssertTrue(store.isSaved(try story(favourite: nil)), "an older site's Saved view holds only saved stories")
    }

    /// The review demo and the showcase shots read the same wire as the site's.
    func testTheDemosDeskHasEveryPartOfThePage() throws {
        func demo(_ method: String, _ path: String, _ body: String? = nil) throws -> Data {
            let url = try XCTUnwrap(URL(string: "https://example.com/\(path)"))
            return SRDemoFixtures.reply(method: method, url: url, body: body.map { Data($0.utf8) }).body
        }
        let feed = try JSONDecoder().decode(NewsFeed.self, from: demo("GET", "api/native/news?view=top"))
        XCTAssertEqual(NewsLine.firsts(feed.brief).count, 3)
        XCTAssertEqual(NewsLine.headlines(feed.brief).count, 4)
        XCTAssertEqual(NewsLine.talk(feed.brief).count, 3)
        XCTAssertGreaterThan(NewsLine.field(feed.stories, brief: feed.brief, gap: NewsFieldView.gap).count, 2)
        let less = try JSONDecoder().decode(NewsActed.self, from: demo("POST", "api/native/news/actions", #"{"action":"less"}"#))
        XCTAssertEqual(less.vote, -1)
        let topics = try JSONDecoder().decode(NewsTopics.self, from: demo("POST", "api/native/news/topics", #"{"op":"mute","word":"Golf"}"#))
        XCTAssertEqual(topics.mute.map(\.word), ["Golf", "Football"])
    }

    func testAMarkIsTakenOffTheWayItWasPutOn() {
        XCTAssertEqual(NewsAction.more.label(saved: false, vote: 1), "Take the mark off")
        XCTAssertEqual(NewsAction.less.label(saved: false, vote: 1), "Less like this")
        XCTAssertEqual(NewsAction.favourite.label(saved: true, vote: 0), "Remove from saved")
    }
}
