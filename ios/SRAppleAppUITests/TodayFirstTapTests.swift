import XCTest

/// Home answers the FIRST tap, and holds still.
///
/// The step board took two or three taps to open from Today (reported
/// 2026-10-05): what was above it changed height as data landed, so a tap that
/// began on the card ended off it. Home is one page now, with a sentence of a
/// fixed height, an Orbit of a fixed height and the day's stops under them —
/// these tap a stop as early as it is there, and allow exactly one tap.
final class TodayFirstTapTests: XCTestCase {

    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"] + extra
        app.launch()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20))
        return app
    }

    @MainActor func testAStopOpensOnTheFirstTap() {
        // Three cold launches: the miss was intermittent, so one pass proves little.
        for attempt in 1...3 {
            let app = launch()
            // The demo's bins are late, whatever the hour.
            let stop = app.descendants(matching: .any)["home-stop-tasks"].firstMatch
            XCTAssertTrue(stop.waitForExistence(timeout: 15), "no late task on Home's line (launch \(attempt))")
            // No swiping to "find" it: `tap()` scrolls it into view itself, and
            // only when it must.
            stop.tap()
            XCTAssertTrue(
                app.descendants(matching: .any)["family-tasks-screen"].firstMatch.waitForExistence(timeout: 10),
                "one tap on the stop did not open the list (launch \(attempt))"
            )
            app.terminate()
        }
    }

    /// Nothing under the sentence moves once it is there. `-SRStoreShots`
    /// drops the demo's urgent alert, which takes the sentence's place whenever
    /// the inbox lands. Read once the first stop is drawn, then again later.
    @MainActor func testHomeDoesNotMoveUnderTheThumb() {
        let app = launch(["-SRStoreShots"])
        let any = app.descendants(matching: .any)
        let hero = any["today-hero"].firstMatch
        let family = any["today-family"].firstMatch
        let line = any["home-line"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 15), "no sentence on Home")
        XCTAssertTrue(family.waitForExistence(timeout: 15), "no family on Home")
        XCTAssertTrue(any["home-stop-tasks"].firstMatch.waitForExistence(timeout: 15), "no stops on Home")

        // Against the sentence's top, so a page that moves as a whole for some
        // other reason (the connections banner) is not blamed on this.
        func read() -> (hero: CGFloat, family: CGRect, line: CGFloat) {
            let top = hero.frame.minY
            return (hero.frame.height, family.frame.offsetBy(dx: 0, dy: -top), line.frame.minY - top)
        }
        let before = read()
        let pause = expectation(description: "everything has landed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { pause.fulfill() }
        wait(for: [pause], timeout: 10)
        let after = read()
        XCTAssertEqual(after.hero, before.hero, accuracy: 1, "the sentence changed height")
        Self.assertSame(after.family, before.family, "the family moved after it appeared")
        XCTAssertEqual(after.line, before.line, accuracy: 1, "the stops moved after they appeared")
    }

    /// Within a point: layout rounds to the screen's pixels.
    private static func assertSame(_ a: CGRect, _ b: CGRect, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.width, b.width), (a.height, b.height)] {
            XCTAssertEqual(x, y, accuracy: 1, "\(message): \(a) vs \(b)", file: file, line: line)
        }
    }

    /// A member's sentence is about them, with nothing of the owner's readiness.
    @MainActor func testAMembersSentenceIsTheirOwn() {
        let app = launch(["-SRDemoMember"])
        let sentence = app.descendants(matching: .any)["home-sentence"].firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: 15), "no sentence on a member's Home")
        XCTAssertTrue(sentence.label.hasPrefix("Good ") || sentence.label.hasPrefix("Hello"), "not a greeting: \(sentence.label)")
        for word in ["primed", "Readiness", "asleep"] {
            XCTAssertFalse(sentence.label.contains(word), "a member's Home says the owner's \(word): \(sentence.label)")
        }
    }

    /// The family on Home: the Orbit, and only where everyone is.
    @MainActor func testTheFamilyCardSaysOnlyWhere() {
        let app = launch()
        let card = app.descendants(matching: .any)["today-family"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15), "no family on Home")
        XCTAssertTrue(app.descendants(matching: .any)["family-orbit"].firstMatch.waitForExistence(timeout: 10),
                      "the family has no Orbit")
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "km/h")).firstMatch.exists,
                       "Home says how fast somebody is going")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Home — family Orbit"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
