import XCTest

/// The way round the app since 2026-10-27: Home is the house at the top left
/// of every place's first page, the tray along the foot holds the places and
/// More, and Home itself is one page: the bat phone at its top left, what it
/// may bring up chosen in Settings.
final class HomeNavigationTests: XCTestCase {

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

    /// Home has no button in the tray; every other place's first page has a
    /// house that goes back to it.
    @MainActor func testTheHouseGoesHome() {
        let app = launch()
        XCTAssertTrue(app.home.waitForExistence(timeout: 10), "the app did not open on Home")
        XCTAssertFalse(app.buttons["tray-today"].exists, "Home is in the tray")
        XCTAssertFalse(app.buttons["open-home"].exists, "Home shows a house that goes to itself")

        app.trayButton("Health").tap()
        let house = app.buttons["open-home"].firstMatch
        XCTAssertTrue(house.waitForExistence(timeout: 10), "no house on Health")
        XCTAssertFalse(app.home.exists)
        house.tap()
        XCTAssertTrue(app.home.waitForExistence(timeout: 10), "the house did not go Home")
    }

    /// More, in the tray, opens the More apps page — with the tray still
    /// along its foot and More lit.
    @MainActor func testMoreIsInTheTray() {
        let app = launch()
        XCTAssertTrue(app.openHub(), "More did not open the More apps page")
        XCTAssertTrue(app.tray.exists, "no tray on More")
        // Waited for: while More slides in, the page beneath still has its own
        // tray, where More is not lit, and one look can land on that one.
        let lit = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: app.trayButton("More"))
        XCTAssertEqual(XCTWaiter().wait(for: [lit], timeout: 10), .completed, "More is not lit on More")
        // Settings is one of the big four: a 2x2 square.
        let settings = app.descendants(matching: .any)["open-settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        XCTAssertEqual(settings.frame.width, settings.frame.height, accuracy: 2, "Settings is not square on More")
        XCTAssertFalse(app.descendants(matching: .any)["more-travel"].exists, "the Travel kit is still on More")
    }

    /// The bat phone is at the top left of a family phone's Home, where every
    /// other place has the house — and one tap only arms it.
    @MainActor func testTheBatPhoneIsAtTheTopLeft() {
        let app = launch()
        let beacon = app.buttons["bat-phone"].firstMatch
        XCTAssertTrue(beacon.waitForExistence(timeout: 15), "no bat phone on Home")
        XCTAssertLessThan(beacon.frame.midX, app.frame.midX, "the bat phone is not on the left")
        beacon.tap()
        let armed = NSPredicate(format: "label CONTAINS %@", "tap again to send")
        expectation(for: armed, evaluatedWith: beacon)
        waitForExpectations(timeout: 2.5)
        // Left alone, it stands down without sending.
        expectation(for: NSPredicate(format: "label == %@", "Bat phone"), evaluatedWith: beacon)
        waitForExpectations(timeout: 10)
    }

    /// An urgent alert takes the sentence's place, and gives it back.
    @MainActor func testAnUrgentAlertReplacesTheSentence() {
        let app = launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["today-urgent"].firstMatch.waitForExistence(timeout: 20), "the demo's urgent alert is not on Home")
        XCTAssertFalse(any["home-sentence"].firstMatch.exists, "the sentence is there as well")
        any["today-urgent-dismiss"].firstMatch.tap()
        XCTAssertTrue(any["home-sentence"].firstMatch.waitForExistence(timeout: 10), "the sentence did not come back")
    }

    /// Settings → Home has a switch for what Home may bring up.
    @MainActor func testSettingsChoosesWhatHomeBringsUp() {
        let app = launch()
        XCTAssertTrue(app.openSettings(), "no way into Settings")
        let row = app.descendants(matching: .any)["settings-home"].firstMatch
        XCTAssertTrue(app.scrollDown(to: row), "no Home row in Settings")
        row.tap()
        // The page itself first, so the swipes below are on it.
        XCTAssertTrue(app.descendants(matching: .any)["settings-home-colours"].firstMatch.waitForExistence(timeout: 10), "Settings → Home did not open")
        let toggle = app.switches["settings-home-tasks"].firstMatch
        XCTAssertTrue(app.scrollDown(to: toggle), "no Tasks switch")
        // The switch itself, at the row's end: a tap on the row's words does nothing.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        expectation(for: NSPredicate(format: "value == '0'"), evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
        // Back on, so the next test finds Home as it was.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
    }
}
