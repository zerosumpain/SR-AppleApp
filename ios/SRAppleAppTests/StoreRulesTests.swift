import XCTest
@testable import SRAppleApp

/// What App Review asks of the app: a yes before anything goes to an AI
/// company, a way to report a message, and an App Store copy that leaves
/// updating to the App Store.
@MainActor
final class StoreRulesTests: XCTestCase {

    private func freshDefaults() throws -> UserDefaults {
        let name = "store-rules-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return try XCTUnwrap(UserDefaults(suiteName: name))
    }

    private func reply(_ id: String) -> FamilyMessageReply {
        FamilyMessageReply(id: id, fromId: "c", fromName: "Robin", mine: false, body: "Yes", reaction: false, at: "")
    }

    func testNothingIsAllowedUntilSomebodySaysSo() throws {
        let defaults = try freshDefaults()
        let consent = AIConsent(defaults: defaults)
        XCTAssertFalse(consent.granted)
        consent.allow()
        XCTAssertTrue(consent.granted)
        XCTAssertTrue(AIConsent(defaults: defaults).granted, "a yes did not outlive the app")
        consent.withdraw()
        XCTAssertFalse(AIConsent(defaults: defaults).granted, "a no did not outlive the app")
    }

    func testAYesToAnOlderListIsNotAYesToThisOne() throws {
        let defaults = try freshDefaults()
        defaults.set(AIConsent.version - 1, forKey: AIConsent.key)
        XCTAssertFalse(AIConsent(defaults: defaults).granted)
    }

    func testAReportedMessageGoesWithItsReplies() {
        let first = reply("r1"), second = reply("r2")
        let messages = [
            FamilyMessage(id: "m1", fromId: "a", fromName: "Sam", mine: false, body: "One", at: "", replies: [first, second]),
            FamilyMessage(id: "m2", fromId: "b", fromName: "Alex", mine: false, body: "Two", at: ""),
        ]
        XCTAssertEqual(FamilyMessages.visible(messages, hidden: []), messages)
        XCTAssertEqual(FamilyMessages.visible(messages, hidden: ["m1"]).map(\.id), ["m2"])
        let withoutReply = FamilyMessages.visible(messages, hidden: ["r1"])
        XCTAssertEqual(withoutReply.map(\.id), ["m1", "m2"])
        XCTAssertEqual(withoutReply.first?.replies.map(\.id), ["r2"])
    }

    func testABlockTakesOnePersonOffTheListAndBringsThemBack() throws {
        let clock = SRDemoFixtures.DemoClock(now: Date())
        let demo = FamilyMessagesDemo()
        func feed() throws -> FamilyMessagesFeed {
            try JSONDecoder().decode(FamilyMessagesFeed.self, from: Data(try XCTUnwrap(demo.feed(clock)).utf8))
        }
        func writers(_ feed: FamilyMessagesFeed) -> Set<String> {
            Set(feed.messages.map(\.fromId) + feed.messages.flatMap(\.replies).map(\.fromId))
        }
        XCTAssertTrue(writers(try feed()).contains("f_robin"))
        _ = demo.block(Data(#"{"personId":"f_robin","hours":8}"#.utf8), clock: clock)
        let during = try feed()
        XCTAssertFalse(writers(during).contains("f_robin"))
        XCTAssertTrue(writers(during).contains("f_alex"))
        XCTAssertEqual(during.blocked.map(\.name), ["Robin"])
        let left = try XCTUnwrap(during.blocked.first?.ends).timeIntervalSinceNow
        XCTAssertEqual(left, 8 * 3600, accuracy: 120)
        _ = demo.block(Data(#"{"personId":"f_robin","hours":0}"#.utf8), clock: clock)
        XCTAssertTrue(writers(try feed()).contains("f_robin"))
        XCTAssertEqual(try feed().blocked, [])
    }

    func testAnOlderSiteSaysNothingOfBlocks() throws {
        XCTAssertEqual(try JSONDecoder().decode(FamilyMessagesFeed.self, from: Data(#"{"messages":[]}"#.utf8)).blocked, [])
    }

    func testAReportSaysWhoAndWhatWhateverIsInIt() throws {
        let url = try XCTUnwrap(FamilyMessages.reportMail(id: "m1", name: "Sam", body: "2+2 & you? #no"))
        XCTAssertTrue(url.absoluteString.hasPrefix("mailto:\(FamilyMessages.reportAddress)?"))
        XCTAssertFalse(url.absoluteString.contains("+"))
        let body = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "body" }?.value
        XCTAssertEqual(body?.contains("From: Sam\nMessage: 2+2 & you? #no\nReference: m1"), true)
    }

    func testOnlyTheAppStoresCopyLeavesUpdatesToApple() {
        XCTAssertTrue(AppUpdate.isAppStore(adHoc: false, commit: "abc", receipt: "receipt"))
        XCTAssertTrue(AppUpdate.isAppStore(adHoc: false, commit: "abc", receipt: nil))
        XCTAssertFalse(AppUpdate.isAppStore(adHoc: false, commit: "abc", receipt: "sandboxReceipt"), "TestFlight")
        XCTAssertFalse(AppUpdate.isAppStore(adHoc: true, commit: "abc", receipt: "receipt"), "the ad-hoc copy")
        XCTAssertFalse(AppUpdate.isAppStore(adHoc: false, commit: "", receipt: "receipt"), "an Xcode run")
    }
}
