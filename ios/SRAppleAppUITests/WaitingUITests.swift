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

    /// Actions is on Home whatever the day has, and what goes together is dealt
    /// with there, by a button, and taken back.
    @MainActor func testWhatGoesTogetherIsDealtWithFromHome() {
        let app = launch()
        let door = app.descendants(matching: .any)["home-stop-actions"].firstMatch
        XCTAssertTrue(app.scrollDown(to: door), "no way to Actions on Home")
        door.waitUntilStill()
        door.tap()
        let row = app.descendants(matching: .any)["waiting-joined:demo-passport"].firstMatch
        XCTAssertTrue(app.scrollDown(to: row), "nothing that goes together")
        row.waitUntilStill()
        row.tap()
        let press = app.buttons["waiting-answer-do"].firstMatch
        XCTAssertTrue(app.scrollDown(to: press), "no button that deals with it")
        press.tap()
        XCTAssertTrue(app.buttons["waiting-answer-undo"].firstMatch.waitForExistence(timeout: 10), "it cannot be taken back")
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

    /// A key jkai asked for in a thread, typed in the private form. The app
    /// used to stop dead as the form closed, with the key saved: the thread
    /// was being laid out over and over behind it. So this ends by using it.
    @MainActor func testAKeyIsSavedAndTheThreadCarriesOn() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo", "-SRDemoKeys"]
        app.launch()
        XCTAssertTrue(app.openTab("Chat"), "no Chat")
        let thread = app.descendants(matching: .any)["thread-demo-thread-training"].firstMatch
        XCTAssertTrue(app.scrollDown(to: thread), "no thread to open")
        thread.waitUntilStill()
        thread.tap()
        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 15), "no composer")
        composer.tap()
        composer.typeText("When is high tide on Saturday?")
        app.buttons["chat-send"].tap()

        let add = app.buttons["key-ask-open"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 15), "jkai did not ask for the key")
        add.waitUntilStill()
        XCTAssertTrue(add.isHittable, "the keyboard covers the card")
        add.tap()
        let key = app.secureTextFields["key-form-api_key"]
        XCTAssertTrue(key.waitForExistence(timeout: 15), "no box for the key")
        key.waitUntilStill()
        key.tap()
        key.typeText("demo-key-0000")
        app.buttons["key-form-save"].tap()
        let done = app.buttons["key-form-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15), "the key was not saved")
        done.tap()

        XCTAssertTrue(said(app, "10:42").waitForExistence(timeout: 20), "the turn did not carry on")
        XCTAssertFalse(add.exists, "the card is still up")
        composer.tap()
        composer.typeText("Thanks")
        app.buttons["chat-send"].tap()
        XCTAssertTrue(said(app, "demo reply").waitForExistence(timeout: 20), "the thread does not answer any more")
    }
}
