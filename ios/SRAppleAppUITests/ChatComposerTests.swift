import XCTest

/// The composer's behaviour, asserted — unlike `ShowcaseTests`, a miss here fails.
///
/// Runs against `-SRDemo`, where the chat endpoint answers every send with a
/// calm refusal. That is enough: what is under test is what the composer does
/// with the draft, not what the server does with the turn.
final class ChatComposerTests: XCTestCase {

    @MainActor func testSendingEmptiesTheComposer() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()

        XCTAssertTrue(app.trayButton("Chat").waitForExistence(timeout: 20))
        app.trayButton("Chat").tap()
        let thread = app.descendants(matching: .any)["thread-demo-thread-training"].firstMatch
        // Under the day's questions: a List has no row for it until then.
        XCTAssertTrue(app.scrollDown(to: thread))
        thread.tap()

        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 15))
        composer.tap()
        composer.typeText("How did the long run go")

        let send = app.buttons["chat-send"]
        XCTAssertTrue(send.isEnabled)
        send.tap()

        // Past anything the keyboard was still holding, so words written back
        // would be on screen by now.
        let later = expectation(description: "after the send")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { later.fulfill() }
        wait(for: [later], timeout: 5)

        let value = (composer.value as? String) ?? ""
        XCTAssertFalse(value.contains("long run"), "the sent text is still in the composer: \(value)")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Chat — after a send"
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testAttachOffersPhotosAndFiles() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()

        XCTAssertTrue(app.trayButton("Chat").waitForExistence(timeout: 20))
        app.trayButton("Chat").tap()
        let thread = app.descendants(matching: .any)["thread-demo-thread-training"].firstMatch
        // Under the day's questions: a List has no row for it until then.
        XCTAssertTrue(app.scrollDown(to: thread))
        thread.tap()

        let attach = app.descendants(matching: .any)["chat-attach"].firstMatch
        XCTAssertTrue(attach.waitForExistence(timeout: 15))
        attach.tap()
        XCTAssertTrue(app.buttons["Photo Library"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Choose File"].exists)

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Chat — attach menu"
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: - Approvals

    /// A turn that stops to ask is answered here, not on the website: the card
    /// says what it will do, and a yes lets the turn finish.
    @MainActor func testAnApprovalIsReadAndAnsweredHere() {
        let app = openTrainingThread()
        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 15))
        composer.tap()
        composer.typeText("Send Robin an email")
        app.buttons["chat-send"].tap()

        let approve = app.buttons["approval-approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 15), "the card did not appear")
        XCTAssertTrue(app.buttons["approval-reject"].exists)
        XCTAssertTrue(app.staticTexts["robin@example.com"].exists, "the card does not say who it goes to")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard is still over the card")
        approve.tap()

        let done = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Robin has it")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15), "the turn did not carry on after a yes")
        XCTAssertFalse(approve.exists, "the card is still there after its answer")
    }

    /// jkai shows how it is going about it, asks which, takes the press as the
    /// answer, and says what it can do next.
    @MainActor func testAChoiceIsAPressAndTheTurnCarriesOn() {
        let app = openTrainingThread()
        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 15))
        composer.tap()
        composer.typeText("Plan a walk for Saturday")
        app.buttons["chat-send"].tap()

        let river = app.buttons.matching(NSPredicate(format: "identifier == 'clarify-option' AND label CONTAINS 'The river path'")).firstMatch
        XCTAssertTrue(river.waitForExistence(timeout: 15), "the choice did not appear")
        XCTAssertTrue(app.descendants(matching: .any)["clarify-own-q1"].firstMatch.exists, "there is no room for something else")
        shoot(app, "Chat — a choice")
        river.tap()

        let done = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "The river path it is")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15), "the turn did not carry on after the choice")
        let next = app.buttons["Put it in my calendar"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10), "what it can do next is not offered")
        shoot(app, "Chat — steps and next moves")
        next.tap()
        XCTAssertTrue(app.staticTexts["Put it in my calendar"].firstMatch.waitForExistence(timeout: 10), "a next move is sent, not drafted")
        XCTAssertFalse(((composer.value as? String) ?? "").contains("calendar"))
    }

    /// The same question, answered in the message box instead.
    @MainActor func testTypingAnswersTheQuestion() {
        let app = openTrainingThread()
        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 15))
        composer.tap()
        composer.typeText("Plan a walk for Saturday")
        app.buttons["chat-send"].tap()
        XCTAssertTrue(app.buttons["clarify-option"].firstMatch.waitForExistence(timeout: 15))
        composer.tap()
        composer.typeText("The beach")
        app.buttons["chat-send"].tap()
        let done = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "The beach it is")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15), "typing did not answer the question")
    }

    // MARK: - The richer thread

    @MainActor private func openTrainingThread() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.trayButton("Chat").waitForExistence(timeout: 20))
        app.trayButton("Chat").tap()
        let thread = app.descendants(matching: .any)["thread-demo-thread-training"].firstMatch
        // Under the day's questions: a List has no row for it until then.
        XCTAssertTrue(app.scrollDown(to: thread))
        thread.tap()
        return app
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testAnEmptyComposerOffersTheMic() {
        let app = openTrainingThread()
        XCTAssertTrue(app.descendants(matching: .any)["chat-mic"].firstMatch.waitForExistence(timeout: 15),
                      "an empty composer should show the mic in the send button's place")
        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        composer.tap()
        composer.typeText("x")
        XCTAssertTrue(app.buttons["chat-send"].waitForExistence(timeout: 5), "typing should bring Send back")
    }

    @MainActor func testChartsTablesAndSourcesDraw() {
        let app = openTrainingThread()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "2 sources")).firstMatch.waitForExistence(timeout: 15),
                      "the sources line did not draw")
        shoot(app, "Chat — table")
        // The thread opens at its foot; the chart is on the earlier answer.
        let chart = app.descendants(matching: .any)["Distance (km) by Week"].firstMatch
        for _ in 0..<4 where !(chart.exists && chart.isHittable) { app.swipeDown() }
        XCTAssertTrue(chart.waitForExistence(timeout: 5), "the chart did not draw")
        shoot(app, "Chat — chart and sources")
        // What an answer looked up is over it, between the question and the words.
        let sources = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "2 sources")).firstMatch
        for _ in 0..<4 where !(sources.exists && sources.isHittable) { app.swipeDown() }
        XCTAssertTrue(sources.isHittable, "the sources are not over their answer")
        sources.tap()
        XCTAssertTrue(app.staticTexts["Marathon taper, what the studies say"].waitForExistence(timeout: 5))
        shoot(app, "Chat — sources sheet")
    }

    /// The desk drawer: opens from the toolbar on the answer being read,
    /// pages back to the earlier answer, and a desk button PREFILLS the
    /// composer rather than sending.
    @MainActor func testTheDeskOpensPagesAndAsksIntoTheComposer() {
        let app = openTrainingThread()
        let desk = app.buttons["chat-desk"]
        XCTAssertTrue(desk.waitForExistence(timeout: 15))
        // Wait for the transcript before opening, so the desk has its pages.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "2 sources")).firstMatch.waitForExistence(timeout: 15))
        desk.tap()

        XCTAssertTrue(app.buttons["desk-close"].waitForExistence(timeout: 5), "the drawer did not open")
        XCTAssertTrue(app.staticTexts["WEEK 7, TUESDAY OFF"].waitForExistence(timeout: 5), "the desk should open on the answer being read")
        shoot(app, "Chat — desk drawer")

        app.buttons["Previous page"].tap()
        XCTAssertTrue(app.staticTexts["WEEK 6, AT A GLANCE"].waitForExistence(timeout: 5), "paging back should show the earlier answer's page")
        shoot(app, "Chat — desk drawer, health page")

        let draft = app.buttons["desk-action-draft"]
        for _ in 0..<5 where !(draft.exists && draft.isHittable) { app.swipeUp() }
        XCTAssertTrue(draft.exists, "the ask button did not draw")
        draft.tap()

        // An ask closes the drawer and fills the composer — and sends nothing.
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["desk-close"])
        let composer = app.descendants(matching: .any)["chat-composer"].firstMatch
        expectation(for: NSPredicate(format: "value CONTAINS[c] %@", "Draft week 7"), evaluatedWith: composer)
        // 15, not 5: on the CI simulator the drawer's close and the composer's
        // fill landed just past five seconds (recorded 2026-10-04) — the
        // outcome was right, the clock was tight. 45, not 15: on 2026-12-22 the
        // recording shows both done within seconds, and a slow runner still
        // had not finished looking at fifteen.
        waitForExpectations(timeout: 45)
        XCTAssertTrue(app.buttons["chat-send"].waitForExistence(timeout: 3), "a prefilled composer offers Send")
        shoot(app, "Chat — desk ask prefilled")
    }

    @MainActor func testModelAndThinkingSheet() {
        let app = openTrainingThread()
        let actions = app.buttons["Thread actions"]
        XCTAssertTrue(actions.waitForExistence(timeout: 15))
        actions.tap()
        let item = app.buttons["Model & thinking"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
        XCTAssertTrue(app.staticTexts["GPT-6 Astra"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Medium"].exists, "the thinking levels did not list")
        shoot(app, "Chat — model and thinking")
    }

    @MainActor func testANewThreadOffersStarters() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.trayButton("Chat").waitForExistence(timeout: 20))
        app.trayButton("Chat").tap()
        let new = app.buttons["thread-new"]
        XCTAssertTrue(new.waitForExistence(timeout: 15))
        new.tap()
        // The demo's day has a late task on it, so the first question is that.
        XCTAssertTrue(app.buttons["chat-ask-task"].firstMatch.waitForExistence(timeout: 15), "the late task is not a question")
        let asks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "chat-ask-"))
        XCTAssertGreaterThanOrEqual(asks.count, 3, "a new thread should offer a few questions about today")
        shoot(app, "Chat — a new thread")
    }
}
