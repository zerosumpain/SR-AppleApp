import XCTest

/// Waiting on you: from Home to an answer without leaving the app.
final class WaitingUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20), "no tray")
        return app
    }

    @MainActor private func said(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
    }

    /// The one jkai has held longest is open already: approving it is two taps
    /// from Home, and the page says what happened where it was.
    @MainActor func testAnApprovalIsTwoTapsFromHome() {
        let app = launch()
        let stop = app.descendants(matching: .any)["home-stop-waiting"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 15), "nothing waiting on Home")
        stop.tap()
        let approve = app.buttons["approval-approve"].firstMatch
        XCTAssertTrue(approve.waitForExistence(timeout: 15), "the approval did not open by itself")
        approve.tap()
        XCTAssertTrue(said(app, "jkai is carrying on").waitForExistence(timeout: 10), "it does not say it was approved")
        XCTAssertFalse(approve.exists, "an answered approval can be answered again")
    }

    /// Words, then the button that needs them.
    @MainActor func testABuildsQuestionIsAnsweredInWords() {
        let app = launch()
        let stop = app.descendants(matching: .any)["home-stop-waiting"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 15), "nothing waiting on Home")
        stop.tap()
        let build = app.descendants(matching: .any)["waiting-build:demo-heating"].firstMatch
        XCTAssertTrue(app.scrollDown(to: build), "no paused build on the list")
        build.waitUntilStill()
        build.tap()
        let answer = app.buttons["waiting-answer-answer"].firstMatch
        let box = app.descendants(matching: .any)["waiting-text"].firstMatch
        XCTAssertTrue(app.scrollDown(to: answer), "no answer to give it")
        XCTAssertFalse(answer.isEnabled, "it can be answered with nothing")
        box.tap()
        box.typeText("The kitchen")
        XCTAssertTrue(answer.isEnabled, "words are there and it still cannot be sent")
        XCTAssertTrue(app.scrollDown(to: answer), "the keyboard covers the answer")
        answer.tap()
        XCTAssertTrue(said(app, "jkai has rewritten the brief").waitForExistence(timeout: 10), "it does not say what happened")
    }
}
