import XCTest

/// The Health tab's deeper read, asserted — against `-SRDemo`, whose digest is
/// SR-Health's real output over /health's mock series.
final class HealthHubTests: XCTestCase {

    @MainActor private func openHealth() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"]
        app.launch()
        XCTAssertTrue(app.trayButton("Health").waitForExistence(timeout: 20))
        app.trayButton("Health").tap()
        // The demo has a lapsed Gmail, so the connections banner sits at the
        // top of the tab. In full it takes ~270pt of the viewport, and a whole
        // swipe can then carry a row from below the fold to UNDER the banner
        // (not hittable) in one step. These tests are about the Health tab:
        // dismiss the banner first.
        let dismiss = app.descendants(matching: .any)["connections-banner-dismiss"].firstMatch
        if dismiss.waitForExistence(timeout: 5) { dismiss.tap() }
        return app
    }

    @MainActor private func openInsights() -> XCUIApplication {
        let app = openHealth()
        let insights = app.buttons["health-insights"]
        XCTAssertTrue(reveal(app, insights), "no Insights stop on the tab")
        insights.tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor private func shoot(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Scroll until the element is on screen, or give up after a few swipes.
    @MainActor private func reveal(_ app: XCUIApplication, _ element: XCUIElement, swipes: Int = 10) -> Bool {
        for _ in 0..<swipes {
            if element.waitForExistence(timeout: 1.5) && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    /// The tab itself, top to bottom: last night, this iPhone's heart rate,
    /// the week, and the pages further in. Each page has one way in.
    @MainActor func testTheLineRunsFromLastNightToThePagesFurtherIn() {
        let app = openHealth()
        let sentence = app.descendants(matching: .any)["health-sentence"].firstMatch
        XCTAssertTrue(reveal(app, sentence), "no sentence at the top of the tab")
        XCTAssertTrue(sentence.label.contains("primed at 72"), "the sentence does not say how you are: \(sentence.label)")

        XCTAssertTrue(reveal(app, app.buttons["health-sleep"]), "no last night on the line")
        shoot(app, "Health — the line leaves the rings")
        let chart = app.descendants(matching: .any)["Heart rate over the last 24 hours"].firstMatch
        XCTAssertTrue(reveal(app, chart), "the heart-rate chart did not draw")
        shoot(app, "Health — heart rate")

        for id in ["health-all-activities", "health-insights", "health-routes", "health-segments"] {
            XCTAssertTrue(reveal(app, app.buttons[id]), "no \(id) stop on the tab")
        }
        shoot(app, "Health — further in")
    }

    /// The coach, from the front page: a morning that hurts changes the word, a
    /// red flag stops everything, and only the page takes it back.
    @MainActor func testTheCoachAnswersToHowYouAre() {
        let app = openHealth()
        XCTAssertTrue(reveal(app, app.buttons["health-coach"]), "no coach on the front of Health")
        app.buttons["health-coach"].tap()
        let word = app.descendants(matching: .any)["coach-word"].firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 10), "the coach did not open")
        let before = word.label
        shoot(app, "Coach — today")
        let sore = app.buttons["coach-pain-6"]
        XCTAssertTrue(reveal(app, sore), "nowhere to say it hurts")
        sore.tap()
        XCTAssertTrue(app.buttons["coach-place-knee"].waitForExistence(timeout: 5), "it does not ask where")
        expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: word)
        waitForExpectations(timeout: 10)
        let flag = app.buttons["coach-flag"]
        XCTAssertTrue(reveal(app, flag), "no way to say it was a danger sign")
        flag.tap()
        XCTAssertTrue(app.buttons["coach-ring-999"].waitForExistence(timeout: 10), "a danger sign does not offer 999")
        shoot(app, "Coach — stop")
        XCTAssertTrue(reveal(app, app.buttons["coach-mistake"]), "no way to take it back")
        app.buttons["coach-mistake"].tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["coach-ring-999"])
        waitForExpectations(timeout: 10)
    }

    /// Weights are offered, come on when asked for, and are written down.
    @MainActor func testWeightsComeOnWhenAskedFor() {
        let app = openHealth()
        app.buttons["health-strip-coach"].tap()
        let ask = app.buttons["coach-weights-gym"]
        XCTAssertTrue(reveal(app, ask, swipes: 25), "weights are not offered")
        ask.tap()
        let left = app.buttons["coach-left-leg-press-2"]
        XCTAssertTrue(reveal(app, left), "the routine did not come on")
        shoot(app, "Coach — weights")
        left.tap()
        let save = app.buttons["coach-weights-save"]
        XCTAssertTrue(reveal(app, save, swipes: 16), "nowhere to save it")
        save.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: save)
        waitForExpectations(timeout: 10)
        shoot(app, "Coach — weights, done")
    }

    @MainActor func testGoalsOpenFromTheStrip() {
        let app = openHealth()
        app.buttons["health-strip-goals"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["health-goals-page"].firstMatch.waitForExistence(timeout: 10), "Goals did not open")
        shoot(app, "Goals")
    }

    /// Sleep: the measure, with last night, the week from both devices and the
    /// overnight vitals inside it, one push off the tab. In by the strip under
    /// the bar: its chips were out of sight for two months and nothing here had
    /// ever tapped one.
    @MainActor func testSleepOpensWithTheNight() {
        let app = openHealth()
        let chip = app.buttons["health-strip-sleep"]
        let first = app.buttons["health-strip-coach"]
        XCTAssertTrue(first.waitForExistence(timeout: 10) && first.isHittable, "the strip under the bar has no chips to tap")
        // Coach and Goals come before it, so on a narrow phone it starts off the edge.
        if !chip.isHittable { first.swipeLeft() }
        XCTAssertTrue(chip.isHittable, "Sleep cannot be reached along the strip")
        chip.tap()
        XCTAssertTrue(app.navigationBars["Sleep"].waitForExistence(timeout: 10), "Sleep did not open")
        XCTAssertTrue(app.descendants(matching: .any)["health-measure-sentence"].firstMatch.waitForExistence(timeout: 10), "no sentence over it")
        XCTAssertTrue(reveal(app, app.descendants(matching: .any)["sleep-last-night"].firstMatch), "no last night")
        shoot(app, "Health — sleep")
        XCTAssertTrue(reveal(app, app.descendants(matching: .any)["sleep-week"].firstMatch), "no week of nights")
        XCTAssertTrue(reveal(app, app.descendants(matching: .any)["health-vital-rhr"].firstMatch, swipes: 16), "no overnight vitals")
        shoot(app, "Health — sleep, both ways")
    }

    /// The rings are the readiness answer, not a door to a second Readiness
    /// screen: they say the verdict, and a figure on the line under them opens
    /// that figure's own page.
    @MainActor func testTheRingsSayTheVerdictAndAFigureOpens() {
        let app = openHealth()
        let hero = app.descendants(matching: .any)["health-readiness"].firstMatch
        XCTAssertTrue(reveal(app, hero), "no readiness on the tab")
        XCTAssertTrue(hero.label.localizedCaseInsensitiveContains("Primed"), "the rings do not say the verdict")
        XCTAssertFalse(app.navigationBars["Readiness"].exists)
        shoot(app, "Health — readiness")

        let hrv = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "HRV")).firstMatch
        XCTAssertTrue(reveal(app, hrv), "no HRV on the line")
        hrv.tap()
        XCTAssertTrue(app.navigationBars["HRV"].waitForExistence(timeout: 10), "HRV did not open its page")
    }

    /// A chart is read by a finger, and does not hold on to the page. Apple's own
    /// selection took every finger that landed on one: a swipe that began there
    /// scrolled nothing.
    @MainActor func testAChartIsReadAndThePageStillScrolls() {
        let app = openHealth()
        let recovery = app.buttons["health-figure-recovery"]
        XCTAssertTrue(reveal(app, recovery), "no recovery on the line")
        recovery.tap()
        let chart = app.descendants(matching: .any)["health-chart"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 15), "the chart did not draw")

        // A tap reads the day under it, for a few seconds: on a slow machine
        // they can be over before anybody has looked.
        let rest = chart.value as? String ?? ""
        XCTAssertFalse(rest.isEmpty, "the chart says nothing at rest")
        var read = rest
        for _ in 0..<3 where read == rest {
            chart.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)).tap()
            read = chart.value as? String ?? ""
        }
        shoot(app, "Health — a day read off the chart")
        XCTAssertNotEqual(read, rest, "a tap on the chart read nothing")

        // Along it, towards the right, which anywhere else on a page goes back.
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)), withVelocity: .default, thenHoldForDuration: 0.1)
        XCTAssertTrue(app.navigationBars["Recovery"].exists && chart.exists, "reading along the chart left the page")

        // And up from it, which is the page's.
        let top = chart.frame.minY, from = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -240)), withVelocity: .default, thenHoldForDuration: 0.1)
        XCTAssertLessThan(chart.frame.minY, top - 100, "a swipe that starts on the chart does not move the page")
    }

    /// The planner's map takes a tap and a pinch, and roams only full screen: a
    /// swipe that starts on it is the page's as well.
    @MainActor func testThePlannersMapLetsThePageScroll() {
        let app = openHealth()
        let routes = app.buttons["health-routes"]
        XCTAssertTrue(reveal(app, routes), "no Routes stop on the tab")
        routes.tap()
        let plan = app.descendants(matching: .any)["routes-plan"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 15), "no way to plan a route")
        plan.tap()
        let map = app.descendants(matching: .any)["plan-map"].firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 15), "the planner has no map")
        let top = map.frame.minY, from = map.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -240)), withVelocity: .default, thenHoldForDuration: 0.1)
        shoot(app, "Routes — the planner, scrolled by its map")
        XCTAssertLessThan(map.frame.minY, top - 100, "a swipe that starts on the map does not move the page")
    }

    /// Keeping one of the ways that came back opens it, in the planner's place,
    /// and it is still there once the planner and its map have gone.
    @MainActor func testAPlanThatIsKeptOpensAndStays() {
        let app = openHealth()
        let routes = app.buttons["health-routes"]
        XCTAssertTrue(reveal(app, routes), "no Routes stop on the tab")
        routes.tap()
        let plan = app.descendants(matching: .any)["routes-plan"].firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 15), "no way to plan a route")
        plan.tap()
        let go = app.buttons["plan-go"]
        XCTAssertTrue(reveal(app, go), "no Plan button")
        go.tap()
        XCTAssertTrue(app.descendants(matching: .any)["plan-candidate-1"].firstMatch.waitForExistence(timeout: 20), "nothing came back")
        let save = app.buttons["plan-save"]
        XCTAssertTrue(reveal(app, save), "no way to keep one")
        save.tap()
        let sentence = app.descendants(matching: .any)["route-sentence"].firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: 15), "the one kept did not open")
        XCTAssertFalse(sentence.waitForNonExistence(timeout: 6), "the one kept did not stay")
        shoot(app, "Routes — one that was kept")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Routes"].waitForExistence(timeout: 10), "one Back should return to Routes")
    }

    /// Insights opens on what goes with what. One of them touched shows its own
    /// links, and a link opens the page about the two.
    @MainActor func testTheWebDrawsAndALinkOpens() {
        let app = openInsights()
        XCTAssertTrue(app.descendants(matching: .any)["insights-sentence"].firstMatch.waitForExistence(timeout: 10), "no sentence over Insights")
        let sleep = app.buttons["insights-node-sleep"]
        XCTAssertTrue(sleep.waitForExistence(timeout: 10) && sleep.isHittable, "no web of what goes with what")
        shoot(app, "Health — what goes with what")
        sleep.tap()
        XCTAssertTrue(reveal(app, app.staticTexts["What goes with sleep"]), "touching Sleep did not show its own links")
        let link = app.buttons["insights-link-bed-sleep"]
        XCTAssertTrue(reveal(app, link), "bedtime is not among the links of Sleep")
        shoot(app, "Health — what goes with sleep")
        link.tap()
        XCTAssertTrue(app.descendants(matching: .any)["health-link"].firstMatch.waitForExistence(timeout: 10), "the link did not open its page")
        // ONE screen was pushed: a single Back is Insights again.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 10), "one Back should return to Insights")
    }

    /// What has crossed its line, and where each measure is heading.
    @MainActor func testWhatNeedsALookAndWhatIsAhead() {
        let app = openInsights()
        let tripped = app.descendants(matching: .any)["tripwire-sleep-balance"].firstMatch
        XCTAssertTrue(reveal(app, tripped), "a live tripwire should be in Insights")
        XCTAssertTrue(tripped.label.contains("Tripped"), "it does not say it has tripped: \(tripped.label)")
        shoot(app, "Health — needs a look")
        let ahead = app.buttons["insights-ahead-recovery"]
        XCTAssertTrue(reveal(app, ahead, swipes: 16), "no forecast for recovery")
        shoot(app, "Health — four weeks from now")
        ahead.tap()
        XCTAssertTrue(app.navigationBars["Recovery"].waitForExistence(timeout: 10), "its forecast should open Recovery")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Insights"].waitForExistence(timeout: 10), "one Back should return to Insights")
    }

    @MainActor func testThePagesBehindInsightsOpen() {
        let app = openInsights()
        let instruments = app.buttons["insights-instruments"]
        XCTAssertTrue(reveal(app, instruments, swipes: 22), "no way into the instruments")
        shoot(app, "Health — further in from Insights")

        instruments.tap()
        XCTAssertTrue(app.navigationBars["Instruments"].waitForExistence(timeout: 10))
        XCTAssertTrue(reveal(app, app.buttons["instrument-acwr"]), "no load ratio among the instruments")
        shoot(app, "Health — instruments")
        app.navigationBars.buttons.firstMatch.tap()

        let verdict = app.buttons["insights-verdict"]
        XCTAssertTrue(reveal(app, verdict), "no way into the verdict")
        verdict.tap()
        let sentence = app.descendants(matching: .any)["verdict-sentence"].firstMatch
        XCTAssertTrue(sentence.waitForExistence(timeout: 10))
        XCTAssertTrue(sentence.label.contains("Capable."), "the verdict does not open on its headline: \(sentence.label)")
        shoot(app, "Health — the verdict")
    }

    /// Steps, from Health: the day's climb, everyone on the board, how lately
    /// has gone and the year behind it. Back goes to Health, where it came from.
    @MainActor func testStepsOpensFromHealthAndTheYearBehindIt() {
        let app = openHealth()
        let steps = app.buttons["health-figure-steps"]
        XCTAssertTrue(reveal(app, steps), "no steps on the line")
        steps.tap()

        let hero = app.descendants(matching: .any)["steps-hero"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 15), "the steps page did not open")
        XCTAssertTrue(hero.label.contains("9,120 steps"), "the sentence does not say where you stand: \(hero.label)")
        let climb = app.descendants(matching: .any)["steps-climb"].firstMatch
        XCTAssertTrue(climb.waitForExistence(timeout: 10), "the day's climb did not draw")
        shoot(app, "Steps — the day")

        XCTAssertTrue(reveal(app, app.descendants(matching: .any)["steps-row-f_sam"].firstMatch), "Sam is not on the board")
        XCTAssertTrue(reveal(app, app.descendants(matching: .any)["read-week"].firstMatch), "nothing about lately")
        let year = app.buttons["steps-year"]
        XCTAssertTrue(reveal(app, year), "no way into the year")
        shoot(app, "Steps — lately, and what is ahead")

        year.tap()
        let measure = app.descendants(matching: .any)["health-measure-sentence"].firstMatch
        XCTAssertTrue(measure.waitForExistence(timeout: 10), "the year did not open")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(year.waitForExistence(timeout: 10), "Back did not come back to Steps")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Health"].waitForExistence(timeout: 10) || app.descendants(matching: .any)["health-sentence"].firstMatch.waitForExistence(timeout: 5),
                      "Back did not come back to Health")
    }
}
