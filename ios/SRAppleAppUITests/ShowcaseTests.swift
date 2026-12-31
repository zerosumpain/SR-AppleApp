import XCTest

/// Every tab, FULL — for reviewing the look, not for asserting behaviour.
///
/// The onboarding tests only ever see the app unpaired, so every screenshot they
/// attach is an empty state. These launch with `-SRDemo`, which (in a DEBUG
/// build only) pretends the phone is paired and answers every site request from
/// canned, synthetic fixtures (`Site/DemoFixtures.swift`).
///
/// The screenshots are the point. One method per screen, so a lookup that fails
/// on one screen never costs the others, and element lookups are SOFT: a missing
/// element is recorded and the shot is still taken of whatever is on screen.
final class ShowcaseTests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    // MARK: - Home

    @MainActor func testShowcaseToday() {
        // Mid-morning, whenever CI runs: the family out, the trip running.
        let app = launch(["-SRDemoClock", "10:40"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "family-orbit"), seconds: 2.5)
        attach(app, "Showcase — Home")
        byId(app, "orbit-sam").tap()
        soft(byId(app, "family-pin-sam").waitForExistence(timeout: 8), "Sam's face on Home did not open Sam's page")
        attach(app, "Showcase — Home, a face tapped")
        openTab(app, "Home")
        settle(app)

        // Home is long: every tile, a screen at a time.
        for index in 1...5 {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — Home, scrolled \(index)")
        }
    }

    /// Home at a larger text size, short of the accessibility sizes: the line
    /// still joins the house to every stop, and no name covers another.
    @MainActor func testShowcaseTodayLargeText() {
        let app = launch(["-SRDemoClock", "10:40", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "home-line"), seconds: 2.5)
        attach(app, "Showcase — Home, larger text")
        for index in 1...6 {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — Home, larger text, scrolled \(index)")
        }
    }

    /// msg family's tools: the "New" line, a poll, a mention, the quick
    /// messages over the box and the "@" suggestions. Reached from the Chat
    /// page's Family side, with the big bat phone and the quick list on it.
    @MainActor func testShowcaseMsgFamily() {
        let app = launch(["-SRDemoClock", "10:40"])
        soft(app.trayButton("Chat").waitForExistence(timeout: 20), "no Chat tab")
        app.trayButton("Chat").tap()
        attach(app, "Showcase — Chat, jkai side")
        let side = byId(app, "threads-side-family")
        settle(app, on: side)
        side.tap()
        settle(app, on: byId(app, "bat-phone-large"))
        attach(app, "Showcase — Chat, family side")
        let open = byId(app, "thread-msg-family")
        settle(app, on: open)
        open.tap()
        settle(app, on: byId(app, "family-messages-screen"), seconds: 2)
        attach(app, "Showcase — msg family")
        let poll = byId(app, "family-message-demo-msg-3")
        guard scroll(app, to: poll) else { return soft(false, "no poll in msg family") }
        attach(app, "Showcase — msg family, the poll")
        poll.tap()
        settle(app, on: byId(app, "family-thread-screen"), seconds: 2)
        attach(app, "Showcase — msg family, voting")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        settle(app, on: byId(app, "family-messages-screen"))
        let now = byId(app, "family-now")
        if now.waitForExistence(timeout: 5) {
            now.tap()
            settle(app, on: byId(app, "family-landing"), seconds: 2)
            attach(app, "Showcase — msg family, family now")
            let done = byId(app, "family-now-done")
            if done.exists { done.tap() }
            settle(app, on: byId(app, "family-messages-screen"))
        }
        let box = byId(app, "family-msg-composer")
        box.tap()
        box.typeText("Can @")
        settle(app)
        attach(app, "Showcase — msg family, @ suggestions")
    }

    /// Home in light, as CI otherwise boots it dark.
    @MainActor func testShowcaseTodayLight() {
        let app = launch(["-SRDemoClock", "10:40", "-sr.appearance", "light"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "family-orbit"), seconds: 2.5)
        attach(app, "Showcase — Home, light")
        for index in 1...2 {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — Home, light, scrolled \(index)")
        }
    }

    /// Home at an accessibility size: times go under their titles, and the
    /// line still runs through every stop.
    @MainActor func testShowcaseHomeAccessibilityText() {
        let app = launch(["-SRDemoClock", "10:40", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "home-line"), seconds: 2.5)
        attach(app, "Showcase — Home, accessibility text")
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Home, accessibility text, scrolled")
    }

    /// Home with nothing urgent: the sentence, the family and the day.
    @MainActor func testShowcaseHomeSentence() {
        let app = launch(["-SRDemoClock", "10:40", "-SRStoreShots"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "home-sentence"), seconds: 2.5)
        attach(app, "Showcase — Home, an ordinary day")
    }

    /// The other tabs are drawn as Home is: each one's top and a screen on, in
    /// light.
    @MainActor func testShowcaseLineLight() {
        walkTheLine(launch(["-SRDemoClock", "10:40", "-SRStoreShots", "-sr.appearance", "light"]), "light")
    }

    /// And at an accessibility size, where a stop's figure goes under its
    /// title and the line still runs through every stop.
    @MainActor func testShowcaseLineAccessibilityText() {
        walkTheLine(launch(["-SRDemoClock", "10:40", "-SRStoreShots", "-UIPreferredContentSizeCategoryName",
                            "UICTContentSizeCategoryAccessibilityL"]), "accessibility text")
    }

    @MainActor private func walkTheLine(_ app: XCUIApplication, _ look: String) {
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        for tab in ["Family", "Games", "Chat", "Health", "More"] {
            openTab(app, tab)
            settle(app, on: byId(app, "\(tab.lowercased())-sentence"), seconds: 2)
            attach(app, "Showcase — \(tab), \(look)")
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — \(tab), \(look), scrolled")
        }
        // And inside a conversation.
        openTab(app, "Chat")
        let training = thread(app, "demo-thread-training")
        guard scroll(app, to: training) else { return soft(false, "no training thread to open") }
        training.tap()
        settle(app, on: byId(app, "chat-composer"), seconds: 2)
        attach(app, "Showcase — Chat thread, \(look)")
        app.swipeDown()
        settle(app)
        attach(app, "Showcase — Chat thread, \(look), its top")
    }

    /// Settings → Home: what Home may bring up.
    @MainActor func testShowcaseHomeSettings() {
        let app = launch()
        guard openHomeSettings(app) else { return }
        attach(app, "Showcase — Settings, Home")
    }

    /// More → Settings → Home.
    @MainActor private func openHomeSettings(_ app: XCUIApplication) -> Bool {
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        guard app.openSettings() else { soft(false, "no way into Settings"); return false }
        let row = byId(app, "settings-home")
        guard scroll(app, to: row) else { soft(false, "no Home row in Settings"); return false }
        row.tap()
        settle(app, on: byId(app, "settings-home-colours"))
        return true
    }

    /// Colours: the sheet over Home, the looks in the other mode, a look
    /// picked, and the rows under them.
    @MainActor func testShowcaseColours() { colours("dark") }
    @MainActor func testShowcaseColoursLight() { colours("light") }

    @MainActor private func colours(_ mode: String) {
        let app = launch(["-SRDemoClock", "10:40", "-SRStoreShots", "-sr.appearance", mode])
        guard openHomeSettings(app) else { return }
        byId(app, "settings-home-colours").tap()
        settle(app, on: byId(app, "colours-preset-posters"), seconds: 2)
        attach(app, "Showcase — Colours, \(mode)")
        byId(app, "colours-mode").tap()
        settle(app)
        attach(app, "Showcase — Colours, \(mode), the other mode")
        byId(app, "colours-mode").tap()
        byId(app, "colours-preset-posters").tap()
        settle(app, seconds: 2)
        attach(app, "Showcase — Colours, \(mode), Posters picked")
        for index in 1...2 {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — Colours, \(mode), scrolled \(index)")
        }
        byId(app, "colours-done").tap()
        soft(app.openTab("Home"), "no way Home")
        settle(app, on: byId(app, "home-sentence"), seconds: 2)
        attach(app, "Showcase — Colours, \(mode), Home in Posters")
    }

    // MARK: - Looks

    /// One look: Home and a screen on, then `pages` the same way.
    @MainActor private func photograph(_ look: String, _ mode: String, pages: [String] = [], scrolls: Int = 1, extra: [String] = [], as name: String? = nil) {
        let app = launch(["-SRPalette", look, "-SRDemoClock", "10:40", "-SRStoreShots", "-sr.appearance", mode] + extra)
        let name = name ?? "\(look.prefix(1).uppercased())\(look.dropFirst())"
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "home-sentence"), seconds: 2.5)
        attach(app, "Showcase — \(name), Home, \(mode)")
        for index in 0..<scrolls {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — \(name), Home, \(mode), scrolled \(index + 1)")
        }
        for page in pages {
            openTab(app, page)
            settle(app, on: byId(app, "\(page.lowercased())-sentence"), seconds: 2)
            attach(app, "Showcase — \(name), \(page), \(mode)")
            for index in 0..<(page == "Games" ? scrolls + 1 : scrolls) {
                app.swipeUp()
                settle(app)
                attach(app, "Showcase — \(name), \(page), \(mode), scrolled \(index + 1)")
            }
        }
    }

    /// The website's front page: every main page of it, both ways.
    @MainActor func testShowcaseLookPosters() { photograph("posters", "dark", pages: ["Chat", "Health", "Family", "Games", "More"], scrolls: 2) }
    @MainActor func testShowcaseLookPostersLight() { photograph("posters", "light", pages: ["Chat", "Health", "Family", "Games", "More"], scrolls: 2) }

    /// Posters with an accessibility size of text: the posters still meet, and
    /// the line still turns where they do.
    @MainActor func testShowcaseLookPostersLargeText() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        photograph("posters", "dark", pages: ["Family", "Health"], extra: large, as: "Posters, accessibility text")
    }

    @MainActor func testShowcaseLookEmber() { for mode in ["dark", "light"] { photograph("ember", mode, pages: ["Family"]) } }
    @MainActor func testShowcaseLookAurora() { for mode in ["dark", "light"] { photograph("aurora", mode, pages: ["Health"]) } }
    @MainActor func testShowcaseLookSignal() { for mode in ["dark", "light"] { photograph("signal", mode, pages: ["Chat", "Games"]) } }

    /// Daylight at dusk, then Home at the other three parts of the day.
    @MainActor func testShowcaseLookDaylight() { for mode in ["dark", "light"] { photograph("daylight", mode, pages: ["Family", "Games", "Chat"]) } }
    @MainActor func testShowcaseLookDaylightHours() {
        for phase in ["morning", "midday", "night"] {
            for mode in ["dark", "light"] { photograph("daylight", mode, scrolls: 0, extra: ["-SRPhase", phase], as: "Daylight, \(phase)") }
        }
    }

    /// What a main page opens stands on the look's own plain page: a thread,
    /// Settings, and the widgets in its fixed colours.
    @MainActor func testShowcaseLookPushed() {
        for look in ["posters", "daylight", "signal"] {
            let app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", "dark"])
            openTab(app, "Chat")
            let first = thread(app, "demo-thread-training")
            if scroll(app, to: first) {
                first.tap()
                settle(app, seconds: 2)
                attach(app, "Showcase — \(look), a thread")
                openTab(app, "Home")
            } else {
                soft(false, "no thread to open")
            }
            guard app.openSettings() else { soft(false, "no way into Settings"); continue }
            settle(app, seconds: 2)
            attach(app, "Showcase — \(look), Settings")
            let widgets = byId(app, "settings-widget-previews")
            guard scroll(app, to: widgets) else { soft(false, "no widget previews row"); continue }
            widgets.tap()
            settle(app, on: byId(app, "widget-gallery"), seconds: 2)
            attach(app, "Showcase — \(look), widgets")
        }
    }

    /// A member has the looks too, on the pages a member has.
    @MainActor func testShowcaseLookMember() {
        photograph("posters", "light", pages: ["Family"], extra: ["-SRDemoMember"], as: "A member in Posters")
        photograph("daylight", "dark", pages: ["Family"], extra: ["-SRDemoMember"], as: "A member in Daylight")
    }

    /// Four of the fourteen palettes there were before: one light to a page,
    /// and marks that can be read on it.
    @MainActor func testShowcaseLookPalettes() {
        for palette in ["prism", "meadow"] { for mode in ["dark", "light"] { photograph(palette, mode) } }
        for palette in ["candy", "graphite"] { photograph(palette, "dark") }
    }

    /// A button filled with Signal's lime and with Posters' apricot: the words
    /// on it are the page's dark, not white.
    @MainActor func testShowcaseLookButtons() {
        for look in ["signal", "posters"] {
            let app = launch(["-SRPalette", look, "-sr.appearance", "dark"])
            openTab(app, "Games")
            let tapDuel = byId(app, "games-new")
            guard scroll(app, to: tapDuel) else { soft(false, "no Tap Duel on a shelf"); continue }
            tapDuel.tap()
            settle(app, seconds: 2)
            attach(app, "Showcase — \(look), a new game")
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — \(look), a new game, scrolled")
        }
    }

    /// A member's Home: their own sentence, the family and the day.
    @MainActor func testShowcaseTodayMember() {
        let app = launch(["-SRDemoMember", "-SRDemoClock", "10:40"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "home-line"), seconds: 2.5)
        attach(app, "Showcase — a member's Home")
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — a member's Home, scrolled")
    }

    /// Daydream: the page its door in More opens.
    @MainActor func testShowcaseTodayNoticed() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "Daydream")
        settle(app, on: byId(app, "daydream-screen"))
        // The SECOND note's actions: scrolled to those, two whole cards are up.
        let last = app.buttons.matching(identifier: "noticed-useful").element(boundBy: 1)
        soft(scroll(app, to: last), "no notes on the Daydream page")
        settle(app)
        attach(app, "Showcase — Daydream")
    }

    // MARK: - More

    /// The hub (⊞ on every page), with the Wildmind card.
    @MainActor func testShowcaseMore() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "More")
        settle(app, on: byId(app, "more-screen"))
        soft(byId(app, "more-wildmind").exists, "no Wildmind card in More")
        attach(app, "Showcase — More")
    }

    /// Drive's Connections: the graph is the page, and what it finds is in the
    /// drawer. At rest, a name pressed, the drawer half and all the way up, and
    /// a search.
    /// Research, on the app's line: the front page, one run from its answer to
    /// what is not settled, asking, and every page behind them.
    @MainActor func testShowcaseResearch() { research([], "dark") }
    @MainActor func testShowcaseResearchLight() { research(["-sr.appearance", "light"], "light") }
    @MainActor func testShowcaseResearchPosters() { research(["-SRPalette", "posters", "-sr.appearance", "dark"], "posters dark") }
    @MainActor func testShowcaseResearchPostersLight() { research(["-SRPalette", "posters", "-sr.appearance", "light"], "posters light") }
    @MainActor func testShowcaseResearchLargeText() {
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        guard researchFront(app) else { return }
        attach(app, "Showcase — Research, large text")
        byId(app, "research-lead").tap()
        settle(app, on: byId(app, "research-answer"), seconds: 2)
        attach(app, "Showcase — Research, large text, a run")
    }

    @MainActor private func researchFront(_ app: XCUIApplication) -> Bool {
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        app.open(URL(string: "sr://research")!)
        settle(app, on: byId(app, "research-sentence"), seconds: 2)
        soft(byId(app, "research-lead").exists, "Research did not open")
        return byId(app, "research-lead").exists
    }

    @MainActor private func research(_ extra: [String], _ look: String) {
        let app = launch(extra)
        guard researchFront(app) else { return }
        let named = { (page: String) in "Showcase — Research, \(look), \(page)" }
        let back = { app.navigationBars.buttons.element(boundBy: 0).tap(); self.settle(app) }
        attach(app, named("front page"))
        app.swipeUp()
        settle(app)
        attach(app, named("front page, down"))
        app.swipeDown()
        app.swipeDown()
        settle(app)

        byId(app, "research-ask").tap()
        settle(app, on: byId(app, "research-question"), seconds: 2)
        byId(app, "research-question").typeText("What is the harbour plan?")
        attach(app, named("asking"))
        let standing = byId(app, "research-way-standing")
        if scroll(app, to: standing) {
            standing.tap()
            app.swipeUp()
            settle(app)
            attach(app, named("asking, to keep looking"))
        }
        app.buttons["Cancel"].firstMatch.tap()
        settle(app)

        byId(app, "research-lead").tap()
        settle(app, on: byId(app, "research-answer"), seconds: 2)
        attach(app, named("a run"))
        for index in 1...3 {
            app.swipeUp()
            settle(app)
            attach(app, named("a run, down \(index)"))
        }
        for _ in 1...4 { app.swipeDown() }
        for (door, page) in [("research-part-0", "research-reading"), ("research-findings", "research-findings-list"),
                             ("research-sources", "research-sources-list"), ("research-connections", "research-connections-list")] {
            guard scroll(app, to: byId(app, door)) else { soft(false, "no \(door)"); continue }
            byId(app, door).tap()
            settle(app, seconds: 2)
            if page == "research-connections-list" {
                attach(app, named("tied to, drawn"))
                app.buttons["List"].firstMatch.tap()
                settle(app)
            }
            soft(byId(app, page).exists, "\(door) did not open")
            attach(app, named(page))
            if page == "research-sources-list", byId(app, "research-source-demo-source").exists {
                byId(app, "research-source-demo-source").tap()
                settle(app, seconds: 2)
                attach(app, named("a source"))
                back()
            }
            back()
        }
        back()

        byId(app, "research-check").tap()
        settle(app, on: byId(app, "research-claim"), seconds: 2)
        attach(app, named("checks"))
        back()
        for (door, page) in [("research-things-door", "things made"), ("research-studio-door", "Studio")] {
            guard scroll(app, to: byId(app, door)) else { soft(false, "no \(door)"); continue }
            byId(app, door).tap()
            settle(app, seconds: 2)
            attach(app, named(page))
            if door == "research-things-door" {
                for (thing, name) in [("demo-report", "a report"), ("demo-audio", "to listen to")] {
                    let stop = byId(app, "research-thing-\(thing)")
                    guard stop.exists else { soft(false, "no \(thing)"); continue }
                    stop.tap()
                    settle(app, seconds: 2)
                    attach(app, named(name))
                    back()
                }
                if byId(app, "research-make-door").exists {
                    byId(app, "research-make-door").tap()
                    settle(app, seconds: 2)
                    attach(app, named("making something"))
                    back()
                }
            }
            back()
        }
    }

    @MainActor func testShowcaseDriveConnections() { driveConnections([]) }
    @MainActor func testShowcaseDriveConnectionsLight() { driveConnections(["-sr.appearance", "light"]) }

    @MainActor private func driveConnections(_ extra: [String]) {
        let look = extra.isEmpty ? "" : ", light"
        let app = launch(["-SRDemoDrive"] + extra)
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "More")
        let drive = byId(app, "more-drive")
        guard scroll(app, to: drive) else { return soft(false, "no Drive in More") }
        drive.tap()
        settle(app, on: byId(app, "drive-drawer-grabber"), seconds: 2.5)
        attach(app, "Showcase — Drive connections\(look)")
        let sam = app.buttons["Sam Rivers"].firstMatch
        if sam.waitForExistence(timeout: 5) { sam.tap() } else { soft(false, "no Sam Rivers on the graph") }
        settle(app, seconds: 2)
        attach(app, "Showcase — Drive connections, a name picked\(look)")
        let grabber = byId(app, "drive-drawer-grabber")
        grabber.tap()
        settle(app, seconds: 1.5)
        attach(app, "Showcase — Drive connections, the drawer half up\(look)")
        grabber.tap()
        settle(app, seconds: 1.5)
        attach(app, "Showcase — Drive connections, the drawer up\(look)")
        for (title, name) in [("Your Lisbon flights", "an email"), ("Parents' evening", "an event"), ("Whitby with Sam and Ada", "photos")] {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            guard row.waitForExistence(timeout: 5) else { soft(false, "no row for \(name)"); continue }
            row.tap()
            settle(app, on: byId(app, "drive-thing"), seconds: 2)
            attach(app, "Showcase — Drive connections, \(name) opened\(look)")
            app.navigationBars.buttons.firstMatch.tap()
            settle(app, on: byId(app, "drive-drawer-grabber"), seconds: 1)
        }
        grabber.tap()
        settle(app)
        let box = byId(app, "drive-search")
        box.tap()
        box.typeText("lisbon")
        settle(app, seconds: 2)
        attach(app, "Showcase — Drive connections, typing\(look)")
        box.typeText("\n")
        settle(app, seconds: 2)
        attach(app, "Showcase — Drive connections, a search\(look)")
        grabber.tap()
        grabber.tap()
        settle(app, seconds: 2)
        attach(app, "Showcase — Drive connections, a search on the graph\(look)")
    }

    /// The search of everything, from Home's Search button: a box, what it
    /// finds, the filters behind their icon, a name picked, the graph under it.
    @MainActor func testShowcaseSiteSearch() { siteSearch([]) }
    @MainActor func testShowcaseSiteSearchLight() { siteSearch(["-sr.appearance", "light"]) }

    @MainActor private func siteSearch(_ extra: [String]) {
        let look = extra.isEmpty ? "" : ", light"
        let app = launch(["-SRDemoDrive"] + extra)
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, seconds: 2)
        attach(app, "Showcase — Search, on Home\(look)")
        let button = byId(app, "open-search")
        guard button.waitForExistence(timeout: 5) else { return soft(false, "no Search on Home") }
        button.tap()
        let box = byId(app, "drive-search")
        soft(box.waitForExistence(timeout: 10), "no search box")
        settle(app, seconds: 2)
        attach(app, "Showcase — Search, opened\(look)")
        soft(app.keyboards.firstMatch.exists, "the keyboard did not come up by itself")
        if !app.keyboards.firstMatch.exists { box.tap() }
        box.typeText("lisbon")
        settle(app, seconds: 3)
        attach(app, "Showcase — Search, typing\(look)")
        box.typeText("\n")
        settle(app, seconds: 2)
        attach(app, "Showcase — Search, found\(look)")
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Search, the end of what was found\(look)")
        app.swipeDown()
        settle(app)
        soft(!app.buttons["Email: Your Lisbon flights"].exists, "the graph under the drawer is still read out")
        // The row in the list: the one on the graph has no line about it.
        let flights = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Four seats")).firstMatch
        if flights.waitForExistence(timeout: 5) {
            flights.tap()
            soft(byId(app, "drive-thing").waitForExistence(timeout: 5), "the email did not open")
            app.navigationBars.buttons.firstMatch.tap()
            settle(app, on: byId(app, "drive-drawer-grabber"), seconds: 1)
        } else { soft(false, "no flights found") }
        let icon = byId(app, "search-filters")
        soft(!byId(app, "search-filter-panel").exists, "the filters are out before they are asked for")
        icon.tap()
        soft(byId(app, "search-filter-panel").waitForExistence(timeout: 5), "the filters did not come out")
        app.buttons["Emails 1"].tap()
        let from = app.switches["search-day-from"].firstMatch
        // On the switch itself: the middle of it is the gap after its word.
        from.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        settle(app, seconds: 2)
        soft((from.value as? String) == "1", "the first day did not switch on")
        attach(app, "Showcase — Search, the filters\(look)")
        app.buttons["Clear the filters"].tap()
        icon.tap()
        settle(app)
        let lisbon = byId(app, "search-name-lisbon")
        if lisbon.waitForExistence(timeout: 5) { lisbon.tap() } else { soft(false, "no Lisbon among the names") }
        settle(app, seconds: 2)
        attach(app, "Showcase — Search, a name picked\(look)")
        byId(app, "drive-drawer-grabber").tap()
        settle(app, seconds: 2)
        attach(app, "Showcase — Search, the graph\(look)")
    }

    /// Wildmind from More: the two of them, what they have left and the ways
    /// further in; then the map, and a person's pinned card on it.
    @MainActor func testShowcaseWildmind() {
        let app = launch()
        guard openWildmind(app) else { return }
        soft(byId(app, "wildmind-sentence").waitForExistence(timeout: 10), "no sentence on the Wildmind page")
        settle(app, seconds: 2)
        attach(app, "Showcase — Wildmind")

        let link = byId(app, "wildmind-open-map")
        guard scroll(app, to: link) else { return soft(false, "no way to the map on the Wildmind page") }
        settle(app)
        attach(app, "Showcase — Wildmind, further in")
        link.tap()
        settle(app, on: byId(app, "wildmind-map"), seconds: 3)
        attach(app, "Showcase — Wildmind map")

        let jkai = byId(app, "wildmind-person-main")
        guard scroll(app, to: jkai) else { return soft(false, "no JKai on the map") }
        jkai.tap()
        let card = byId(app, "wildmind-person-card")
        soft(card.waitForExistence(timeout: 5), "tapping JKai pinned no card")
        if card.exists && !card.isHittable { app.swipeUp() }
        settle(app)
        attach(app, "Showcase — Wildmind map, JKai")
    }

    /// Stats, a part at a time from the strip that jumps to each.
    @MainActor func testShowcaseWildmindStats() {
        let app = launch()
        guard openWildmind(app) else { return }
        let link = byId(app, "wildmind-open-stats")
        guard scroll(app, to: link) else { return soft(false, "no Stats link on the Wildmind page") }
        link.tap()
        settle(app, on: byId(app, "wildmind-stats-sentence"), seconds: 2)
        attach(app, "Showcase — Wildmind stats")
        for part in ["now", "stores", "today", "trends", "totals", "lives"] {
            guard jump(app, to: part) else { continue }
            attach(app, "Showcase — Wildmind stats, \(part)")
        }
        // Another trend, over the whole life.
        guard jump(app, to: "trends") else { return }
        let whole = app.segmentedControls.buttons["This whole life"]
        if whole.waitForExistence(timeout: 5) { whole.tap() } else { soft(false, "no whole life on Trends") }
        let food = byId(app, "wildmind-trend-food")
        if scroll(app, to: food, swipes: 3) { food.tap() } else { soft(false, "no food trend") }
        settle(app)
        attach(app, "Showcase — Wildmind stats, one trend over the whole life")
    }

    /// One part of Stats, from its strip.
    @MainActor private func jump(_ app: XCUIApplication, to part: String) -> Bool {
        let chip = byId(app, "wildmind-stats-strip-\(part)")
        let strip = byId(app, "wildmind-stats-strip")
        // The strip runs off the side of the page. By where the chip is: asking
        // whether one halfway off can be tapped fails the whole test.
        func here() -> Bool {
            guard chip.exists else { return false }
            let frame = chip.frame
            return !frame.isEmpty && app.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
        if chip.exists, !here(), strip.exists { strip.swipeLeft() }
        if chip.exists, !here(), strip.exists { strip.swipeRight() }
        guard here() else {
            soft(false, "no \(part) on the Stats strip")
            return false
        }
        chip.tap()
        settle(app)
        return true
    }

    /// Talk, from "Whisper to JKai": the thread with the composer up, then a
    /// whisper sent and heard — the demo valley hears it after two seconds,
    /// and JKai's answering thought turns up linked under it.
    @MainActor func testShowcaseWildmindTalk() {
        let app = launch()
        guard openWildmind(app) else { return }
        let whisper = byId(app, "wildmind-whisper")
        guard scroll(app, to: whisper) else { return soft(false, "no Whisper to JKai button on the Wildmind page") }
        whisper.tap()
        settle(app, on: byId(app, "wildmind-talk-screen"), seconds: 2)
        let field = byId(app, "wildmind-whisper-field")
        soft(field.waitForExistence(timeout: 10), "no whisper composer")
        attach(app, "Showcase — Wildmind talk, composing")

        guard field.exists else { return }
        field.tap()
        field.typeText("Wren could weave a lid for the basket.")
        let send = byId(app, "wildmind-whisper-send")
        soft(send.waitForExistence(timeout: 5) && send.isEnabled, "the whisper send button stayed off")
        if send.exists { send.tap() }
        // The demo's answer to a first whisper; it shows once JKai heard it.
        let answer = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "That voice again")).firstMatch
        soft(answer.waitForExistence(timeout: 25), "the sent whisper was never heard")
        settle(app, seconds: 2)
        attach(app, "Showcase — Wildmind talk, whisper heard")

        // The thoughts alone, one opened to its goal and mood.
        let thoughts = byId(app, "wildmind-talk-kind-thought")
        if thoughts.waitForExistence(timeout: 5) {
            thoughts.tap()
            settle(app, seconds: 2)
            let thought = app.descendants(matching: .any).matching(identifier: "wildmind-talk-thought").firstMatch
            if thought.waitForExistence(timeout: 10) { thought.tap() }
            settle(app)
            attach(app, "Showcase — Wildmind talk, thoughts")
        } else {
            soft(false, "no Thought filter on Talk")
        }
    }

    /// Chronicle: JKai's "Now" and timeline, then Wren's diary.
    @MainActor func testShowcaseWildmindChronicle() {
        let app = launch()
        guard openWildmind(app) else { return }
        let link = byId(app, "wildmind-open-chronicle")
        guard scroll(app, to: link) else { return soft(false, "no Chronicle link on the Wildmind page") }
        link.tap()
        settle(app, on: byId(app, "wildmind-chronicle-now"), seconds: 2)
        attach(app, "Showcase — Wildmind chronicle, JKai")

        let timeline = byId(app, "wildmind-chronicle-timeline")
        soft(scroll(app, to: timeline), "no timeline in the chronicle")
        settle(app)
        attach(app, "Showcase — Wildmind chronicle, timeline")

        app.swipeDown()
        app.swipeDown()
        let wren = app.segmentedControls.buttons["Wren"]
        if wren.waitForExistence(timeout: 5) {
            wren.tap()
            settle(app, on: byId(app, "wildmind-chronicle-now"), seconds: 2)
            let diary = byId(app, "wildmind-chronicle-diary")
            soft(scroll(app, to: diary), "no diary in Wren's chronicle")
            settle(app)
            attach(app, "Showcase — Wildmind chronicle, Wren's diary")
        } else {
            soft(false, "no Wren segment on the chronicle")
        }
    }

    /// Inventions: the newest, the problems with what answers each, the refused
    /// ideas, one problem whole, and a search.
    @MainActor func testShowcaseWildmindInventions() {
        let app = launch()
        guard openWildmind(app) else { return }
        let link = byId(app, "wildmind-open-inventions")
        guard scroll(app, to: link) else { return soft(false, "no Inventions link on the Wildmind page") }
        link.tap()
        settle(app, on: byId(app, "wildmind-newest"), seconds: 3)
        attach(app, "Showcase — Wildmind inventions")
        for screen in 2...4 {
            pageDown(app)
            attach(app, "Showcase — Wildmind inventions, \(screen)")
        }
        let refused = byId(app, "wildmind-inventions-refused")
        soft(scroll(app, to: refused), "no refused ideas on Inventions")
        settle(app)
        attach(app, "Showcase — Wildmind inventions, refused ideas")

        let cooking = byId(app, "wildmind-needs-cooking")
        let strip = byId(app, "wildmind-needs")
        if cooking.exists, !cooking.isHittable { strip.swipeLeft() }
        if cooking.exists, cooking.isHittable {
            cooking.tap()
            settle(app)
            attach(app, "Showcase — Wildmind inventions, one problem")
        } else {
            soft(false, "no Cooking on the strip of problems")
        }

        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        if field.waitForExistence(timeout: 5) {
            field.tap()
            field.typeText("clay")
            settle(app)
            attach(app, "Showcase — Wildmind inventions, a search")
        } else {
            soft(false, "no search on Inventions")
        }
    }

    /// One invention explained, top to bottom, opened by the link its alert
    /// carries; then the hook it is made from.
    @MainActor func testShowcaseWildmindInvention() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        open(app, "invention?id=many_hook_set_line")
        settle(app, on: byId(app, "wildmind-invention-sentence"), seconds: 3)
        attach(app, "Showcase — Wildmind invention")
        for screen in 2...6 {
            pageDown(app)
            attach(app, "Showcase — Wildmind invention, \(screen)")
        }
        let hook = byId(app, "wildmind-relative-bone_hook_hand_line")
        guard scroll(app, to: hook) else { return soft(false, "nothing it came from to open") }
        hook.tap()
        settle(app, seconds: 3)
        attach(app, "Showcase — Wildmind invention, what it came from")
    }

    /// The same four pages in the light, and at a size the words need room for.
    @MainActor func testShowcaseWildmindLight() {
        fourPages(launch(["-sr.appearance", "light"]), "light")
    }

    @MainActor func testShowcaseWildmindLargeText() {
        fourPages(launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]), "large text")
    }

    @MainActor private func fourPages(_ app: XCUIApplication, _ look: String) {
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        for (name, path, landmark, screens) in [
            ("page", "", "wildmind-sentence", 2), ("stats", "stats", "wildmind-stats-sentence", 5),
            ("inventions", "inventions", "wildmind-inventions-sentence", 2),
            ("invention", "invention?id=many_hook_set_line", "wildmind-invention-sentence", 5),
        ] {
            open(app, path)
            settle(app, on: byId(app, landmark), seconds: 3)
            attach(app, "Showcase — Wildmind \(look), \(name)")
            guard screens > 1 else { continue }
            for screen in 2...screens {
                pageDown(app)
                attach(app, "Showcase — Wildmind \(look), \(name) \(screen)")
            }
        }
    }

    /// The other valleys the demo can be: JKai just gone, the next life two
    /// days old, and one from before Stats, where every page still has
    /// something on it.
    @MainActor func testShowcaseWildmindOtherDays() {
        for scene in ["died", "next", "older"] {
            let app = launch(["-SRDemoWildmind", scene])
            soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
            open(app, "")
            settle(app, on: byId(app, "wildmind-sentence"), seconds: 3)
            attach(app, "Showcase — Wildmind \(scene)")
            open(app, "stats")
            settle(app, on: byId(app, "wildmind-stats-sentence"), seconds: 3)
            attach(app, "Showcase — Wildmind \(scene), stats")
            open(app, "inventions")
            settle(app, seconds: 3)
            attach(app, "Showcase — Wildmind \(scene), inventions")
            guard scene == "older" else { continue }
            open(app, "invention?id=reed_basket")
            settle(app, on: byId(app, "wildmind-invention-sentence"), seconds: 3)
            attach(app, "Showcase — Wildmind \(scene), invention")
        }
    }

    /// A page of Wildmind's by its link, as a tapped alert opens it.
    @MainActor private func open(_ app: XCUIApplication, _ path: String) {
        app.open(URL(string: "sr://wildmind/\(path)")!)
    }

    /// Two thirds of a screen further down, and stopped: a flick runs on past
    /// what the next picture should start with.
    @MainActor private func pageDown(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.80))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.16))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.25)
        settle(app, seconds: 1)
    }

    // MARK: - Family

    /// The Orbit on Home, then the tab it opens: the Orbit, the map, and
    /// the places on its line.
    @MainActor func testShowcaseFamily() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let mini = byId(app, "today-family")
        soft(mini.waitForExistence(timeout: 15), "no family tile on Home")
        settle(app, seconds: 3)
        attach(app, "Showcase — Home, family Orbit")

        if mini.exists && mini.isHittable {
            mini.tap()
        } else {
            openTab(app, "Family")
        }
        settle(app, on: byId(app, "family-people"), seconds: 3)
        // The travel desk forecast: the next moves under everyone, Kit's quiet phone above.
        soft(byId(app, "family-people").exists, "no people on Family")
        soft(byId(app, "family-place-home").exists, "nobody grouped at Home")
        soft(byId(app, "family-watch").exists, "no 'what looks off' card")
        soft(byId(app, "family-upcoming").exists, "no 'Coming up' card on the owner's Family tab")
        attach(app, "Showcase — Family, Orbit")
        soft(app.selectFamilyTop("Map"), "no Map switch on Family")
        settle(app, on: byId(app, "family-map"), seconds: 3)
        soft(byId(app, "family-pin-robin").waitForExistence(timeout: 5), "nobody drawn on the family map")
        attach(app, "Showcase — Family, map")
        let expand = byId(app, "family-map-expand")
        if expand.exists {
            expand.tap()
            let collapse = byId(app, "family-map-collapse")
            let full = collapse.waitForExistence(timeout: 5)
            soft(full, "the map did not go full screen")
            settle(app, seconds: 2)
            soft(byId(app, "family-pin-robin").waitForExistence(timeout: 5), "nobody drawn on the full-screen map")
            attach(app, "Showcase — Family, map full screen")
            // Left open it is over everything the next tests want.
            if full { collapse.tap() }
        } else {
            soft(false, "no expand button on the map")
        }
        // Dragged away, then the Orbit and back: a new map, on the family. It
        // opened on the whole of America, every pin in one spot or off it.
        byId(app, "family-map").swipeLeft()
        soft(app.selectFamilyTop("Orbit"), "no Orbit switch on Family")
        app.selectFamilyTop("Map")
        settle(app, on: byId(app, "family-pin-robin"), seconds: 2)
        let robin = byId(app, "family-pin-robin"), kit = byId(app, "family-pin-kit")
        soft(robin.exists && kit.exists && robin.frame.midY - kit.frame.midY > 60, "the map did not come back to the family")
        attach(app, "Showcase — Family, map after a drag")
        app.selectFamilyTop("Orbit")
        let day = byId(app, "family-day")
        if scroll(app, to: day) {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — Family, everyone's day")
            day.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).tap()
            attach(app, "Showcase — Family, everyone's day under a finger")
            app.swipeDown(); app.swipeDown()
        } else {
            soft(false, "no day chart on Family")
        }

        // A pile opens its people below at a tap — for three seconds — and
        // then Sam's card is a link. No settling in between: it folds.
        if !byId(app, "family-person-sam").exists {
            let pile = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "family-pile-", "Sam")).firstMatch
            if pile.exists {
                pile.tap()
                soft(byId(app, "family-person-sam").waitForExistence(timeout: 2), "the pile did not open below")
                attach(app, "Showcase — Family, a pile opened below")
            }
        }
        let sam = byId(app, "family-person-sam")
        guard scroll(app, to: sam) else { return soft(false, "no Sam on Family") }
        sam.tap()
        settle(app, seconds: 3)
        soft(byId(app, "family-person-next").waitForExistence(timeout: 5), "no next move on Sam's page")
        soft(byId(app, "family-pin-sam").waitForExistence(timeout: 5), "Sam is not drawn on Sam's map")
        attach(app, "Showcase — Family, one person")

        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Family, scrolled")
    }

    /// An evening in: four people in one place are one stop, their faces a
    /// third over one another. A tap opens them below it, and left alone they
    /// fold away again.
    @MainActor func testShowcaseFamilyTogether() {
        let app = launch(["-SRDemoTogether", "-SRStoreShots"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        settle(app, on: byId(app, "today-family"), seconds: 3)
        attach(app, "Showcase — Home, everyone in")
        openTab(app, "Family")
        settle(app, on: byId(app, "family-people"), seconds: 3)
        attach(app, "Showcase — Family, everyone in")
        let home = byId(app, "family-pile-home")
        guard scroll(app, to: home) else { return soft(false, "four people at home are not one stop") }
        // Clear of the tray, with room for the people to open below.
        app.swipeUp()
        home.tap()
        soft(byId(app, "family-person-sam").waitForExistence(timeout: 2), "the people at home did not open below")
        attach(app, "Showcase — Family, everyone in, opened")
        soft(byId(app, "family-person-sam").waitForNonExistence(timeout: 12), "left alone, the choice did not fold away")
    }

    /// Coming up's journeys can be overruled — dismissed, then put back —
    /// and the alarm is raised by holding, then stood down.
    @MainActor func testShowcaseFamilyJourneysAndAlarm() {
        let app = launch()
        openTab(app, "Family")
        let swim = byId(app, "family-upcoming-demo-swim")
        guard scroll(app, to: swim) else {
            soft(false, "no Swimming row in Coming up")
            return
        }
        attach(app, "Showcase — Family, Coming up countdown")
        swim.tap()
        let dismiss = app.buttons["Not going — dismiss this journey"]
        soft(dismiss.waitForExistence(timeout: 5), "no dismiss choice on a journey")
        attach(app, "Showcase — Family, journey choices")
        if dismiss.exists { dismiss.tap() }
        let restore = byId(app, "family-upcoming-restore")
        soft(restore.waitForExistence(timeout: 5), "a dismissed journey should offer to be put back")
        attach(app, "Showcase — Family, journey dismissed")
        if restore.exists { restore.tap() }
        soft(byId(app, "family-upcoming-demo-swim").waitForExistence(timeout: 5), "put back, the journey should return")

        let alarm = byId(app, "family-alarm")
        soft(alarm.waitForExistence(timeout: 5), "no alarm button on the Family tab")
        guard alarm.exists else { return }
        alarm.tap()
        let hold = byId(app, "family-alarm-hold")
        soft(hold.waitForExistence(timeout: 5), "no hold-to-raise button")
        soft(byId(app, "family-alarm-test").exists, "no way to hear the siren on this phone")
        attach(app, "Showcase — Family, raise the alarm")
        if hold.exists { hold.press(forDuration: 2.6) }
        let standDown = byId(app, "family-alarm-stand-down")
        soft(standDown.waitForExistence(timeout: 10), "raising the alarm should offer to stand it down")
        attach(app, "Showcase — Family, alarm raised")
        if standDown.exists { standDown.tap() }
    }

    // MARK: - Family steps and tasks

    /// The step board, from its door in More.
    @MainActor func testShowcaseFamilySteps() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "Steps")
        settle(app, on: byId(app, "steps-hero"), seconds: 2)
        walk(app, "Steps", screens: 5)
    }

    /// The same page in the looks that treat it most differently.
    @MainActor func testShowcaseFamilyStepsLooks() {
        for (look, mode) in [("posters", "dark"), ("signal", "light")] {
            let app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", mode])
            openTab(app, "Steps")
            settle(app, on: byId(app, "steps-hero"), seconds: 2)
            walk(app, "Steps, \(look), \(mode)", screens: 5)
        }
    }

    /// Landgrab under the step board: the family's ground all time (the
    /// default view), then this week's ground by person, then the map of what
    /// changed hands — the whole week, one outing selected (its hexes lit, its
    /// trace drawn), a quiet week from the picker — and the family map, with
    /// the newest ground lit up.
    @MainActor func testShowcaseFamilyLandgrab() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "Steps")
        settle(app, on: byId(app, "steps-hero"), seconds: 2)
        let section = byId(app, "landgrab-section")
        soft(scroll(app, to: section), "no Landgrab section under the step board")
        // A previous run may have left the game chosen; the family first.
        let familySwitch = app.segmentedControls.buttons["Family"]
        if familySwitch.exists { familySwitch.tap() }
        if byId(app, "landgrab-family-total").waitForExistence(timeout: 5) {
            _ = scroll(app, to: byId(app, "landgrab-see-map"))
            soft(byId(app, "landgrab-part-f_sam").exists, "no family part for Sam")
            attach(app, "Showcase — Steps, Landgrab the family")
        } else {
            soft(false, "no family view in Landgrab")
        }
        // The game for the rest: this week, by person.
        let weekSwitch = app.segmentedControls.buttons["This week"]
        if weekSwitch.waitForExistence(timeout: 5) {
            weekSwitch.tap()
            settle(app)
        } else {
            soft(false, "no This week switch")
        }
        // Bring the whole board above the tab bar: its last row is the link.
        let open = byId(app, "landgrab-see-changes")
        let reached = scroll(app, to: open)
        soft(byId(app, "landgrab-row-f_sam").exists, "no Landgrab row for Sam")
        soft(byId(app, "landgrab-last-week").exists, "no last-week line")
        attach(app, "Showcase — Steps, Landgrab this week")

        guard reached else { return soft(false, "no 'See what changed' row") }
        open.tap()
        settle(app, on: byId(app, "landgrab-map"), seconds: 3)
        attach(app, "Showcase — Landgrab map, the week")

        let run = byId(app, "landgrab-change-workout:demo-sam-run")
        for _ in 0..<4 where !(run.exists && run.isHittable) { pastTheMap(app) }
        if run.exists, run.isHittable {
            // The page takes itself back up to the map.
            run.tap()
            settle(app, on: byId(app, "landgrab-show-all"), seconds: 2)
            attach(app, "Showcase — Landgrab map, Sam's run selected")
            let all = byId(app, "landgrab-show-all")
            if all.exists { all.tap() }
        } else {
            soft(false, "no change row for Sam's run")
        }

        pastTheMap(app)
        settle(app)
        attach(app, "Showcase — Landgrab map, what changed")

        app.swipeDown()
        settle(app)
        // The third week back is the demo's quiet one.
        let quiet = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "landgrab-week-picker-", "Week of"))
            .element(boundBy: 0)
        if quiet.waitForExistence(timeout: 5), quiet.isHittable {
            quiet.tap()
            settle(app, on: byId(app, "landgrab-quiet"), seconds: 2)
            attach(app, "Showcase — Landgrab map, a quiet week")
        } else {
            soft(false, "no earlier week to choose")
        }

        // The same map, switched to the family: everything explored, solid,
        // opened on the demo's trip with today's ground lit up.
        let familyMap = app.segmentedControls.buttons["Family"]
        if familyMap.waitForExistence(timeout: 5) {
            familyMap.tap()
            settle(app, on: byId(app, "landgrab-family-map"), seconds: 3)
            attach(app, "Showcase — Landgrab map, the family")
            pastTheMap(app)
            settle(app)
            attach(app, "Showcase — Landgrab map, everyone's part and the places")
        } else {
            soft(false, "no Family switch on the map")
        }
    }

    /// Up the page from near its foot: a swipe from the middle of the screen
    /// lands on the map, and moves that.
    @MainActor private func pastTheMap(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.84))
            .press(forDuration: 0.03, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34)))
    }

    /// The task list: Open (waiting for a parent, to do), Completed, Owed,
    /// and the add sheet with a reward.
    @MainActor func testShowcaseFamilyTasks() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "Tasks")
        settle(app, on: byId(app, "task-row-t_dishes"), seconds: 2)
        attach(app, "Showcase — Tasks")

        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Tasks, scrolled")
        app.swipeDown()

        let completed = app.segmentedControls.buttons["Completed"]
        if completed.waitForExistence(timeout: 5) {
            completed.tap()
            settle(app, on: byId(app, "task-row-t_hoover"))
            attach(app, "Showcase — Tasks, completed")
        } else {
            soft(false, "no Completed segment")
        }

        let owed = app.segmentedControls.buttons["Owed"]
        if owed.waitForExistence(timeout: 5) {
            owed.tap()
            settle(app, on: byId(app, "tasks-owed-total"))
            attach(app, "Showcase — Tasks, owed")
        } else {
            soft(false, "no Owed segment")
        }

        let add = byId(app, "tasks-add")
        guard add.waitForExistence(timeout: 5) else { return soft(false, "no add button") }
        add.tap()
        let title = byId(app, "task-title")
        settle(app, on: title)
        if title.exists {
            title.tap()
            title.typeText("Take the recycling out")
        }
        let reward = app.switches["task-reward"].firstMatch
        if reward.waitForExistence(timeout: 5) {
            // The switch itself, not the middle of the row.
            reward.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        } else {
            soft(false, "no reward switch")
        }
        let pounds = byId(app, "task-pounds")
        if pounds.waitForExistence(timeout: 5) {
            pounds.tap()
            pounds.typeText("2.50")
        }
        settle(app)
        attach(app, "Showcase — Tasks, new task")
    }

    /// The Home Screen widgets, drawn in the app (Settings → Today → Widget
    /// previews, demo only): a UI test cannot reach the Home Screen.
    @MainActor func testShowcaseFamilyWidgets() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        guard app.openSettings() else { return soft(false, "no way into Settings") }
        let link = byId(app, "settings-widget-previews")
        guard scroll(app, to: link) else { return soft(false, "no widget previews row") }
        link.tap()
        settle(app, on: byId(app, "widget-gallery"), seconds: 2)
        attach(app, "Showcase — Widgets")
    }

    // MARK: - Chat

    @MainActor func testShowcaseChatList() {
        let app = launch()
        openTab(app, "Chat")
        settle(app, on: byId(app, "chat-sentence"), seconds: 2)
        attach(app, "Showcase — Chat threads")
        // The day's questions come first; the threads are under them.
        guard scroll(app, to: thread(app, "demo-thread-training")) else { return soft(false, "no threads under the day's questions") }
        attach(app, "Showcase — Chat threads, scrolled")
    }

    @MainActor func testShowcaseChatThread() {
        let app = launch()
        openTab(app, "Chat")
        let first = thread(app, "demo-thread-training")
        guard scroll(app, to: first) else { return soft(false, "no thread to open") }
        first.tap()
        settle(app, on: app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "42.1 km")
        ).firstMatch)
        attach(app, "Showcase — Chat thread")

        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Chat thread, scrolled")
    }

    /// jkai asks before it sends an email: the card, one value opened in full,
    /// and the turn carrying on after a yes.
    @MainActor func testShowcaseChatApproval() {
        let app = launch()
        openTab(app, "Chat")
        let first = thread(app, "demo-thread-training")
        guard scroll(app, to: first) else { return soft(false, "no thread to open") }
        first.tap()
        let composer = byId(app, "chat-composer")
        guard composer.waitForExistence(timeout: 15) else { return soft(false, "no composer") }
        composer.tap()
        composer.typeText("Send Robin an email about Saturday")
        app.buttons["chat-send"].tap()
        settle(app, on: byId(app, "approval-approve"))
        attach(app, "Showcase — Chat approval")

        app.buttons["approval-approve"].tap()
        settle(app, on: app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Robin has it")).firstMatch)
        attach(app, "Showcase — Chat approval, answered")
    }

    /// A build asked for in the chat: the whole brief and its price, from the
    /// top, then the buttons at its foot.
    @MainActor func testShowcaseChatBuild() {
        let app = launch()
        openTab(app, "Chat")
        let first = thread(app, "demo-thread-training")
        guard scroll(app, to: first) else { return soft(false, "no thread to open") }
        first.tap()
        let composer = byId(app, "chat-composer")
        guard composer.waitForExistence(timeout: 15) else { return soft(false, "no composer") }
        composer.tap()
        composer.typeText("Build me a page for tide times")
        app.buttons["chat-send"].tap()
        settle(app, on: byId(app, "approval-card"))
        attach(app, "Showcase — Chat, a build to approve")
        let approve = byId(app, "approval-approve")
        guard scroll(app, to: approve) else { return soft(false, "no way to approve the build") }
        attach(app, "Showcase — Chat, a build to approve, its foot")
        approve.tap()
        settle(app, on: app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "there's a preview")).firstMatch)
        attach(app, "Showcase — Chat, a build started")
    }

    // MARK: - Waiting on you

    /// From Home's stop: the approval it opens on, approved, then the rest of
    /// the line with a build's question open.
    @MainActor func testShowcaseWaiting() {
        let app = launch()
        let stop = byId(app, "home-stop-waiting")
        settle(app, on: stop)
        attach(app, "Showcase — Home, something waiting")
        guard stop.exists else { return soft(false, "nothing waiting on Home") }
        stop.tap()
        settle(app, on: byId(app, "approval-approve"))
        attach(app, "Showcase — Waiting on you")

        app.buttons["approval-approve"].firstMatch.tap()
        settle(app, on: app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "jkai is carrying on")).firstMatch)
        attach(app, "Showcase — Waiting on you, answered")

        let build = byId(app, "waiting-build:demo-heating")
        guard scroll(app, to: build) else { return soft(false, "no build on the list") }
        build.tap()
        settle(app, on: byId(app, "waiting-text"))
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Waiting on you, a build")
    }

    /// The foot of the page: a fix, a note, and an idea with its plan written.
    @MainActor func testShowcaseWaitingIdeas() {
        let app = launch()
        guard app.openHub() else { return soft(false, "no hub") }
        settle(app, on: byId(app, "more-screen"))
        attach(app, "Showcase — More, something waiting")
        let door = byId(app, "more-waiting")
        guard scroll(app, to: door) else { return soft(false, "no door to it on More") }
        door.tap()
        settle(app, on: byId(app, "waiting-screen"))
        let fix = byId(app, "waiting-fix:demo-morning-brief")
        guard scroll(app, to: fix) else { return soft(false, "no fix on the list") }
        fix.tap()
        settle(app)
        attach(app, "Showcase — Waiting on you, whenever")

        let idea = byId(app, "waiting-idea:bin-day")
        guard scroll(app, to: idea) else { return soft(false, "no idea on the list") }
        idea.tap()
        let plan = app.buttons["waiting-answer-brief"].firstMatch
        guard scroll(app, to: plan) else { return soft(false, "no plan to ask for") }
        plan.tap()
        settle(app, on: byId(app, "waiting-answer-accept"))
        attach(app, "Showcase — Waiting on you, an idea with its plan")
    }

    /// The same page in the looks that change the most, and by day: what is
    /// asked and both answers have to read in every one of them.
    @MainActor func testShowcaseWaitingLooks() {
        for (look, mode) in [("daylight", "light"), ("posters", "dark"), ("posters", "light"), ("signal", "dark"), ("aurora", "light")] {
            let app = launch(["-SRPalette", look, "-sr.appearance", mode])
            let stop = byId(app, "home-stop-waiting")
            settle(app, on: stop)
            guard stop.exists else { soft(false, "nothing waiting on Home"); continue }
            stop.tap()
            settle(app, on: byId(app, "approval-approve"))
            attach(app, "Showcase — Waiting in \(look), \(mode)")
            let build = byId(app, "waiting-build:demo-heating")
            guard scroll(app, to: build) else { soft(false, "no build on the list"); continue }
            build.tap()
            settle(app, on: byId(app, "waiting-text"))
            attach(app, "Showcase — Waiting in \(look), \(mode), a build")
        }
    }

    /// A dropped calendar on the list, put right in the private form.
    @MainActor func testShowcaseWaitingKey() {
        let app = launch(["-SRDemoKeys", "-sr.appearance", "light"])
        let stop = byId(app, "home-stop-waiting")
        settle(app, on: stop)
        guard stop.exists else { return soft(false, "nothing waiting on Home") }
        stop.tap()
        settle(app, on: byId(app, "approval-approve"))
        let calendar = byId(app, "waiting-link:integration:apple-calendar:3")
        guard scroll(app, to: calendar) else { return soft(false, "no calendar on the list") }
        calendar.tap()
        let enter = byId(app, "waiting-form")
        settle(app, on: enter)
        attach(app, "Showcase — Waiting on you, a password wanted")
        guard scroll(app, to: enter) else { return soft(false, "no way to the form") }
        enter.tap()
        let password = app.secureTextFields["key-form-password"]
        settle(app, on: password)
        attach(app, "Showcase — Waiting on you, the private form")
        guard password.exists else { return soft(false, "no box for the password") }
        password.tap()
        password.typeText("abcd-efgh-ijkl-mnop")
        app.buttons["key-form-save"].tap()
        settle(app, on: byId(app, "key-form-said"))
        app.buttons["key-form-done"].tap()
        settle(app)
        attach(app, "Showcase — Waiting on you, the calendar back")
    }

    @MainActor func testShowcaseChatWaiting() {
        let app = launch()
        openTab(app, "Chat")
        settle(app, on: byId(app, "chat-waiting"))
        attach(app, "Showcase — Chat, something waiting")
    }

    // MARK: - Keys

    /// jkai stops for a key, it is typed into the private form and the turn
    /// carries on. Then a calendar password, put right from Settings.
    @MainActor func testShowcaseKeyForm() {
        let app = launch(["-SRDemoKeys"])
        openTab(app, "Chat")
        let first = thread(app, "demo-thread-training")
        guard scroll(app, to: first) else { return soft(false, "no thread to open") }
        first.tap()
        let composer = byId(app, "chat-composer")
        guard composer.waitForExistence(timeout: 15) else { return soft(false, "no composer") }
        composer.tap()
        composer.typeText("When is high tide on Saturday?")
        app.buttons["chat-send"].tap()
        settle(app, on: byId(app, "key-ask-open"))
        attach(app, "Showcase — Key, jkai asks")

        app.buttons["key-ask-open"].tap()
        let key = app.secureTextFields["key-form-api_key"]
        settle(app, on: key)
        attach(app, "Showcase — Key, private form")
        guard key.exists else { return soft(false, "no box for the key") }
        soft(!app.buttons["key-form-save"].isEnabled, "Save is offered with nothing typed")
        key.tap()
        key.typeText("demo-key-0000")
        settle(app)
        attach(app, "Showcase — Key, typed")
        app.buttons["key-form-save"].tap()
        settle(app, on: byId(app, "key-form-said"))
        attach(app, "Showcase — Key, saved")
        app.buttons["key-form-done"].tap()
        let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "10:42")).firstMatch
        settle(app, on: answer)
        soft(answer.exists, "the turn did not carry on")
        soft(!byId(app, "key-ask-card").exists, "the card is still up")
        attach(app, "Showcase — Key, jkai carries on")

        // Larger text, straight to the connection.
        let large = launch(["-SRDemoKeys", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"])
        soft(large.openSettings(), "no way into Settings")
        let connections = large.buttons["settings-connections"]
        guard connections.waitForExistence(timeout: 10) else { return soft(false, "no Connections row in Settings") }
        connections.tap()
        let fix = large.buttons["connection-fix-integration:apple-calendar:3"]
        settle(large, on: fix)
        attach(large, "Showcase — Key, a dropped connection")
        guard scroll(large, to: fix) else { return soft(false, "no Fix for the calendar") }
        fix.tap()
        let password = large.secureTextFields["key-form-password"]
        settle(large, on: password)
        attach(large, "Showcase — Key, calendar form")
        guard scroll(large, to: password) else { return soft(false, "no box for the password") }
        password.tap()
        password.typeText("abcd-efgh-ijkl-mnop")
        settle(large)
        attach(large, "Showcase — Key, calendar typed")
        large.buttons["key-form-save"].tap()
        settle(large, on: byId(large, "key-form-said"))
        attach(large, "Showcase — Key, calendar back")
        large.buttons["key-form-done"].tap()
        settle(large, on: byId(large, "connection-gmail:2"))
        soft(!fix.exists, "the calendar is still listed")
        attach(large, "Showcase — Key, one connection left")
    }

    // MARK: - News

    @MainActor func testShowcaseNewsList() {
        let app = launch()
        openTab(app, "News")
        settle(app, on: byId(app, "news-sentence"))
        attach(app, "Showcase — News")
        soft(byId(app, "news-first-hn:41200001").exists, "nothing to look at first")
        // Down the line: the headlines, what is said, the picture, the stories.
        for part in ["news-overall", "news-field-story", "news-row-hn:41200001"] {
            for _ in 0..<8 where !byId(app, part).isHittable { app.swipeUp() }
            soft(byId(app, part).exists, "News has no \(part)")
            attach(app, "Showcase — News, \(part)")
        }
        app.buttons["news-topics"].tap()
        settle(app, on: byId(app, "news-topic-word"))
        attach(app, "Showcase — News, your topics")
    }

    @MainActor func testShowcaseNewsStory() {
        let app = launch()
        openTab(app, "News")
        // At the top of the page; the rows are drawn once they are scrolled to.
        let row = byId(app, "news-first-hn:41200001")
        if row.waitForExistence(timeout: 15) {
            row.tap()
        } else {
            let byTitle = app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] %@", "SQLite extension")
            ).firstMatch
            soft(byTitle.waitForExistence(timeout: 5), "no story row to open")
            if byTitle.exists { byTitle.tap() }
        }
        settle(app, on: app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "demonstration text")
        ).firstMatch)
        attach(app, "Showcase — News story")
    }

    // MARK: - Health

    @MainActor func testShowcaseHealth() {
        let app = launch()
        openTab(app, "Health")
        settle(app, on: byId(app, "health-readiness"))
        soft(byId(app, "health-strip-sleep").isHittable, "no chips under the bar on Health")
        attach(app, "Showcase — Health")

        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Health, scrolled")

        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Health, scrolled further")
    }

    /// What goes with what, all the way down, and the web on one of its own.
    @MainActor func testShowcaseHealthInsights() {
        let app = launch()
        guard openHealth(app, "health-insights", page: "insights") else { return }
        let sleep = byId(app, "insights-node-sleep")
        settle(app, on: sleep, seconds: 2)
        attach(app, "Showcase — Health, insights")
        if sleep.exists {
            sleep.tap()
            settle(app)
            attach(app, "Showcase — Insights, sleep picked")
            sleep.tap()
        }
        for index in 2...8 {
            pageDown(app)
            attach(app, "Showcase — Insights, \(index)")
        }
    }

    /// The pages behind it, each from its own way in.
    @MainActor func testShowcaseHealthInsightsPages() {
        let app = launch()
        guard openHealth(app, "health-insights", page: "insights") else { return }
        settle(app, on: byId(app, "insights-node-sleep"), seconds: 2)
        for (way, page, name, screens) in [("insights-tripwires", "tripwires", "Tripwires", 3), ("insights-moves", "moves", "Moves", 2),
                                           ("insights-instruments", "instruments", "Instruments", 3), ("insights-experiments", "experiments", "Experiments", 2),
                                           ("insights-verdict", "verdict", "The verdict", 1)] {
            let door = byId(app, way)
            guard scroll(app, to: door) else { soft(false, "no \(way) on Insights"); continue }
            door.tap()
            settle(app, on: byId(app, "\(page)-sentence"), seconds: 2)
            soft(byId(app, page).exists, "\(way) did not open \(page)")
            walk(app, name, screens: screens)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            settle(app)
        }
    }

    /// Last night and both devices, inside the measure.
    @MainActor func testShowcaseHealthSleep() {
        let app = launch()
        guard openHealth(app, "health-sleep", page: "sleep-analytics") else { return }
        settle(app, on: byId(app, "health-measure-sentence"), seconds: 2)
        walk(app, "Sleep", screens: 9)
    }

    /// The web and the night in the looks that treat them most differently, and
    /// at the largest ordinary text.
    @MainActor func testShowcaseHealthInsightsLooks() {
        for (look, mode) in [("posters", "dark"), ("signal", "light"), ("aurora", "dark")] {
            let app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", mode])
            guard openHealth(app, "health-insights", page: "insights") else { continue }
            settle(app, on: byId(app, "insights-node-sleep"), seconds: 2)
            walk(app, "Insights, \(look), \(mode)", screens: 4)
        }
        let large = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        guard openHealth(large, "health-insights", page: "insights") else { return }
        settle(large, on: byId(large, "insights-node-sleep"), seconds: 2)
        walk(large, "Insights, large text", screens: 4)
    }

    /// The health notes, near the foot of Insights.
    @MainActor func testShowcaseHealthNoticed() {
        let app = launch()
        openTab(app, "Health")
        settle(app, on: byId(app, "health-readiness"))
        let insights = byId(app, "health-insights")
        guard scroll(app, to: insights) else {
            soft(false, "no Insights tile on the Health tab")
            return
        }
        insights.tap()
        let useful = app.buttons.matching(identifier: "noticed-useful").firstMatch
        soft(scroll(app, to: useful), "no Noticed section on Health")
        settle(app)
        attach(app, "Showcase — Health, noticed")
    }

    // MARK: The pages behind Health's front one

    /// A page all the way down, a screen at a time.
    @MainActor private func walk(_ app: XCUIApplication, _ name: String, screens: Int) {
        attach(app, "Showcase — \(name)")
        guard screens > 1 else { return }
        for index in 2...screens {
            pageDown(app)
            attach(app, "Showcase — \(name), \(index)")
        }
    }

    /// A stop already gone past.
    @MainActor private func scrollBack(_ app: XCUIApplication, to element: XCUIElement) -> Bool {
        for _ in 0..<10 {
            if element.exists, element.isHittable { return true }
            app.swipeDown()
        }
        return element.exists && element.isHittable
    }

    /// Health's front page, then the page behind one of its stops.
    @MainActor private func openHealth(_ app: XCUIApplication, _ stop: String, page: String) -> Bool {
        openTab(app, "Health")
        settle(app, on: byId(app, "health-readiness"))
        let way = byId(app, stop)
        guard scroll(app, to: way) else {
            soft(false, "no \(stop) on Health")
            return false
        }
        way.tap()
        settle(app, on: byId(app, page), seconds: 2)
        soft(byId(app, page).exists, "\(stop) did not open \(page)")
        return true
    }

    /// Recovery all the way down, the page of one link, and the year.
    @MainActor func testShowcaseHealthMeasure() {
        let app = launch()
        guard openHealth(app, "health-figure-recovery", page: "health-measure-recovery") else { return }
        walk(app, "Recovery", screens: 5)
        let link = byId(app, "read-link-slept")
        if scroll(app, to: link) {
            link.tap()
            settle(app, on: byId(app, "health-link"), seconds: 2)
            walk(app, "Recovery and sleep", screens: 2)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            settle(app)
        } else {
            soft(false, "no link with hours asleep on Recovery")
        }
        for span in ["3 months", "A year"] {
            let button = app.buttons[span]
            soft(scroll(app, to: button), "no \(span) on Recovery")
            guard button.exists else { continue }
            button.tap()
            settle(app)
            attach(app, "Showcase — Recovery, \(span)")
        }
    }

    /// The other two that open from the front page.
    @MainActor func testShowcaseHealthMeasures() {
        for (stop, name) in [("hrv", "HRV"), ("heart", "Resting heart rate")] {
            let app = launch()
            guard openHealth(app, "health-figure-\(stop)", page: "health-measure-\(stop == "heart" ? "rhr" : stop)") else { continue }
            walk(app, name, screens: 3)
        }
    }

    /// The same page in the looks that treat it most differently.
    @MainActor func testShowcaseHealthMeasureLooks() {
        for (look, mode) in [("posters", "dark"), ("posters", "light"), ("signal", "light"), ("daylight", "light")] {
            let app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", mode])
            guard openHealth(app, "health-figure-recovery", page: "health-measure-recovery") else { continue }
            walk(app, "Recovery, \(look), \(mode)", screens: 4)
        }
    }

    /// The year at the top, then every outing there has been.
    @MainActor func testShowcaseHealthActivities() {
        let app = launch()
        guard openHealth(app, "health-all-activities", page: "activities") else { return }
        walk(app, "Activities", screens: 6)
        let log = byId(app, "activities-log")
        guard scroll(app, to: log) || scrollBack(app, to: log) else { return soft(false, "no way into the whole log") }
        log.tap()
        settle(app, on: byId(app, "log-sentence"), seconds: 2)
        walk(app, "Every outing", screens: 2)
    }

    /// One outing, from its ring to what it was worth.
    @MainActor func testShowcaseActivityDetail() {
        let app = launch()
        guard openHealth(app, "health-all-activities", page: "activities") else { return }
        let run = byId(app, "outing-apple:6F1C2A9E-1B2C-4D5E-8F90-ABCDEF012345")
        guard scroll(app, to: run) else { return soft(false, "no Morning park loop to open") }
        run.tap()
        // A map takes a moment to draw its tiles.
        settle(app, on: byId(app, "outing-sentence"), seconds: 4)
        walk(app, "Activity detail", screens: 6)
    }

    /// All the segments, then one of them.
    @MainActor func testShowcaseHealthSegments() {
        let app = launch()
        guard openHealth(app, "health-segments", page: "segments") else { return }
        walk(app, "Segments", screens: 4)
        let one = byId(app, "segment-41")
        guard scroll(app, to: one) || scrollBack(app, to: one) else { return soft(false, "no segment to open") }
        one.tap()
        settle(app, on: byId(app, "segment-sentence"), seconds: 4)
        walk(app, "One segment", screens: 4)
    }

    /// The same pages in the looks that treat them most differently.
    @MainActor func testShowcaseHealthOutingLooks() {
        for (look, mode) in [("posters", "dark"), ("signal", "light")] {
            var app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", mode])
            guard openHealth(app, "health-all-activities", page: "activities") else { continue }
            walk(app, "Activities, \(look), \(mode)", screens: 5)
            app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", mode])
            guard openHealth(app, "health-segments", page: "segments") else { continue }
            walk(app, "Segments, \(look), \(mode)", screens: 3)
        }
    }

    /// The demo's saved routes: a walk that was planned, and a published run.
    private static let savedWalk = "saved-route-7d3c6a10-2b41-4c1e-9a52-5f0e8b1d2c3a"
    private static let savedRun = "saved-route-0e9b8a71-6c5d-4e3f-8a21-b0c9d8e7f6a5"

    /// One of the saved routes, from the list of them.
    @MainActor private func openRoute(_ app: XCUIApplication, _ id: String) -> Bool {
        let saved = byId(app, id)
        guard scroll(app, to: saved) else {
            soft(false, "no \(id) in the list")
            return false
        }
        saved.tap()
        // A map takes a moment to draw its tiles.
        settle(app, on: byId(app, "route-sentence"), seconds: 4)
        return true
    }

    /// Back up the Health tab's own stack.
    @MainActor private func backOnHealth(_ app: XCUIApplication, to page: String) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        settle(app, on: byId(app, page))
    }

    /// The routes saved, a planned walk all the way down, and a published run.
    @MainActor func testShowcaseHealthRoutes() {
        let app = launch()
        guard openHealth(app, "health-routes", page: "routes") else { return }
        settle(app, on: byId(app, "routes-sentence"))
        walk(app, "Routes", screens: 2)
        guard openRoute(app, Self.savedWalk) else { return }
        walk(app, "One route", screens: 6)
        backOnHealth(app, to: "routes-plan")
        guard openRoute(app, Self.savedRun) else { return }
        walk(app, "One route, a run", screens: 4)
    }

    /// Further in: what is waymarked nearby, and the maps kept for no signal.
    /// The map is really fetched, since the demo has none of its own, and goes
    /// again at the end.
    @MainActor func testShowcaseHealthRoutesFurther() {
        let app = launch()
        guard openHealth(app, "health-routes", page: "routes") else { return }
        let nearby = byId(app, "routes-nearby")
        if scroll(app, to: nearby) {
            nearby.tap()
            let published = byId(app, "nearby-1001")
            settle(app, on: published, seconds: 2)
            walk(app, "Published routes nearby", screens: 2)
            // Saving one opens it, and coming back does not open it again.
            if scrollBack(app, to: published) {
                published.tap()
                settle(app, on: byId(app, "route-sentence"), seconds: 4)
                attach(app, "Showcase — A published route, saved")
                backOnHealth(app, to: "nearby-sentence")
            } else {
                soft(false, "no published route to save")
            }
            backOnHealth(app, to: "routes-sentence")
        } else {
            soft(false, "no way in to the published routes")
        }

        guard openRoute(app, Self.savedWalk) else { return }
        let download = byId(app, "route-download")
        guard scroll(app, to: download) else { return soft(false, "no offline map to download") }
        download.tap()
        soft(byId(app, "route-download-remove").waitForExistence(timeout: 60), "the map did not come in a minute")
        attach(app, "Showcase — One route, with its map kept")
        backOnHealth(app, to: "routes")
        let maps = byId(app, "routes-offline")
        guard scroll(app, to: maps) else { return soft(false, "no way in to the offline maps") }
        maps.tap()
        settle(app, on: byId(app, "offline-sentence"))
        attach(app, "Showcase — Offline maps")
        let remove = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "offline-remove-")).firstMatch
        guard remove.waitForExistence(timeout: 5) else { return soft(false, "no map to remove") }
        remove.tap()
        settle(app)
        attach(app, "Showcase — Offline maps, none left")

        // Letting one go asks first, and then leaves its page.
        backOnHealth(app, to: "routes")
        guard openRoute(app, Self.savedRun) else { return }
        let part = byId(app, "route-delete")
        guard scroll(app, to: part, swipes: 12) else { return soft(false, "nothing to delete a route with") }
        part.tap()
        let sure = app.buttons["Delete it"].firstMatch
        guard sure.waitForExistence(timeout: 5) else { return soft(false, "it did not ask before deleting") }
        attach(app, "Showcase — Deleting a route")
        sure.tap()
        settle(app, on: byId(app, "routes-sentence"))
        attach(app, "Showcase — Routes, after deleting one")
    }

    /// The same pages in the looks that treat them most differently.
    @MainActor func testShowcaseHealthRoutesLooks() {
        for (look, mode) in [("posters", "dark"), ("signal", "light")] {
            let app = launch(["-SRPalette", look, "-SRStoreShots", "-sr.appearance", mode])
            guard openHealth(app, "health-routes", page: "routes") else { continue }
            settle(app, on: byId(app, "routes-sentence"))
            walk(app, "Routes, \(look), \(mode)", screens: 2)
            let plan = byId(app, "routes-plan")
            if scrollBack(app, to: plan) {
                plan.tap()
                settle(app, on: byId(app, "plan-sentence"), seconds: 3)
                walk(app, "Plan a route, \(look), \(mode)", screens: 3)
                backOnHealth(app, to: "routes")
            } else {
                soft(false, "no Plan a route on Routes")
            }
            guard openRoute(app, Self.savedWalk) else { continue }
            walk(app, "One route, \(look), \(mode)", screens: 5)
        }
    }

    /// The largest type, where words are the first thing to be cut.
    @MainActor func testShowcaseHealthLargeText() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        for (stop, page, name, screens) in [("health-figure-recovery", "health-measure-recovery", "Recovery", 5), ("health-all-activities", "activities", "Activities", 5),
                                            ("health-sleep", "sleep-analytics", "Sleep", 4), ("health-segments", "segments", "Segments", 4)] {
            let app = launch(large)
            guard openHealth(app, stop, page: page) else { continue }
            walk(app, "\(name), large text", screens: screens)
        }
        let app = launch(large)
        guard openHealth(app, "health-routes", page: "routes") else { return }
        walk(app, "Routes, large text", screens: 2)
        guard scrollBack(app, to: byId(app, "routes-plan")) else { return soft(false, "no Plan a route on Routes") }
        byId(app, "routes-plan").tap()
        settle(app, on: byId(app, "plan-sentence"), seconds: 3)
        walk(app, "Plan a route, large text", screens: 5)
        backOnHealth(app, to: "routes")
        guard openRoute(app, Self.savedWalk) else { return }
        walk(app, "One route, large text", screens: 7)
    }

    /// When to set off, which is said only where the phone's clock is the one a
    /// route would be walked by: the demo's are all in New York.
    @MainActor func testShowcaseHealthRoutesLight() {
        let app = launch(zone: "America/New_York")
        guard openHealth(app, "health-routes", page: "routes"), openRoute(app, Self.savedWalk) else { return }
        guard scroll(app, to: byId(app, "read-light")) else {
            soft(false, "nothing on a route about the light")
            return
        }
        app.swipeUp(velocity: .slow)
        settle(app)
        attach(app, "Showcase — One route, before dark")
    }

    /// Routes: the saved list, the plan form, three candidates, a saved route.
    @MainActor func testShowcaseRoutePlanner() {
        let app = launch()
        openTab(app, "Health")

        let routes = byId(app, "health-routes")
        guard scroll(app, to: routes) else {
            soft(false, "no Routes row on the Health tab")
            return
        }
        routes.tap()
        settle(app)
        attach(app, "Showcase — Routes")

        let plan = byId(app, "routes-plan")
        if plan.waitForExistence(timeout: 10) {
            plan.tap()
            settle(app, on: byId(app, "plan-sentence"), seconds: 4)
            walk(app, "Plan a route", screens: 3)
        } else {
            soft(false, "no Plan a route row")
            return
        }

        // In so many words, which only fill the form in.
        let words = byId(app, "plan-request")
        if scroll(app, to: words) {
            words.tap()
            words.typeText("8 km rolling walk, climbing spread out")
            let read = byId(app, "plan-read")
            if scroll(app, to: read, swipes: 2) { read.tap() } else { soft(false, "no Read it over the keyboard") }
            settle(app, seconds: 2)
            attach(app, "Showcase — Plan a route, in words")
        } else {
            soft(false, "nowhere to say it in words")
        }

        let go = byId(app, "plan-go")
        if scroll(app, to: go) {
            go.tap()
            settle(app, on: byId(app, "plan-candidate-2"), seconds: 4)
            app.swipeDown()
            settle(app)
            walk(app, "Three candidates", screens: 4)
        } else {
            soft(false, "no Plan button")
        }

        let save = byId(app, "plan-save")
        if scroll(app, to: save) {
            save.tap()
            settle(app, on: byId(app, "route-sentence"), seconds: 4)
            attach(app, "Showcase — Saved route")
        } else {
            soft(false, "no Save button")
        }
    }

    /// Following a saved route, a third of the way round and just off it —
    /// the demo walks it without a GPS (`-SRDemoOffRoute`).
    @MainActor func testShowcaseFollowRoute() {
        let app = launch(["-SRDemoOffRoute"])
        openTab(app, "Health")
        let routes = byId(app, "health-routes")
        guard scroll(app, to: routes) else {
            soft(false, "no Routes row on the Health tab")
            return
        }
        routes.tap()
        settle(app, on: byId(app, "routes-sentence"))
        guard openRoute(app, Self.savedWalk) else { return }
        soft(byId(app, "route-follow").waitForExistence(timeout: 5), "no Follow it on the route")
        attach(app, "Showcase — Saved route, before setting off")

        byId(app, "route-follow").tap()
        let start = byId(app, "follow-start")
        if start.waitForExistence(timeout: 10) {
            start.tap()
            settle(app, seconds: 5)
            attach(app, "Showcase — Following, off route")
        } else {
            soft(false, "no Start button on the follow screen")
        }
    }

    /// Somebody in the family out on a route, followed from the Family tab.
    @MainActor func testShowcaseLiveWalk() {
        let app = launch()
        openTab(app, "Family")
        let row = byId(app, "live-walk-route-demoWalk1")
        guard scroll(app, to: row) else {
            soft(false, "no live walk on the Family tab")
            return
        }
        settle(app)
        attach(app, "Showcase — Family, out on a route")
        row.tap()
        settle(app, on: byId(app, "live-walk-map"), seconds: 4)
        attach(app, "Showcase — Following a live walk")
    }

    /// An outing the SR app caught by itself: the origin note under the hero is
    /// the thing to look at.
    @MainActor func testShowcaseCapturedWalk() {
        let app = launch()
        guard openHealth(app, "health-all-activities", page: "activities") else { return }
        let walk = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Captured walk")).firstMatch
        guard scroll(app, to: walk) else { return soft(false, "no captured walk to open") }
        walk.tap()
        settle(app, on: byId(app, "outing-sentence"), seconds: 4)
        attach(app, "Showcase — Captured walk")
    }

    @MainActor func testShowcaseSegments() {
        let app = launch()
        openTab(app, "Health")
        let segments = app.buttons["health-segments"]
        guard scroll(app, to: segments) else {
            soft(false, "no route to the segments list")
            attach(app, "Showcase — Segments (not reached)")
            return
        }
        segments.tap()
        settle(app)
        attach(app, "Showcase — Segments")
    }

    // MARK: - Flows

    @MainActor func testShowcaseFlows() {
        let app = launch()
        openTab(app, "Flows")
        let brief = byId(app, "flow-row-morning-brief")
        settle(app, on: brief)
        attach(app, "Showcase — Flows")

        // The demo's connections banner can still be sliding in above the
        // list: tap the row once it has stopped moving, not where it was.
        if scroll(app, to: brief) {
            brief.waitUntilStill()
            brief.tap()
        } else {
            let byTitle = app.staticTexts["Morning brief"]
            soft(byTitle.waitForExistence(timeout: 5), "no workflow row to open")
            if byTitle.exists { byTitle.tap() }
        }
        settle(app, on: app.staticTexts["Anything before nine?"])
        attach(app, "Showcase — Flow detail")

        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Flow detail, scrolled")

        let step = byId(app, "flow-step-brief")
        if scroll(app, to: step) {
            step.waitUntilStill()
            step.tap()
            settle(app, on: app.staticTexts["Instructions"])
            attach(app, "Showcase — Flow step editor")
        } else {
            soft(false, "no step row to open")
        }
    }

    @MainActor func testShowcaseFlowAttentionAndRun() {
        let app = launch()
        openTab(app, "Flows")
        let triage = byId(app, "flow-row-inbox-triage")
        if triage.waitForExistence(timeout: 15) {
            triage.tap()
        } else {
            soft(false, "no inbox-triage row")
        }
        settle(app, on: byId(app, "flow-fix-demo-fix-1"))
        attach(app, "Showcase — Flow needing attention")

        let run = byId(app, "flow-run-demo-run-inbox-1")
        if scroll(app, to: run) {
            run.tap()
            settle(app, on: byId(app, "flow-run-summary"))
            attach(app, "Showcase — Flow run")
        } else {
            soft(false, "no run row to open")
        }
    }

    /// A Describe-it build that stopped to ask. The row says so in the list;
    /// the detail leads with the question card.
    @MainActor func testShowcaseFlowQuestion() {
        let app = launch()
        openTab(app, "Flows")
        let row = byId(app, "flow-row-hourly-jokes")
        settle(app, on: row)
        attach(app, "Showcase — Flows with a question")
        if row.exists {
            row.tap()
        } else {
            soft(false, "no hourly-jokes row")
        }
        let card = byId(app, "flow-question")
        settle(app, on: card)
        soft(app.staticTexts["What time should the jokes stop?"].exists, "the question text did not draw")
        attach(app, "Showcase — Flow question")

        let field = byId(app, "flow-question-field")
        if field.waitForExistence(timeout: 5) {
            field.tap()
            field.typeText("At ten tonight, and not at all on Sundays")
            settle(app)
            soft(byId(app, "flow-question-send").isEnabled, "Send stayed disabled with an answer typed")
            attach(app, "Showcase — Flow question, answer typed")
        } else {
            soft(false, "no answer field")
        }
    }

    // MARK: - A connection needs you

    /// The demo has one lapsed Gmail, so the banner sits at the top of every
    /// tab. Today and Flows are photographed on purpose: one scrolls a page,
    /// the other a searchable list, and the inline title must still paint
    /// under the banner in both.
    @MainActor func testShowcaseConnectionsBanner() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let banner = byId(app, "connections-banner")
        settle(app, on: banner)
        attach(app, "Showcase — Connection banner on Today")

        openTab(app, "Flows")
        settle(app, on: byId(app, "flow-row-morning-brief"))
        soft(banner.exists, "no banner on Flows")
        attach(app, "Showcase — Connection banner on Flows")

        let details = byId(app, "connections-banner-details")
        if details.waitForExistence(timeout: 5) {
            details.tap()
            settle(app, on: byId(app, "connection-gmail:2"))
            attach(app, "Showcase — Connections needing you")
            let done = byId(app, "connections-sheet-done")
            if done.waitForExistence(timeout: 5) { done.tap() }
            settle(app)
        } else {
            soft(false, "no banner details button")
        }

        let dismiss = byId(app, "connections-banner-dismiss")
        if dismiss.waitForExistence(timeout: 5) {
            dismiss.tap()
            settle(app)
            soft(!byId(app, "connections-banner").exists, "the banner did not go when dismissed")
            attach(app, "Showcase — Connection banner, dismissed")
        } else {
            soft(false, "no dismiss button")
        }
    }

    // MARK: - Settings

    @MainActor func testShowcaseSettings() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        soft(app.openSettings(), "no way into Settings from Today or More")
        settle(app)
        attach(app, "Showcase — Settings")

        let notifications = app.buttons["settings-notifications"]
        if notifications.waitForExistence(timeout: 5) {
            notifications.tap()
            settle(app)
            attach(app, "Showcase — Settings, where alerts go")
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.exists { back.tap() }
            settle(app)
        }

        let connections = app.buttons["settings-connections"]
        if connections.waitForExistence(timeout: 5) {
            connections.tap()
            settle(app, on: byId(app, "connection-gmail:2"))
            attach(app, "Showcase — Settings, site connections that need you")
        } else {
            soft(false, "no Connections row in Settings")
        }
    }

    // MARK: - Games

    /// Today's game from its card: the word half done, solved, then the
    /// question before and after an answer. Then Beat the family.
    @MainActor func testShowcaseDailyGame() {
        let app = launch()
        openTab(app, "Games")
        let card = byId(app, "games-daily")
        settle(app, on: card)
        attach(app, "Showcase — Games, today's game")
        let bests = byId(app, "games-bests")
        if scroll(app, to: bests) { attach(app, "Showcase — Games, beat the family") } else { soft(false, "no Beat the family") }
        for _ in 0..<4 where !card.isHittable { app.swipeDown() }
        guard card.isHittable else { return soft(false, "no Today's game card") }
        card.tap()
        settle(app, on: byId(app, "daily-board"))
        attach(app, "Showcase — Today's word")
        for key in ["p", "l", "a", "n", "t"] { byId(app, "wordle-key-\(key)").tap() }
        byId(app, "wordle-enter").tap()
        settle(app, on: byId(app, "daily-result"), seconds: 3)
        attach(app, "Showcase — Today's word, solved")
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Today's word, how everyone did")
        for _ in 0..<2 { app.swipeDown() }
        app.segmentedControls.buttons["The question"].tap()
        settle(app, on: byId(app, "daily-question"))
        attach(app, "Showcase — Today's question")
        byId(app, "daily-pick-p_robin").tap()
        settle(app, seconds: 2)
        attach(app, "Showcase — Today's question, answered")
    }

    /// Sky Hop: its first card, and a climb under way (the demo steers itself).
    @MainActor func testShowcaseSkyHop() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-screen"))
        let tile = byId(app, "games-new-sky-hop")
        guard scroll(app, to: tile) else { return soft(false, "no Sky Hop tile") }
        attach(app, "Showcase — Games, Sky Hop's tile")
        tile.tap()
        settle(app, on: byId(app, "sky-hop-intro"))
        attach(app, "Showcase — Sky Hop")
        byId(app, "sky-hop-start").tap()
        settle(app, seconds: 6)
        attach(app, "Showcase — Sky Hop, climbing")
        let pause = byId(app, "sky-hop-pause")
        if pause.exists { pause.tap() }
        settle(app)
        attach(app, "Showcase — Sky Hop, paused")
    }

    /// The Games tab — one invitation from Sam, one room of John's — then the
    /// new-game sheet, then the room's lobby.
    @MainActor func testShowcaseGames() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))
        soft(byId(app, "games-delivery-note").exists, "no line saying invites need the app open")
        soft(byId(app, "games-strip-all").isHittable, "no chips under the bar on Games")
        attach(app, "Showcase — Games")

        let new = byId(app, "games-new")
        if scroll(app, to: new) {
            new.tap()
            settle(app, on: byId(app, "games-difficulty-medium"))
            attach(app, "Showcase — Games, new Tap Duel")
            let cancel = byId(app, "games-new-cancel")
            if cancel.waitForExistence(timeout: 5) { cancel.tap() }
            settle(app)
        } else {
            soft(false, "no Tap Duel card")
        }

        let room = byId(app, "games-room-g_demo_lobby")
        if scroll(app, to: room) {
            room.tap()
            settle(app, on: byId(app, "tapduel-start"), seconds: 2)
            soft(byId(app, "tapduel-player-p_sam").exists, "Sam is not in the lobby")
            attach(app, "Showcase — Tap Duel lobby")
        } else {
            soft(false, "no room to resume")
        }
    }

    /// More → Play nearby: the offline games page — the name, host and join
    /// cards, then all twenty games in their three sections — and one game's
    /// how-to sheet. Nothing here hosts or joins, so no peers are needed and
    /// the Local Network prompt never appears.
    @MainActor func testShowcaseOfflineGames() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "More")
        settle(app, on: byId(app, "more-screen"))
        let tile = byId(app, "more-offline")
        guard scroll(app, to: tile) else { return soft(false, "no Play nearby card in More") }
        tile.tap()
        settle(app, on: byId(app, "offline-games-screen"), seconds: 2)
        attach(app, "Showcase — Play nearby")

        for index in 1...5 {
            app.swipeUp()
            settle(app)
            attach(app, "Showcase — Play nearby, scrolled \(index)")
        }

        let game = byId(app, "offline-game-sea-battle")
        guard scroll(app, to: game) else { return soft(false, "no Sea Battle card") }
        game.tap()
        settle(app, seconds: 2)
        attach(app, "Showcase — Play nearby, how to play Sea Battle")
    }

    /// More → Travel kit: the five tools and Italy's essentials, then each
    /// tool's page opened and photographed. Nothing listens, photographs or
    /// asks for location here — each page is only opened — so no permission
    /// prompt appears.
    /// The first open after an update. Hard asserts: it must appear when asked
    /// for, and close on "Got it" — a splash that cannot be dismissed blocks the
    /// whole app. Every other showcase launch proves it stays away in a demo.
    @MainActor func testShowcaseWhatsNew() {
        let app = launch(["-SRWhatsNew"])
        let sheet = byId(app, "whats-new")
        XCTAssertTrue(sheet.waitForExistence(timeout: 20), "What's new did not open")
        settle(app, seconds: 1.5)
        attach(app, "Showcase — What's new")
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — What's new, earlier")
        let done = byId(app, "whats-new-done")
        XCTAssertTrue(done.waitForExistence(timeout: 5), "no Got it button")
        done.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "Got it did not close What's new")
        soft(app.tray.waitForExistence(timeout: 10), "no Home tab behind it")
    }

    /// Wordle Race: the new-game sheet opened from its card (set to Wordle,
    /// no game picker, difficulty lines from the Wordle table), then Sam's race half played —
    /// my three rows and the keyboard, Sam and Robin as colours only.
    @MainActor func testShowcaseWordleRace() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let card = byId(app, "games-new-wordle-race")
        if scroll(app, to: card) {
            card.tap()
            settle(app, on: byId(app, "games-game-wordle-race"))
            soft(!byId(app, "games-game-tap-duel").exists, "the sheet lists every game again")
            soft(byId(app, "games-difficulty-hard").exists, "no difficulty choices")
            attach(app, "Showcase — Games, new Word Race")
            let cancel = byId(app, "games-new-cancel")
            if cancel.waitForExistence(timeout: 5) { cancel.tap() }
            settle(app)
        } else {
            soft(false, "no Word Race card")
        }

        let room = byId(app, "games-room-g_demo_wordle")
        if scroll(app, to: room) {
            room.tap()
            settle(app, on: byId(app, "wordle-keyboard"), seconds: 2)
            soft(byId(app, "wordle-other-p_sam").exists, "Sam is not in the strip")
            soft(byId(app, "wordle-other-p_robin").exists, "Robin is not in the strip")
            soft(byId(app, "wordle-key-q").exists, "no Q key")
            soft(byId(app, "wordle-enter").exists, "no Enter key")
            soft(byId(app, "wordle-delete").exists, "no Delete key")
            soft(byId(app, "wordle-timer").exists, "no time limit on screen")
            attach(app, "Showcase — Word Race, playing")
        } else {
            soft(false, "no Word Race to resume")
        }
    }

    /// Quiz Night: John's quiz on an open question (four answers, the clock,
    /// who has answered), then Sam's on a reveal (the right answer ticked,
    /// everyone's picks, the explanation), then the new-game sheet with Quiz
    /// Night picked (topic, audience).
    @MainActor func testShowcaseQuizNight() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))
        soft(byId(app, "games-invite-about-g_demo_quiz_invite").exists, "the quiz invite does not say what it is about")

        let question = byId(app, "games-room-g_demo_quiz")
        if scroll(app, to: question) {
            question.tap()
            settle(app, on: byId(app, "quiz-option-0"), seconds: 2)
            soft(byId(app, "quiz-prompt").exists, "no question on screen")
            soft(byId(app, "quiz-option-3").exists, "fewer than four answers")
            soft(byId(app, "quiz-timer").exists, "no clock on the question")
            soft(byId(app, "quiz-answered").exists, "no row of who has answered")
            soft(byId(app, "quiz-tv-toolbar").exists, "no Show on TV in the quiz")
            attach(app, "Showcase — Quiz Night, question")
            let answer = byId(app, "quiz-option-1")
            if answer.exists {
                answer.tap()
                settle(app, on: byId(app, "quiz-locked"))
                attach(app, "Showcase — Quiz Night, answer locked in")
            }
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.waitForExistence(timeout: 5) { back.tap() }
            settle(app, on: byId(app, "games-screen"))
        } else {
            soft(false, "no quiz on a question to resume")
        }

        let reveal = byId(app, "games-room-g_demo_quiz_reveal")
        if scroll(app, to: reveal) {
            reveal.tap()
            settle(app, on: byId(app, "quiz-reveal"), seconds: 2)
            soft(byId(app, "quiz-explain").exists, "no explanation on the reveal")
            soft(byId(app, "quiz-picks").exists, "no picks on the reveal")
            soft(byId(app, "quiz-pick-p_sam").exists, "Sam's pick is missing")
            attach(app, "Showcase — Quiz Night, reveal")
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.waitForExistence(timeout: 5) { back.tap() }
            settle(app, on: byId(app, "games-screen"))
        } else {
            soft(false, "no quiz on a reveal to resume")
        }

        let card = byId(app, "games-new-quiz-night")
        if scroll(app, to: card) {
            card.tap()
            settle(app, on: byId(app, "games-game-quiz-night"))
            soft(byId(app, "games-quiz-topic").exists, "no topic field")
            soft(byId(app, "games-audience-kids").exists, "no audience choices")
            soft(byId(app, "games-difficulty-hard").exists, "no difficulty choices")
            attach(app, "Showcase — Games, new Quiz Night")
            let cancel = byId(app, "games-new-cancel")
            if cancel.waitForExistence(timeout: 5) { cancel.tap() }
        } else {
            soft(false, "no Quiz Night card")
        }
    }

    /// Anagram Blitz, Quick Maths Sprint and Sequence Memory, each mid-play:
    /// John's tiles and words, John's problem and keypad on a bonus streak, a
    /// Sequence Memory round waiting on John's taps with Robin out. (The
    /// new-game sheet is shot by the older games' tests; the suite is near its
    /// time limit.)
    @MainActor func testShowcaseAnagramSprintMemory() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let anagram = byId(app, "games-room-g_demo_anagram")
        if scroll(app, to: anagram) {
            anagram.tap()
            settle(app, on: byId(app, "anagram-tiles"), seconds: 2)
            soft(byId(app, "anagram-tile-6").exists, "fewer than seven tiles")
            soft(byId(app, "anagram-word").exists, "no word row")
            soft(byId(app, "anagram-shuffle").exists, "no Shuffle")
            soft(byId(app, "anagram-enter").exists, "no Enter")
            soft(byId(app, "anagram-timer").exists, "no clock")
            soft(byId(app, "anagram-other-p_sam").exists, "Sam is not in the strip")
            soft(byId(app, "anagram-my-words").exists, "no list of my words")
            attach(app, "Showcase — Anagram Blitz, playing")
            back(app)
        } else {
            soft(false, "no Anagram Blitz to resume")
        }

        let sprint = byId(app, "games-room-g_demo_sprint")
        if scroll(app, to: sprint) {
            sprint.tap()
            settle(app, on: byId(app, "sprint-keypad"), seconds: 2)
            soft(byId(app, "sprint-problem").exists, "no problem on screen")
            soft(byId(app, "sprint-key-0").exists, "no 0 key")
            soft(byId(app, "sprint-key-minus").exists, "no minus key")
            soft(byId(app, "sprint-go").exists, "no Go key")
            soft(byId(app, "sprint-streak").exists, "no streak")
            soft(byId(app, "sprint-timer").exists, "no clock")
            soft(byId(app, "sprint-other-p_sam").exists, "Sam is not in the strip")
            attach(app, "Showcase — Quick Maths Sprint, playing")
            back(app)
        } else {
            soft(false, "no Quick Maths Sprint to resume")
        }

        let memory = byId(app, "games-room-g_demo_memory")
        if scroll(app, to: memory) {
            memory.tap()
            settle(app, on: byId(app, "memory-grid"), seconds: 2)
            soft(byId(app, "memory-tile-5").exists, "fewer than six tiles on medium")
            soft(byId(app, "memory-taps").exists, "no row of taps")
            soft(byId(app, "memory-undo").exists, "no Undo")
            soft(byId(app, "memory-player-p_robin").exists, "Robin is not in the players")
            attach(app, "Showcase — Sequence Memory, input")
            back(app)
        } else {
            soft(false, "no Sequence Memory to resume")
        }
    }

    /// Boggle finished — a shared word crossed out and a missed word lit on
    /// the board — then mid-play: the 4×4 board with a word half traced, the
    /// clock, Rotate and Enter.
    @MainActor func testShowcaseBoggle() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let finished = byId(app, "games-room-g_demo_boggle_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "boggle-finished"), seconds: 2)
            soft(byId(app, "boggle-standings").exists, "no standings")
            soft(byId(app, "boggle-board").exists, "no board on the reveal")
            soft(byId(app, "boggle-possible").exists, "no count of the board's words")
            soft(byId(app, "game-record").exists, "no new-high-score line on a round that set one")
            attach(app, "Showcase — Boggle, finished")
            let found = byId(app, "boggle-found-trap")
            if scroll(app, to: found) {
                attach(app, "Showcase — Boggle, every word found")
            } else {
                soft(false, "the shared word is not in the list")
            }
            back(app)
        } else {
            soft(false, "no finished Boggle")
        }

        let playing = byId(app, "games-room-g_demo_boggle")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "boggle-board"), seconds: 2)
            soft(byId(app, "boggle-tile-15").exists, "fewer than sixteen tiles on a 4×4")
            soft(byId(app, "boggle-word").exists, "no word row")
            soft(byId(app, "boggle-rotate").exists, "no Rotate")
            soft(byId(app, "boggle-enter").exists, "no Enter")
            soft(byId(app, "boggle-timer").exists, "no clock")
            soft(byId(app, "boggle-other-p_sam").exists, "Sam is not in the strip")
            soft(byId(app, "boggle-my-words").exists, "no list of my words")
            attach(app, "Showcase — Boggle, playing")
            back(app)
        } else {
            soft(false, "no Boggle to resume")
        }
    }

    /// Categories in review — a shared answer, a wrong letter and a veto that
    /// struck — then mid-play: the letter, the card of fields, the clock, and a
    /// half-typed answer warning that it is on the wrong letter.
    @MainActor func testShowcaseCategories() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let review = byId(app, "games-room-g_demo_categories_review")
        if scroll(app, to: review) {
            review.tap()
            settle(app, on: byId(app, "categories-review"), seconds: 2)
            soft(byId(app, "categories-letter").exists, "no letter on the review")
            soft(byId(app, "categories-category-0").exists, "no first category")
            soft(byId(app, "categories-answer-p_robin-0").exists, "Robin's wrong letter is not shown")
            soft(byId(app, "categories-done-review").exists, "no Done reviewing")
            attach(app, "Showcase — Categories, review")
            let struck = byId(app, "categories-answer-p_robin-7")
            if scroll(app, to: struck) {
                attach(app, "Showcase — Categories, a vetoed answer")
            } else {
                soft(false, "the vetoed answer is not in the review")
            }
            back(app)
        } else {
            soft(false, "no Categories review")
        }

        let playing = byId(app, "games-room-g_demo_categories")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "categories-playing"), seconds: 2)
            soft(byId(app, "categories-letter").exists, "no letter")
            soft(byId(app, "categories-timer").exists, "no clock")
            soft(byId(app, "categories-field-0").exists, "no first field")
            soft(byId(app, "categories-other-p_sam").exists, "Sam is not in the strip")
            attach(app, "Showcase — Categories, playing")
            let warning = byId(app, "categories-warning-7")
            if scroll(app, to: warning) {
                attach(app, "Showcase — Categories, a wrong letter warned")
            } else {
                soft(false, "the half-typed answer does not warn")
            }
            back(app)
        } else {
            soft(false, "no Categories to resume")
        }
    }

    /// Liar's Dice: my turn to bid (my dice, the table, the bid picker), a
    /// call with every cup up, and the finish.
    @MainActor func testShowcaseLiarsDice() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let bidding = byId(app, "games-room-g_demo_liars")
        if scroll(app, to: bidding) {
            bidding.tap()
            settle(app, on: byId(app, "liars-playing"), seconds: 2)
            soft(byId(app, "liars-bid").exists, "no standing bid")
            soft(byId(app, "liars-my-dice").exists, "no dice of mine")
            soft(byId(app, "liars-seat-p_sam").exists, "Sam is not at the table")
            soft(byId(app, "liars-call").exists, "no Liar! button")
            soft(byId(app, "liars-bid-send").exists, "no Bid button")
            soft(byId(app, "liars-face-6").exists, "no face picker")
            attach(app, "Showcase — Liar's Dice, my turn")
            back(app)
        } else {
            soft(false, "no Liar's Dice to resume")
        }

        let reveal = byId(app, "games-room-g_demo_liars_reveal")
        if scroll(app, to: reveal) {
            reveal.tap()
            settle(app, on: byId(app, "liars-reveal"), seconds: 2)
            soft(byId(app, "liars-reveal-line").exists, "no sentence for the call")
            soft(byId(app, "liars-cup-p_sam").exists, "Sam's cup is not up")
            attach(app, "Showcase — Liar's Dice, cups up")
            back(app)
        } else {
            soft(false, "no Liar's Dice reveal")
        }

        let finished = byId(app, "games-room-g_demo_liars_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "liars-finished"), seconds: 2)
            soft(byId(app, "liars-standings").exists, "no standings")
            attach(app, "Showcase — Liar's Dice, finished")
            back(app)
        } else {
            soft(false, "no finished Liar's Dice")
        }
    }

    /// Secret Mission: a vote waiting on Alex (crew), Alex's card on a
    /// mission as a spy — Sabotage offered — and a finish the Tracker stole.
    @MainActor func testShowcaseMission() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let voting = byId(app, "games-room-g_demo_mission_vote")
        if scroll(app, to: voting) {
            voting.tap()
            settle(app, on: byId(app, "mission-voting"), seconds: 2)
            soft(byId(app, "mission-track").exists, "no mission track")
            soft(byId(app, "mission-team").exists, "no team line")
            soft(byId(app, "mission-approve").exists, "no Approve")
            soft(byId(app, "mission-reject").exists, "no Reject")
            soft(byId(app, "mission-rejections").exists, "no rejection count")
            soft(byId(app, "mission-role").label.contains("face down"), "the role card is not face down")
            attach(app, "Showcase — Secret Mission, the vote")
            back(app)
        } else {
            soft(false, "no Secret Mission vote to resume")
        }

        let playing = byId(app, "games-room-g_demo_mission")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "mission-mission"), seconds: 2)
            soft(byId(app, "mission-succeed").exists, "no Succeed")
            soft(byId(app, "mission-sabotage").exists, "a spy is not offered Sabotage")
            soft(byId(app, "mission-cards-in").exists, "no cards-in line")
            attach(app, "Showcase — Secret Mission, a spy on the mission")
            back(app)
        } else {
            soft(false, "no Secret Mission to resume")
        }

        let finished = byId(app, "games-room-g_demo_mission_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "mission-finished"), seconds: 2)
            soft(byId(app, "mission-standings").exists, "no roles table")
            soft(byId(app, "mission-who-p_kit").label.contains("Tracker"), "the Tracker is not shown")
            attach(app, "Showcase — Secret Mission, finished")
            back(app)
        } else {
            soft(false, "no finished Secret Mission")
        }
    }

    /// Chess: my move in a Ruy Lopez (both bars with clocks, the board, a
    /// piece picked up with its squares lit), and a finished Fool's mate.
    @MainActor func testShowcaseChess() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let playing = byId(app, "games-room-g_demo_chess")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "chess-playing"), seconds: 2)
            soft(byId(app, "chess-board").exists, "no board")
            soft(byId(app, "chess-bar-w").exists, "no bar for white")
            soft(byId(app, "chess-bar-b").exists, "no bar for black")
            soft(byId(app, "chess-headline").label.contains("Your move"), "not my move")
            soft(byId(app, "chess-draw").exists, "no Draw button")
            soft(byId(app, "chess-resign").exists, "no Resign button")
            // The board fills its box corner to corner. A hard check: the
            // squares were once offset from the box's centre, drawn from the
            // middle and clipped — only the top-left quarter showed, bottom
            // right — and every soft check above still passed.
            let board = byId(app, "chess-board").frame
            let corners = [byId(app, "chess-square-a8"), byId(app, "chess-square-h1")].map(\.frame)
            let topLeft = corners.min { $0.minX + $0.minY < $1.minX + $1.minY } ?? .zero
            let bottomRight = corners.max { $0.minX + $0.minY < $1.minX + $1.minY } ?? .zero
            XCTAssertLessThan(abs(topLeft.minX - board.minX), 3, "the board's first square is not at its left edge")
            XCTAssertLessThan(abs(topLeft.minY - board.minY), 3, "the board's first square is not at its top edge")
            XCTAssertLessThan(abs(bottomRight.maxX - board.maxX), 3, "the board's last square is not at its right edge")
            XCTAssertLessThan(abs(bottomRight.maxY - board.maxY), 3, "the board's last square is not at its bottom edge")
            attach(app, "Showcase — Chess, my move")
            let knight = byId(app, "chess-square-f3")
            if knight.exists {
                knight.tap()
                settle(app, on: byId(app, "chess-square-e5"), seconds: 1)
                soft(byId(app, "chess-square-e5").label.contains("can take"), "the knight's capture is not lit")
                soft(byId(app, "chess-square-g5").label.contains("can move here"), "the knight's move is not lit")
                attach(app, "Showcase — Chess, a piece picked up")
            } else {
                soft(false, "no f3 square to tap")
            }
            back(app)
        } else {
            soft(false, "no chess game to resume")
        }

        let finished = byId(app, "games-room-g_demo_chess_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "chess-finished"), seconds: 2)
            soft(byId(app, "chess-standings").exists, "no result table")
            soft(byId(app, "chess-outcome").label.contains("Checkmate"), "no checkmate sentence")
            attach(app, "Showcase — Chess, finished")
            back(app)
        } else {
            soft(false, "no finished chess")
        }
    }

    /// One Clue: Alex writing a clue for the word everyone but Sam can see,
    /// Alex guessing from the clues that survived, and a finished game of
    /// seven out of ten with every card listed.
    @MainActor func testShowcaseOneClue() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let writing = byId(app, "games-room-g_demo_oneclue")
        if scroll(app, to: writing) {
            writing.tap()
            settle(app, on: byId(app, "oneclue-clues"), seconds: 2)
            soft(byId(app, "oneclue-word").label.contains("lighthouse"), "no word for a clue-giver")
            soft(byId(app, "oneclue-clue-field").exists, "no clue field")
            soft(byId(app, "oneclue-pips").exists, "no row of cards")
            soft(byId(app, "oneclue-waiting").label.contains("you"), "not waiting on Alex")
            attach(app, "Showcase — One Clue, writing a clue")
            back(app)
        } else {
            soft(false, "no One Clue game to resume")
        }

        let guessing = byId(app, "games-room-g_demo_oneclue_guess")
        if scroll(app, to: guessing) {
            guessing.tap()
            settle(app, on: byId(app, "oneclue-guess"), seconds: 2)
            soft(!byId(app, "oneclue-word").exists, "the guesser can see the word")
            soft(byId(app, "oneclue-survivor-p_sam").exists, "no surviving clue")
            soft(byId(app, "oneclue-cancelled-count").label.contains("2"), "no cancelled count")
            soft(byId(app, "oneclue-pass").exists, "no Pass")
            attach(app, "Showcase — One Clue, guessing")
            back(app)
        } else {
            soft(false, "no One Clue guess to resume")
        }

        let finished = byId(app, "games-room-g_demo_oneclue_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "oneclue-finished"), seconds: 2)
            soft(byId(app, "oneclue-standings").exists, "no team table")
            soft(byId(app, "oneclue-cards").exists, "no card list")
            attach(app, "Showcase — One Clue, finished")
            back(app)
        } else {
            soft(false, "no finished One Clue")
        }
    }

    /// Odd Artist Out: Alex's line to draw (the card with the word, the seats in
    /// their inks, the paper lit in Alex's colour), a vote with Alex the fake
    /// (no word on the card), and a reveal where the caught fake named it.
    @MainActor func testShowcaseFakeArtist() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let drawing = byId(app, "games-room-g_demo_fakeartist")
        if scroll(app, to: drawing) {
            drawing.tap()
            settle(app, on: byId(app, "fakeartist-playing"), seconds: 2)
            soft(byId(app, "fakeartist-card").label.contains("lighthouse"), "the artist's card has no word")
            soft(byId(app, "fakeartist-canvas").label.contains("Your turn"), "not Alex's turn to draw")
            soft(byId(app, "fakeartist-seat-p_jo").exists, "no seat for Jo")
            attach(app, "Showcase — Odd Artist Out, my line")
            back(app)
        } else {
            soft(false, "no Odd Artist Out drawing to resume")
        }

        let voting = byId(app, "games-room-g_demo_fakeartist_vote")
        if scroll(app, to: voting) {
            voting.tap()
            settle(app, on: byId(app, "fakeartist-playing"), seconds: 2)
            soft(byId(app, "fakeartist-card").label.contains("fake"), "the fake's card does not say so")
            soft(!byId(app, "fakeartist-card").label.contains("lighthouse"), "the fake was shown the word")
            soft(byId(app, "fakeartist-vote-p_sam").exists, "no vote for Sam")
            attach(app, "Showcase — Odd Artist Out, the vote as the fake")
            back(app)
        } else {
            soft(false, "no Odd Artist Out vote")
        }

        let reveal = byId(app, "games-room-g_demo_fakeartist_reveal")
        if scroll(app, to: reveal) {
            reveal.tap()
            settle(app, on: byId(app, "fakeartist-reveal"), seconds: 2)
            soft(byId(app, "fakeartist-reveal").label.contains("named the word"), "no outcome sentence")
            attach(app, "Showcase — Odd Artist Out, the reveal")
            back(app)
        } else {
            soft(false, "no Odd Artist Out reveal")
        }
    }

    /// Pass the Plate: my plate in round 2 (six cards, the spoon offered,
    /// Sam chosen and Robin still choosing, everybody's table), and a finished
    /// game with the ice cream counted.
    @MainActor func testShowcasePassThePlate() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let playing = byId(app, "games-room-g_demo_plate")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "plate-playing"), seconds: 2)
            soft(byId(app, "plate-hand").exists, "no plate")
            soft(byId(app, "plate-card-41").exists, "no pizza card on my plate")
            soft(byId(app, "plate-spoon").exists, "no spoon button")
            let waiting = byId(app, "plate-waiting")
            soft(waiting.exists && waiting.label.contains("Robin"), "not waiting for Robin")
            soft(byId(app, "plate-seat-p_sam").exists, "no table for Sam")
            // The header is one combined element, so its own identifier carries the pass line.
            let header = byId(app, "plate-header")
            soft(header.exists && header.label.contains("right"), "plates not going right in round 2")
            soft(byId(app, "plate-leave").exists, "no way to leave the game")
            attach(app, "Showcase — Pass the Plate, my plate")
            back(app)
        } else {
            soft(false, "no Pass the Plate game to resume")
        }

        let finished = byId(app, "games-room-g_demo_plate_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "plate-finished"), seconds: 2)
            soft(byId(app, "plate-standings").exists, "no final scores")
            soft(byId(app, "plate-standings-p_alex").label.contains("77"), "Alex's 77 is not shown")
            attach(app, "Showcase — Pass the Plate, finished")
            back(app)
        } else {
            soft(false, "no finished Pass the Plate")
        }
    }

    /// Fireworks: Alex's turn mid-show — the counters, the fireworks, Sam's
    /// and Robin's hands face up, Alex's own face down with what hints said —
    /// then a hint put together for Sam with its cards lit, one of Alex's own
    /// cards picked, and a finished show.
    @MainActor func testShowcaseFireworks() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let playing = byId(app, "games-room-g_demo_fireworks")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "fireworks-playing"), seconds: 2)
            soft(byId(app, "fireworks-headline").label.contains("Your turn"), "not my turn")
            soft(byId(app, "fireworks-stacks").exists, "no fireworks")
            soft(byId(app, "fireworks-hints").exists, "no hint tokens")
            soft(byId(app, "fireworks-hand-p_sam").exists, "no hand for Sam")
            soft(byId(app, "fireworks-my-hand").exists, "no hand of my own")
            soft(byId(app, "fireworks-card-17").label.contains("Red 3"), "Sam's red 3 is not face up")
            soft(!byId(app, "fireworks-mine-0").label.contains("Blue 1"), "my own card is face up")
            soft(byId(app, "fireworks-leave").exists, "no way to leave the show")
            attach(app, "Showcase — Fireworks, my turn")
            let hint = byId(app, "fireworks-hint-p_sam")
            if hint.exists {
                hint.tap()
                let three = byId(app, "fireworks-choice-3")
                settle(app, on: three, seconds: 1)
                three.tap()
                soft(byId(app, "fireworks-card-17").label.contains("points at it"), "the hint does not light the red 3")
                attach(app, "Showcase — Fireworks, a hint for Sam")
                hint.tap()
            } else {
                soft(false, "no Hint button for Sam")
            }
            let card = byId(app, "fireworks-mine-1")
            if scroll(app, to: card) {
                card.tap()
                soft(byId(app, "fireworks-play").isEnabled, "Play is not ready")
                attach(app, "Showcase — Fireworks, a card picked")
            }
            back(app)
        } else {
            soft(false, "no fireworks game to resume")
        }

        let finished = byId(app, "games-room-g_demo_fireworks_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "fireworks-finished"), seconds: 2)
            soft(byId(app, "fireworks-standings").exists, "no team table")
            soft(byId(app, "fireworks-final-score").label.contains("22"), "no team score")
            attach(app, "Showcase — Fireworks, finished")
            back(app)
        } else {
            soft(false, "no finished fireworks")
        }
    }

    /// Azul: Alex's turn in round 3 — the factories, the centre with the
    /// first-player marker, Alex's board and everyone else's — then four red
    /// picked up from a factory with Alex's lines lit and the choices
    /// showing what each would do, and a finished game Sam won.
    @MainActor func testShowcaseAzul() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let playing = byId(app, "games-room-g_demo_azul")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "azul-playing"), seconds: 2)
            soft(byId(app, "azul-headline").label.contains("Your turn"), "not my turn")
            soft(byId(app, "azul-factories").exists, "no factories")
            soft(byId(app, "azul-centre").exists, "no centre")
            soft(byId(app, "azul-centre-marker").exists, "no first-player marker in the centre")
            soft(byId(app, "azul-my-board").exists, "no board of my own")
            soft(byId(app, "azul-board-p_sam").exists, "no board for Sam")
            attach(app, "Showcase — Tile Table, my turn")
            let red = byId(app, "azul-tile-45")
            if red.exists {
                red.tap()
                settle(app, on: byId(app, "azul-choices"), seconds: 1)
                soft(byId(app, "azul-choice-line-0").exists, "line 1 is not offered for red")
                soft(byId(app, "azul-choice-floor").exists, "the floor is not offered")
                soft(byId(app, "azul-line-0").exists, "line 1 is not lit")
                attach(app, "Showcase — Tile Table, red picked")
            } else {
                soft(false, "no red tile in factory 2")
            }
            back(app)
        } else {
            soft(false, "no Tile Table game to resume")
        }

        let finished = byId(app, "games-room-g_demo_azul_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "azul-finished"), seconds: 2)
            soft(byId(app, "azul-standings").exists, "no final scores")
            soft(byId(app, "azul-outcome").exists, "no ending sentence")
            attach(app, "Showcase — Tile Table, finished")
            back(app)
        } else {
            soft(false, "no finished Tile Table")
        }
    }

    /// Codenames: Alex's lobby (Show on TV first, the picks, both sides),
    /// then Alex as red's spymaster — the key on the grid and the clue field,
    /// with a word on the board refused before it is sent — then Alex
    /// guessing for blue with a card lifted, and a finished game red won.
    @MainActor func testShowcaseCodenames() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let lobby = byId(app, "games-room-g_demo_codenames_lobby")
        if scroll(app, to: lobby) {
            lobby.tap()
            settle(app, on: byId(app, "codenames-lobby"), seconds: 2)
            soft(byId(app, "codenames-tv").exists, "no Show on TV in the lobby")
            soft(byId(app, "codenames-mode").label.uppercased().contains("TWO TEAMS"), "the lobby does not say two teams")
            soft(byId(app, "codenames-pick-red").exists, "no red pick")
            soft(byId(app, "codenames-lobby-blue").exists, "no blue side")
            soft(byId(app, "codenames-anywhere").exists, "nobody listed as anywhere")
            attach(app, "Showcase — Spy Words, lobby")
            back(app)
        } else {
            soft(false, "no Spy Words lobby to open")
        }

        let spy = byId(app, "games-room-g_demo_codenames_spy")
        if scroll(app, to: spy) {
            spy.tap()
            settle(app, on: byId(app, "codenames-playing"), seconds: 2)
            soft(byId(app, "codenames-headline").label.contains("Your clue"), "not my clue to give")
            soft(byId(app, "codenames-grid").exists, "no grid")
            soft(byId(app, "codenames-teams").exists, "no teams across the top")
            soft(byId(app, "codenames-key-note").exists, "no note that I can see the key")
            soft(byId(app, "codenames-history").exists, "no clue history")
            attach(app, "Showcase — Spy Words, the spymaster's key")
            let field = byId(app, "codenames-clue-field")
            if scroll(app, to: field) {
                field.tap()
                field.typeText("lanterns")
                settle(app, on: byId(app, "codenames-clue-refusal"), seconds: 1)
                soft(byId(app, "codenames-clue-refusal").label.contains("on the board"), "a word on the board was not refused")
                attach(app, "Showcase — Spy Words, a clue refused")
            } else {
                soft(false, "no clue field")
            }
            back(app)
        } else {
            soft(false, "no Spy Words game as a spymaster")
        }

        let guess = byId(app, "games-room-g_demo_codenames_guess")
        if scroll(app, to: guess) {
            guess.tap()
            settle(app, on: byId(app, "codenames-playing"), seconds: 2)
            soft(byId(app, "codenames-clue").exists, "no clue banner")
            soft(byId(app, "codenames-pass").exists, "no End turn")
            let card = byId(app, "codenames-card-1")
            if card.exists {
                card.tap()
                settle(app, on: byId(app, "codenames-confirm"), seconds: 1)
                attach(app, "Showcase — Spy Words, a card lifted")
            } else {
                soft(false, "no face-down card to lift")
            }
            back(app)
        } else {
            soft(false, "no Spy Words game to guess in")
        }

        let finished = byId(app, "games-room-g_demo_codenames_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "codenames-finished"), seconds: 2)
            soft(byId(app, "codenames-outcome").exists, "no winner's banner")
            soft(byId(app, "codenames-key").exists, "no key at the end")
            soft(byId(app, "codenames-standings").exists, "no teams at the end")
            attach(app, "Showcase — Spy Words, finished")
            back(app)
        } else {
            soft(false, "no finished Spy Words")
        }
    }

    /// Manhunt: Alex hunting — the circle, the other hunters live and Sam at
    /// the last ping, the clocks and Catch — and a finished hunt Robin caught.
    @MainActor func testShowcaseManhunt() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let hunting = byId(app, "games-room-g_demo_manhunt")
        if scroll(app, to: hunting) {
            hunting.tap()
            settle(app, on: byId(app, "manhunt-hunt"), seconds: 3)
            soft(byId(app, "manhunt-map").exists, "no map")
            soft(byId(app, "manhunt-map").label.contains("at the last ping"), "the runner's ping is not on the map")
            soft(byId(app, "manhunt-clock").exists, "no time-left clock")
            soft(byId(app, "manhunt-next-ping").exists, "no next-ping clock")
            soft(byId(app, "manhunt-catch").exists, "no Catch button")
            soft(byId(app, "manhunt-headline").label.contains("Hunt them down"), "not hunting")
            attach(app, "Showcase — Manhunt, hunting")
            back(app)
        } else {
            soft(false, "no manhunt to resume")
        }

        let finished = byId(app, "games-room-g_demo_manhunt_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "manhunt-finished"), seconds: 2)
            soft(byId(app, "manhunt-standings").exists, "no result table")
            soft(byId(app, "manhunt-outcome").label.contains("Robin caught Sam"), "no catch sentence")
            attach(app, "Showcase — Manhunt, finished")
            back(app)
        } else {
            soft(false, "no finished manhunt")
        }
    }

    /// Homestead: Alex's island mid-game (the board, everyone's strip and the
    /// headline), one over days waiting on Alex, and a finished game.
    @MainActor func testShowcaseHomestead() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let playing = byId(app, "games-room-g_demo_homestead")
        if scroll(app, to: playing) {
            playing.tap()
            settle(app, on: byId(app, "homestead-playing"), seconds: 2)
            soft(byId(app, "homestead-board").exists, "no island")
            soft(byId(app, "homestead-strip").exists, "no player strip")
            soft(byId(app, "homestead-headline").exists, "no headline")
            attach(app, "Showcase — Homestead, mid-game")
            back(app)
        } else {
            soft(false, "no Homestead game to resume")
        }

        let overDays = byId(app, "games-room-g_demo_homestead_mine")
        if scroll(app, to: overDays) {
            overDays.tap()
            settle(app, on: byId(app, "homestead-playing"), seconds: 2)
            soft(byId(app, "homestead-deadline").exists, "no deadline for a game over days")
            attach(app, "Showcase — Homestead, over days")
            back(app)
        } else {
            soft(false, "no Homestead game over days")
        }

        let finished = byId(app, "games-room-g_demo_homestead_done")
        if scroll(app, to: finished) {
            finished.tap()
            settle(app, on: byId(app, "homestead-finished"), seconds: 2)
            soft(byId(app, "homestead-outcome").exists, "no outcome")
            attach(app, "Showcase — Homestead, finished")
            back(app)
        } else {
            soft(false, "no finished Homestead")
        }
    }

    /// Hometowns: Alex's hamlet — the top bar, the Wants bar, Bramble's and
    /// Mo's cards and the toolbar over the (demo) map — then Town Hall,
    /// People, Build, the County and parent settings, and a county where Alex
    /// has a town still to found. The forecast card needs the map page's
    /// worker, which a demo does not load.
    @MainActor func testShowcaseHometowns() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let county = byId(app, "games-room-g_demo_hometowns")
        if scroll(app, to: county) {
            county.tap()
            settle(app, on: byId(app, "hometowns-town"), seconds: 2)
            soft(byId(app, "hometowns-money").exists, "no money in the top bar")
            soft(byId(app, "hometowns-people").exists, "no population in the top bar")
            soft(byId(app, "hometowns-want-homes").exists, "no Wants bar")
            soft(byId(app, "hometowns-toolbar").exists, "no toolbar")
            soft(byId(app, "hometowns-advisors").exists, "no advisor cards")
            attach(app, "Showcase — Hometowns, the Town screen")
            for (button, sheet, name) in [("hometowns-toolbar-townhall", "hometowns-townhall", "Town Hall"),
                                          ("hometowns-toolbar-people", "hometowns-people-sheet", "People"),
                                          ("hometowns-toolbar-build", "hometowns-build", "Build"),
                                          ("hometowns-toolbar-county", "hometowns-county", "the County")] {
                byId(app, button).tap()
                settle(app, on: byId(app, sheet), seconds: 2)
                attach(app, "Showcase — Hometowns, \(name)")
                app.buttons["Done"].firstMatch.tap()
            }
            byId(app, "hometowns-menu").tap()
            let parent = app.buttons["Parent settings"].firstMatch
            if parent.waitForExistence(timeout: 2) {
                parent.tap()
                settle(app, on: byId(app, "hometowns-parent"), seconds: 2)
                attach(app, "Showcase — Hometowns, parent settings")
                app.buttons["Done"].firstMatch.tap()
            } else {
                soft(false, "no parent settings for a parent")
            }
            back(app)
        } else {
            soft(false, "no county to resume")
        }

        let founding = byId(app, "games-room-g_demo_hometowns_found")
        if scroll(app, to: founding) {
            founding.tap()
            settle(app, on: byId(app, "hometowns-founding"), seconds: 2)
            soft(byId(app, "hometowns-site-1").exists, "no free site to pick")
            soft(byId(app, "hometowns-name-preview").exists, "no name builder")
            soft(!byId(app, "hometowns-name-type").exists, "a child's seat may not type a name")
            attach(app, "Showcase — Hometowns, founding")
            back(app)
        } else {
            soft(false, "no county to found a town in")
        }
    }

    /// Draw & Guess: Sam's drawing of a boat with Alex guessing — the blanks,
    /// the feed with Alex's own "close!" — then Alex's own turn: the kite, the
    /// palette, widths, Undo and Clear.
    @MainActor func testShowcaseDrawGuess() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let guessing = byId(app, "games-room-g_demo_drawguess")
        if scroll(app, to: guessing) {
            guessing.tap()
            settle(app, on: byId(app, "drawguess-canvas"), seconds: 2)
            soft(byId(app, "drawguess-word").exists, "no blanks")
            soft(byId(app, "drawguess-timer").exists, "no clock")
            soft(byId(app, "drawguess-guess-field").exists, "no guess box")
            soft(byId(app, "drawguess-seat-p_sam").exists, "Sam is not in the strip")
            soft(byId(app, "drawguess-feed").exists, "no feed")
            soft(!byId(app, "drawguess-tools").exists, "a guesser has the drawing tools")
            attach(app, "Showcase — Draw & Guess, guessing")
            back(app)
        } else {
            soft(false, "no Draw & Guess to guess in")
        }

        let drawing = byId(app, "games-room-g_demo_drawguess_mine")
        if scroll(app, to: drawing) {
            drawing.tap()
            settle(app, on: byId(app, "drawguess-canvas"), seconds: 2)
            soft(byId(app, "drawguess-tools").exists, "no drawing tools")
            soft(byId(app, "drawguess-color-white").exists, "no eraser")
            soft(byId(app, "drawguess-undo").exists, "no Undo")
            soft(byId(app, "drawguess-clear").exists, "no Clear")
            soft(!byId(app, "drawguess-guess-field").exists, "the drawer has a guess box")
            attach(app, "Showcase — Draw & Guess, drawing")
            back(app)
        } else {
            soft(false, "no Draw & Guess of mine")
        }
    }

    /// The leaderboard from the Games tab: the week's overall table, a board
    /// per game (Boggle's best with what it was set on, Wordle Race by wins),
    /// then today.
    @MainActor func testShowcaseGameLeaderboard() {
        let app = launch()
        openTab(app, "Games")
        settle(app, on: byId(app, "games-invite-g_demo_invite"))

        let entry = byId(app, "games-leaderboard")
        if scroll(app, to: entry) {
            entry.tap()
            settle(app, on: byId(app, "leaderboard-overall"), seconds: 2)
            soft(byId(app, "leaderboard-window").exists, "no Day / Week / All")
            soft(byId(app, "leaderboard-overall-p_sam").exists, "Sam is not on the overall table")
            soft(byId(app, "leaderboard-game-boggle").exists, "no Boggle board")
            attach(app, "Showcase — Games leaderboard, this week")
            let day = app.segmentedControls.buttons["Day"]
            if day.waitForExistence(timeout: 3) {
                day.tap()
                settle(app, on: byId(app, "leaderboard-overall"), seconds: 2)
                attach(app, "Showcase — Games leaderboard, today")
            } else {
                soft(false, "no Day segment")
            }
            back(app)
        } else {
            soft(false, "no way to the leaderboard from Games")
        }
    }

    // MARK: - A member

    /// A family member given Family and Games and nothing else. Chat, News and
    /// Flows are not disabled or explained — they are not there. Games is in
    /// the tray beside Family, Health and More.
    @MainActor func testShowcaseMemberWithoutChatOrNews() {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo", "-SRDemoMember"]
        app.launch()
        XCTAssertTrue(app.tray.waitForExistence(timeout: 20))
        for tab in ["Health", "Family", "Games", "More"] {
            XCTAssertTrue(app.trayButton(tab).exists, "missing \(tab) in the tray")
        }
        for tab in ["Chat", "News", "Flows"] {
            XCTAssertFalse(app.trayButton(tab).exists, "\(tab) is in a member's tray")
        }
        XCTAssertFalse(app.buttons["today-ask"].exists, "Ask jkai is on Today without chat")
        settle(app)
        attach(app, "Showcase — a member: Today, Health, Family, Games and nothing else")
    }

    // MARK: - Trips

    /// The demo's Rome day, running now: the "Trip today" card on Today,
    /// then the map-led Day screen — the glance over the map, the drawer
    /// half and full, the stages — and one stop.
    @MainActor func testShowcaseTripDay() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let card = byId(app, "home-stop-trip")
        settle(app, on: card)
        attach(app, "Showcase — Today, trip today")
        guard scroll(app, to: card) else { return soft(false, "no trip on Home's line") }
        card.tap()
        settle(app, on: byId(app, "trip-day-map"), seconds: 4)
        attach(app, "Showcase — Trip day")

        pullDrawer(app)
        attach(app, "Showcase — Trip day, drawer half up")
        pullDrawer(app)
        attach(app, "Showcase — Trip day, drawer full")

        // v4: the rest of the day in its four stages; v5: a suggestion waiting
        // in the afternoon, and ideas for a slot.
        let afternoon = byId(app, "trip-stage-afternoon")
        if scroll(app, to: afternoon) {
            settle(app)
            attach(app, "Showcase — Trip day, stages and a suggestion")
            let menu = byId(app, "trip-suggest-menu")
            if scroll(app, to: menu) {
                menu.tap()
                let suggest = app.buttons["Afternoon"].firstMatch
                if suggest.waitForExistence(timeout: 5) { suggest.tap() }
                settle(app, on: byId(app, "trip-idea-take"), seconds: 2)
                attach(app, "Showcase — Trip day, make a suggestion")
            } else {
                soft(false, "no Make a suggestion in the afternoon")
            }
        } else {
            soft(false, "no stage bands on the Day screen")
        }

        // The Borghese gardens: its leg is the taxi.
        let stop = byId(app, "trip-stop-6")
        if scroll(app, to: stop) {
            stop.tap()
            settle(app)
            attach(app, "Showcase — Trip stop, place card")
            let route = byId(app, "trip-place-route")
            if scroll(app, to: route) {
                route.tap()
                settle(app)
                attach(app, "Showcase — Trip stop, by taxi")
            } else {
                soft(false, "no Getting there on the stop")
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
            settle(app, on: byId(app, "trip-day-screen"))
        } else {
            soft(false, "no Borghese row on the Day screen")
        }

        let edit = byId(app, "trip-edit-plan")
        if edit.waitForExistence(timeout: 5) {
            edit.tap()
            settle(app, on: byId(app, "trip-converse"), seconds: 2)
            attach(app, "Showcase — Trip, edit plan")
        } else {
            soft(false, "no Edit plan button")
        }
    }

    /// Day one: the 07:35 from Newcastle landing, the taxi in, bags dropped
    /// before check-in, lunch — and the trip's day timeline and travellers.
    @MainActor func testShowcaseTripArrivalDay() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let card = byId(app, "home-stop-trip")
        settle(app, on: card)
        guard scroll(app, to: card) else { return soft(false, "no trip on Home's line") }
        card.tap()
        settle(app, on: byId(app, "trip-day-screen"))
        guard openAllDays(app) else { return }
        settle(app, on: byId(app, "trip-overview-map"), seconds: 3)
        attach(app, "Showcase — Trip, the whole trip's map and timeline")
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'trip-day-2'")).firstMatch
        guard scroll(app, to: first) else { return soft(false, "no first day row") }
        first.tap()
        settle(app, on: byId(app, "trip-day-map"), seconds: 3)
        attach(app, "Showcase — Trip, arrival day")
        pullDrawer(app)
        app.swipeUp()
        settle(app)
        attach(app, "Showcase — Trip, arrival day, scrolled")
    }

    /// v5: a new trip from the Trips list, by talking to the planner.
    @MainActor func testShowcaseTripNew() {
        let app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let card = byId(app, "home-stop-trip")
        settle(app, on: card)
        guard scroll(app, to: card) else { return soft(false, "no trip on Home's line") }
        card.tap()
        settle(app, on: byId(app, "trip-day-screen"))
        guard openAllDays(app) else { return }
        settle(app)
        // Back from a trip is the trips list.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        settle(app, on: byId(app, "trips-screen"))
        let new = byId(app, "trip-new-button")
        if new.waitForExistence(timeout: 5) {
            new.tap()
            settle(app, on: byId(app, "trip-new"))
            attach(app, "Showcase — New trip")
        } else {
            soft(false, "no New trip button on the Trips list")
        }
    }

    /// Off the plan: a coffee after the Pantheon, the planner's view and
    /// three ways on, at the top of the Day screen.
    @MainActor func testShowcaseTripOffPlan() {
        let app = launch(["-SRDemoOffPlan"])
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let card = byId(app, "home-stop-trip")
        settle(app, on: card)
        guard scroll(app, to: card) else { return soft(false, "no trip on Home's line") }
        card.tap()
        settle(app, on: byId(app, "trip-offplan"), seconds: 3)
        attach(app, "Showcase — Trip, off the plan")
        // A way on, shown on the map over the plan as it stands.
        let choice = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'trip-offplan-day:' OR identifier BEGINSWITH 'trip-offplan-trip:'"))
            .firstMatch
        guard choice.waitForExistence(timeout: 10) else { return soft(false, "no off-plan choice") }
        choice.tap()
        settle(app, on: byId(app, "trip-preview"), seconds: 3)
        attach(app, "Showcase — Trip, a way on shown on the map")
    }

    /// v8 — propose, research, ask: every new trip screen, photographed so
    /// each is judged on a screen before it ships (plan §5.5). The start flow,
    /// its research and the shapes; the planning home with a question, a
    /// proposal, a swap, a comparison and what changed; and the day.
    ///
    /// The screens are found by the identifiers the planning batch gives them
    /// (`trips.start`, `trips.start.research`, `trips.shapes`,
    /// `trip.planningHome`, `trip.question.card`, `trip.proposal.card`,
    /// `trip.swap`, `trip.compare`, `trip.changes`). Each part starts from a
    /// fresh launch and every lookup is soft: what is found is photographed,
    /// what is not is noted, and the run never fails on a missing screen.
    @MainActor func testShowcaseTrips() {
        // 1. Starting a trip: the guided start, its research, the shapes.
        var app = launch()
        if openTripsList(app) {
            let new = byId(app, "trip-new-button")
            if new.waitForExistence(timeout: 5) {
                new.tap()
                if reach(app, "trips.start") {
                    attach(app, "Showcase — Trips v8, start a trip")
                    advanceStart(app)
                    if reach(app, "trips.start.research", seconds: 10) {
                        attach(app, "Showcase — Trips v8, researching")
                    }
                    if reach(app, "trips.shapes", seconds: 20) {
                        attach(app, "Showcase — Trips v8, choose a shape")
                        app.swipeLeft()
                        settle(app)
                        attach(app, "Showcase — Trips v8, choose a shape, the second")
                    }
                }
            } else {
                soft(false, "no New trip button on the Trips list")
            }
        }

        // 2. Planning before you go.
        app = launch()
        if openTripsList(app), openPlanningHome(app) {
            attach(app, "Showcase — Trips v8, planning home")

            let question = byId(app, "trip.question.card")
            if scroll(app, to: question) {
                settle(app)
                attach(app, "Showcase — Trips v8, a quick question")
            } else {
                soft(false, "no question card on the planning home")
            }

            let proposal = byId(app, "trip.proposal.card")
            if scroll(app, to: proposal) {
                settle(app)
                attach(app, "Showcase — Trips v8, a proposal")
            } else {
                soft(false, "no proposal card on the planning home")
            }

            // What changed: on the page already, or after answering the
            // question with its first answer.
            let changes = byId(app, "trip.changes")
            if !scroll(app, to: changes, swipes: 4), scroll(app, to: question, swipes: 4) {
                let answer = question.buttons.firstMatch
                if answer.exists { answer.tap() }
            }
            if changes.waitForExistence(timeout: 8) || scroll(app, to: changes, swipes: 4) {
                settle(app)
                attach(app, "Showcase — Trips v8, what changed")
            } else {
                soft(false, "no What changed card")
            }
        }

        // 3. Swap a stop, then compare two of its alternatives.
        app = launch()
        if openTripsList(app), openPlanningHome(app) {
            if tapFirst(app, ids: ["trip.swap.open", "trip.stop.swap", "trip.proposal.swap"], labels: ["Swap", "Swap a stop", "Swap it"]),
               reach(app, "trip.swap") {
                attach(app, "Showcase — Trips v8, swap a stop")
                if tapFirst(app, ids: ["trip.compare.open", "trip.swap.compare"], labels: ["Compare"]), reach(app, "trip.compare") {
                    attach(app, "Showcase — Trips v8, compare two")
                }
            } else {
                soft(false, "no way into a swap from the planning home")
            }
        }

        // 4. The day itself, as the trip runs.
        app = launch()
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let card = byId(app, "home-stop-trip")
        settle(app, on: card)
        if scroll(app, to: card) {
            card.tap()
            settle(app, on: byId(app, "trip-day-map"), seconds: 4)
            attach(app, "Showcase — Trips v8, the day")
        } else {
            soft(false, "no trip on Home's line")
        }
    }

    // MARK: - Helpers

    /// Whether an element with this identifier turns up within `seconds`,
    /// noted softly when it does not.
    @MainActor private func reach(_ app: XCUIApplication, _ id: String, seconds: TimeInterval = 15) -> Bool {
        let element = byId(app, id)
        guard element.waitForExistence(timeout: seconds) else {
            soft(false, "no \(id)")
            return false
        }
        settle(app, seconds: 1.5)
        return true
    }

    /// The Trips list: from the hub's Trips door, else through today's trip
    /// (its ••• → All days → back).
    @MainActor private func openTripsList(_ app: XCUIApplication) -> Bool {
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        let list = byId(app, "trips-screen")
        if app.openTab("Trips", timeout: 10), list.waitForExistence(timeout: 10) {
            settle(app)
            return true
        }
        let card = byId(app, "home-stop-trip")
        guard scroll(app, to: card) else {
            soft(false, "no way to the Trips list")
            return false
        }
        card.tap()
        settle(app, on: byId(app, "trip-day-screen"))
        guard openAllDays(app) else { return false }
        settle(app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        guard list.waitForExistence(timeout: 10) else {
            soft(false, "no Trips list")
            return false
        }
        settle(app)
        return true
    }

    /// The first trip on the list whose page is the planning home — the demo's
    /// trip still to come.
    @MainActor private func openPlanningHome(_ app: XCUIApplication) -> Bool {
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'trip-row-'"))
        let count = min(rows.count, 4)
        for index in 0..<count {
            let row = rows.element(boundBy: index)
            guard scroll(app, to: row, swipes: 3) else { continue }
            row.tap()
            if byId(app, "trip.planningHome").waitForExistence(timeout: 8) {
                settle(app, seconds: 2)
                return true
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
            settle(app, on: byId(app, "trips-screen"))
        }
        soft(false, "no trip opened on its planning home")
        return false
    }

    /// Through the guided start's steps until its research shows: whichever
    /// of the usual ways on is there.
    @MainActor private func advanceStart(_ app: XCUIApplication) {
        for _ in 0..<6 {
            if byId(app, "trips.start.research").exists || byId(app, "trips.shapes").exists { return }
            guard tapFirst(app, ids: ["trips.start.next", "trips.start.go", "trips.start.continue", "trips.start.plan"],
                           labels: ["Next", "Continue", "Start planning", "Plan it"]) else { return }
            settle(app, seconds: 1)
        }
    }

    /// Taps the first of these that is on screen, by identifier then by label.
    @MainActor private func tapFirst(_ app: XCUIApplication, ids: [String], labels: [String]) -> Bool {
        for id in ids {
            let element = byId(app, id)
            if element.exists && element.isHittable { element.tap(); return true }
        }
        for label in labels {
            let button = app.buttons[label].firstMatch
            if button.exists && button.isHittable { button.tap(); return true }
        }
        return false
    }

    /// From the Day screen to the whole trip, by its ••• menu.
    @MainActor private func openAllDays(_ app: XCUIApplication) -> Bool {
        let more = byId(app, "trip-more")
        guard more.waitForExistence(timeout: 10) else { soft(false, "no ••• menu on the day"); return false }
        more.tap()
        let all = byId(app, "trip-all-days")
        guard all.waitForExistence(timeout: 5) else { soft(false, "no All days in the menu"); return false }
        all.tap()
        return true
    }

    /// Pull the Day screen's drawer up a step (glance → half → full).
    @MainActor private func pullDrawer(_ app: XCUIApplication, times: Int = 1) {
        let grabber = byId(app, "trip-drawer-grabber")
        guard grabber.waitForExistence(timeout: 10) else { return soft(false, "no drawer grabber") }
        for _ in 0..<times {
            grabber.tap()
            settle(app, seconds: 1)
        }
    }

    /// `zone` is where the phone is, for what goes by its own clock.
    @MainActor private func launch(_ extra: [String] = [], zone: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SRDemo"] + extra
        if let zone { app.launchEnvironment["TZ"] = zone }
        app.launch()
        return app
    }

    /// More → Wildmind. False (with a soft miss) when the page did not open.
    @MainActor private func openWildmind(_ app: XCUIApplication) -> Bool {
        soft(app.tray.waitForExistence(timeout: 20), "no Home tab")
        openTab(app, "More")
        settle(app, on: byId(app, "more-screen"))
        let tile = byId(app, "more-wildmind")
        guard scroll(app, to: tile) else {
            soft(false, "no Wildmind card in More")
            return false
        }
        tile.tap()
        settle(app, on: byId(app, "wildmind-screen"), seconds: 2)
        return true
    }

    /// Back out of a room to the Games tab.
    @MainActor private func back(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        // On the Games root the bar's first button is the house, not a Back.
        if back.waitForExistence(timeout: 5), !["open-hub", "open-home"].contains(back.identifier) { back.tap() }
        settle(app, on: byId(app, "games-screen"))
    }

    @MainActor private func openTab(_ app: XCUIApplication, _ name: String) {
        soft(app.openTab(name), "no \(name) tab")
    }

    @MainActor private func thread(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)["thread-\(id)"].firstMatch
    }

    @MainActor private func byId(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor private func newsRow(_ app: XCUIApplication, _ key: String) -> XCUIElement {
        app.descendants(matching: .any)["news-row-\(key)"].firstMatch
    }

    /// Wait for a landmark if there is one, then a beat for animations and
    /// fonts. Never fails the test — the shot is taken regardless.
    @MainActor private func settle(_ app: XCUIApplication, on landmark: XCUIElement? = nil, seconds: TimeInterval = 1.5) {
        if let landmark {
            soft(landmark.waitForExistence(timeout: 15), "a landmark did not appear")
        }
        let pause = expectation(description: "settle")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { pause.fulfill() }
        wait(for: [pause], timeout: seconds + 5)
    }

    /// Record a miss without stopping the method.
    private func soft(_ condition: Bool, _ note: String) {
        guard !condition else { return }
        XCTContext.runActivity(named: "Soft miss: \(note)") { _ in }
    }

    /// Down the page first, then back up it: an element above a card the
    /// test has already scrolled to (a Games room above the game cards) is
    /// found on the way back.
    @MainActor private func scroll(_ app: XCUIApplication, to element: XCUIElement, swipes: Int = 8) -> Bool {
        if element.waitForExistence(timeout: 10), element.isHittable { return true }
        for _ in 0..<swipes {
            if element.exists && element.isHittable { return true }
            app.swipeUp()
        }
        for _ in 0..<swipes {
            if element.exists && element.isHittable { return true }
            app.swipeDown()
        }
        return element.exists && element.isHittable
    }

    @MainActor private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
