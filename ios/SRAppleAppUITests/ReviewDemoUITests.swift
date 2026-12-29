import XCTest

/// The App Review demo, the way a reviewer reaches it: Welcome → "I have a
/// pairing code" → the review code → the whole app on made-up data, with the
/// Demo strip on every screen → Settings → Leave demo → Welcome.
///
/// `-SRStubNetwork` stands in for the site (DEBUG only): it says `{demo: true}`
/// to `UITEST-REVIEW-CODE` and 401s anything else, exactly as
/// `POST /api/native/review-demo` does for the real code, which is held on the
/// server and never in the app.
final class ReviewDemoUITests: XCTestCase {

    private let reviewCode = "UITEST-REVIEW-CODE"

    @MainActor func testAReviewerEntersTheDemoWithTheCodeAndLeavesFromSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRFreshInstall", "-SRStubNetwork"]
        app.launch()

        // Welcome, then the code box.
        let haveCode = app.buttons["welcome-have-code"]
        XCTAssertTrue(haveCode.waitForExistence(timeout: 20), "no way to type a code on Welcome")
        haveCode.tap()
        let field = app.textFields["code-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no code field")
        attach(app, "Review demo — the code box")

        // A wrong code is refused, and the phone stays on Welcome.
        field.tap()
        field.typeText("NOT-THE-CODE")
        XCTAssertTrue(app.buttons["code-submit"].exists, "no Continue button")
        // Return submits, as Continue does, and cannot be hidden by the keyboard.
        field.typeText("\n")
        XCTAssertTrue(app.descendants(matching: .any)["code-error"].waitForExistence(timeout: 15), "a wrong code said nothing")
        XCTAssertFalse(app.tray.exists, "a wrong code opened the app")

        // The review code opens the app, in the demo.
        field.tap()
        if let typed = field.value as? String, !typed.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count))
        }
        field.typeText(reviewCode + "\n")
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20), "the review code did not open the app")
        XCTAssertTrue(badge(app).waitForExistence(timeout: 10), "no Demo strip")
        // Everything, as an owner would see it.
        XCTAssertTrue(app.home.exists, "the demo did not open on Home")
        for tab in ["Family", "Games", "Chat", "Health", "More"] {
            XCTAssertTrue(app.trayButton(tab).exists, "missing \(tab) in the demo's tray")
        }
        attach(app, "Review demo — Today")

        // Family: the map and made-up people.
        XCTAssertTrue(app.openTab("Family"))
        XCTAssertTrue(byId(app, "family-orbit").waitForExistence(timeout: 15), "no family Orbit in the demo")
        XCTAssertTrue(badge(app).exists, "the Demo strip left on Family")
        attach(app, "Review demo — Family")

        // Health: the figures.
        XCTAssertTrue(app.openTab("Health"))
        attach(app, "Review demo — Health")

        // Chat: a message gets a canned reply.
        XCTAssertTrue(app.openTab("Chat"))
        let thread = byId(app, "thread-demo-thread-training")
        XCTAssertTrue(app.scrollDown(to: thread), "no demo threads")
        thread.tap()
        // First, what goes to outside AI companies: nothing is sent without a yes.
        let allow = app.buttons["ai-consent-allow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 15), "jkai did not ask before using outside AI companies")
        XCTAssertFalse(byId(app, "chat-composer").exists, "the composer was up before the yes")
        attach(app, "Review demo — AI and your data")
        // Both answers are in view, and "Not now" sends nothing and goes back.
        let decline = app.buttons["ai-consent-decline"]
        XCTAssertTrue(allow.isHittable && decline.isHittable, "an answer to the AI question is out of sight")
        decline.tap()
        XCTAssertTrue(app.scrollDown(to: thread), "Not now did not go back")
        thread.tap()
        XCTAssertTrue(allow.waitForExistence(timeout: 15), "asked once and then let through")
        allow.tap()
        let composer = byId(app, "chat-composer")
        XCTAssertTrue(composer.waitForExistence(timeout: 15))
        composer.tap()
        composer.typeText("How did I sleep?")
        app.buttons["chat-send"].tap()
        // The reply's own sign-off, not the strip's words.
        let reply = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "generated on this iPhone")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 20), "a demo message got no reply")
        attach(app, "Review demo — Chat reply")
        back(app)

        // News, Games, Steps and Tasks, through More.
        XCTAssertTrue(app.openTab("News"))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "news-first-")).firstMatch
            .waitForExistence(timeout: 15), "no demo stories")
        attach(app, "Review demo — News")
        back(app)
        XCTAssertTrue(app.openTab("Games"))
        XCTAssertTrue(byId(app, "games-screen").waitForExistence(timeout: 15), "no Games lobby in the demo")
        attach(app, "Review demo — Games")
        back(app)
        XCTAssertTrue(app.openTab("Steps"))
        XCTAssertTrue(byId(app, "steps-hero").waitForExistence(timeout: 15), "no step board in the demo")
        attach(app, "Review demo — Steps")
        back(app)

        // Tasks: confirm one waiting for a parent, and it moves on.
        XCTAssertTrue(app.openTab("Tasks"))
        // By label: the row's own identifier (`task-row-…`) is what its
        // children report, the button's included.
        let confirm = app.buttons["Confirm: Reading log signed"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 15), "no task waiting to be confirmed")
        confirm.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: confirm)
        wait(for: [gone], timeout: 15)
        attach(app, "Review demo — Tasks, one confirmed")
        back(app)

        // Settings says it is a demo, and leaves it.
        XCTAssertTrue(app.openTab("Home"))
        XCTAssertTrue(app.openSettings(), "no way into Settings")
        let leave = app.buttons["settings-leave-demo"]
        XCTAssertTrue(leave.waitForExistence(timeout: 10), "no Leave demo in Settings")
        XCTAssertFalse(byId(app, "settings-app-release").exists, "the review demo offers builds from outside the App Store")
        attach(app, "Review demo — Settings")
        leave.tap()
        XCTAssertTrue(app.buttons["welcome-google"].waitForExistence(timeout: 15), "leaving the demo did not go back to Welcome")
        XCTAssertFalse(app.tray.exists)
        XCTAssertFalse(badge(app).exists)
    }

    @MainActor func testTheDemoSurvivesARelaunchUntilLeft() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRFreshInstall", "-SRStubNetwork"]
        app.launch()
        let haveCode = app.buttons["welcome-have-code"]
        XCTAssertTrue(haveCode.waitForExistence(timeout: 20))
        haveCode.tap()
        let field = app.textFields["code-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(reviewCode + "\n")
        XCTAssertTrue(badge(app).waitForExistence(timeout: 20))

        // A reviewer who closes the app comes back to the demo, not Welcome.
        app.terminate()
        app.launchArguments = ["-SRStubNetwork"]
        app.launch()
        XCTAssertTrue(badge(app).waitForExistence(timeout: 20), "a relaunch dropped the demo")
        XCTAssertTrue(app.tray.exists)

        XCTAssertTrue(app.openSettings())
        let leave = app.buttons["settings-leave-demo"]
        XCTAssertTrue(leave.waitForExistence(timeout: 10))
        leave.tap()
        XCTAssertTrue(app.buttons["welcome-have-code"].waitForExistence(timeout: 15))
    }

    /// Block somebody from the long press on their message: it goes, the bar
    /// says so, and Unblock brings it back.
    @MainActor func testBlockingSomebodyInTheFamilyChatAndUnblocking() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.trayButton("Chat").waitForExistence(timeout: 20))
        app.trayButton("Chat").tap()
        let side = byId(app, "threads-side-family")
        XCTAssertTrue(side.waitForExistence(timeout: 15))
        side.tap()
        let open = byId(app, "thread-msg-family")
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        open.tap()
        let theirs = byId(app, "family-message-demo-msg-2")
        XCTAssertTrue(app.scrollDown(to: theirs) || theirs.waitForExistence(timeout: 5), "no message of Alex's")
        theirs.press(forDuration: 1.2)
        let block = app.buttons["Block Alex for…"]
        XCTAssertTrue(block.waitForExistence(timeout: 10), "no Block in the long press")
        XCTAssertTrue(app.buttons["Report…"].exists, "no Report in the long press")
        attach(app, "Family chat — block and report")
        block.tap()
        let hour = app.buttons["1 hour"]
        XCTAssertTrue(hour.waitForExistence(timeout: 10))
        hour.tap()
        let unblock = byId(app, "family-unblock-f_alex")
        XCTAssertTrue(unblock.waitForExistence(timeout: 15), "nothing says Alex is blocked")
        XCTAssertFalse(theirs.exists, "a blocked person's message stayed")
        attach(app, "Family chat — Alex blocked")
        unblock.tap()
        XCTAssertTrue(theirs.waitForExistence(timeout: 15), "unblocking did not bring the message back")
        XCTAssertFalse(unblock.exists)
    }

    // MARK: - Helpers

    /// Back out of a pushed screen to the root of its stack.
    @MainActor private func back(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        // On a place's first page the bar's first button is the house, not a
        // Back: tapping it would go Home rather than out of the page.
        if back.waitForExistence(timeout: 5), !["open-hub", "open-home"].contains(back.identifier) { back.tap() }
        _ = app.tray.waitForExistence(timeout: 5)
    }

    @MainActor private func badge(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["demo-badge"].firstMatch
    }

    @MainActor private func byId(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
