import XCTest

/// Colours: picking a palette redraws the app behind the sheet, and the
/// sheet — outside what redraws — stays open while it does.
///
/// The demo always starts on Daylight (`SRPaletteChoice.stored`), so whatever
/// this leaves chosen does not follow the next test.
final class ColoursUITests: XCTestCase {

    @MainActor func testAPaletteRedrawsHomeBehindTheSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20))
        let any = app.descendants(matching: .any)

        openHomeSettings(app)
        any["settings-home-colours"].firstMatch.tap()

        let daylight = any["colours-preset-daylight"].firstMatch
        let posters = any["colours-preset-posters"].firstMatch
        XCTAssertTrue(posters.waitForExistence(timeout: 10), "the Colours sheet did not open")
        XCTAssertTrue(daylight.isSelected, "a demo starts on Daylight")
        posters.tap()

        // The tabs rebuild a moment later; the sheet must survive it.
        let picked = NSPredicate(format: "isSelected == true")
        expectation(for: picked, evaluatedWith: posters)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(any["colours-sheet"].firstMatch.exists, "the sheet closed when the app redrew")

        // The palettes and the wheels are under the looks.
        let ocean = any["colours-preset-ocean"].firstMatch
        XCTAssertTrue(app.scrollDown(to: ocean), "no palettes under the looks")
        ocean.tap()
        expectation(for: picked, evaluatedWith: ocean)
        waitForExpectations(timeout: 5)
        // Any of the wheels will do. One swipe in a sheet of this height can
        // carry the first, the family's, up under the title.
        let wheels = any.matching(NSPredicate(format: "identifier BEGINSWITH 'colours-hue-'"))
        for _ in 0..<6 where wheels.count == 0 { app.swipeUp() }
        XCTAssertGreaterThan(wheels.count, 0, "no colour wheels under the palettes")

        any["colours-done"].firstMatch.tap()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 10), "the app did not come back after the palette changed")
        XCTAssertTrue(app.openTab("Home"), "no way Home")
        XCTAssertTrue(app.home.waitForExistence(timeout: 10), "Home did not come back after the palette changed")
    }

    /// Settings' own Colours row: Settings is a sheet, and a sheet sits
    /// outside the tabs' environment — this tap trapped on a missing Router
    /// (build 121, 2026-10-20) while the Home path above was fine.
    @MainActor func testSettingsOpensColours() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20))
        XCTAssertTrue(app.openSettings(), "no way into Settings")
        let any = app.descendants(matching: .any)
        let row = any["settings-colours"].firstMatch
        XCTAssertTrue(app.scrollDown(to: row), "no Colours row in Settings")
        row.tap()
        let posters = any["colours-preset-posters"].firstMatch
        XCTAssertTrue(posters.waitForExistence(timeout: 10), "Settings did not open Colours")
        posters.tap()
        expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: posters)
        waitForExpectations(timeout: 5)
        any["colours-done"].firstMatch.tap()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 10), "the app did not survive Settings → Colours")
    }

    /// Settings → Home's own Colours row hands over to the Colours sheet.
    @MainActor func testHomeSettingsOpensColours() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20))
        let any = app.descendants(matching: .any)
        openHomeSettings(app)
        any["settings-home-colours"].firstMatch.tap()
        XCTAssertTrue(any["colours-preset-daylight"].firstMatch.waitForExistence(timeout: 10), "Settings → Home did not open Colours")
    }

    /// More → Settings → Home, with its Colours row on screen.
    @MainActor private func openHomeSettings(_ app: XCUIApplication) {
        XCTAssertTrue(app.openSettings(), "no way into Settings")
        let any = app.descendants(matching: .any)
        let home = any["settings-home"].firstMatch
        XCTAssertTrue(app.scrollDown(to: home), "no Home row in Settings")
        home.tap()
        XCTAssertTrue(any["settings-home-colours"].firstMatch.waitForExistence(timeout: 10), "no Colours row in Settings → Home")
    }
}
