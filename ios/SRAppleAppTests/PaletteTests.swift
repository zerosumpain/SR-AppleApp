import XCTest
import SwiftUI
@testable import SRAppleApp

/// The reader's palettes: every look holds the floors Prism was measured to,
/// whatever the reader re-picks stays readable, the choice survives the round
/// trip through storage, and the widgets and the wrist get it.
///
/// Pure arithmetic on hex values, so it measures the palette as designed —
/// not whichever one this simulator's last run happened to leave chosen. What
/// each colour becomes on the page it is drawn on is `LookTests`, which runs
/// on Linux too.
final class PaletteTests: XCTestCase {

    /// Every look on offer, Daylight at each part of its day, and Daylight as
    /// the widgets have it.
    private let everyLook: [SRPalette] = SRPalette.presets + SRDayPhase.allCases.map(SRLooks.daylight) + [SRLooks.still]

    private func ratio(_ a: UInt32, _ b: UInt32) -> Double { SRRGB.contrast(a, b) }

    private func label(_ palette: SRPalette, _ what: String, _ value: Double) -> String {
        "\(palette.name): \(what) measures \(String(format: "%.2f", value)):1"
    }

    // MARK: - Every look

    func testEveryReadingTokenClearsAAOnBothGroundsInBothModes() {
        for p in everyLook {
            let tokens: [(String, SRTone)] = [
                ("ink", p.ink), ("inkSecondary", p.inkSecondary), ("accent", p.accent), ("accentInk", p.accentInk),
                ("good", p.good), ("warn", p.warn), ("error", p.error),
            ]
            for (name, tone) in tokens {
                for (ground, groundName) in [(p.paper, "paper"), (p.surface, "surface")] {
                    let light = ratio(tone.light, ground.light), dark = ratio(tone.dark, ground.dark)
                    XCTAssertGreaterThanOrEqual(light, 4.5, label(p, "\(name) on \(groundName) (light)", light))
                    XCTAssertGreaterThanOrEqual(dark, 4.5, label(p, "\(name) on \(groundName) (dark)", dark))
                }
            }
        }
    }

    func testMutedInkClearsAAAndGhostInkStaysDecoration() {
        for p in everyLook {
            for (ink, paper, mode) in [(p.ink.light, p.paper.light, "light"), (p.ink.dark, p.paper.dark, "dark")] {
                let muted = ratio(SRRGB.mix(ink, paper, 0.65), paper)
                XCTAssertGreaterThanOrEqual(muted, 4.5, label(p, "inkMuted (\(mode))", muted))
            }
            let ghost = ratio(SRRGB.mix(p.ink.light, p.paper.light, 0.45), p.paper.light)
            XCTAssertTrue((2.6...3.2).contains(ghost), label(p, "inkGhost", ghost))
        }
    }

    func testPaperTypeReadsOnTheInvertingFills() {
        for p in everyLook {
            for (fill, name) in [(p.ink, "ink"), (p.accentDeep, "accentDeep")] {
                let light = ratio(p.paper.light, fill.light), dark = ratio(p.paper.dark, fill.dark)
                XCTAssertGreaterThanOrEqual(light, 4.5, label(p, "paper on \(name) (light)", light))
                XCTAssertGreaterThanOrEqual(dark, 4.5, label(p, "paper on \(name) (dark)", dark))
            }
            let white = ratio(SRRGB.white, p.accentDeep.light)
            XCTAssertGreaterThanOrEqual(white, 4.5, label(p, "white on accentDeep", white))
        }
    }

    func testTheBandsPartnersReadOnTheBand() {
        // The band is the light ink in both modes; its partners are the dark
        // mode's tokens.
        for p in everyLook {
            for (name, tone) in [("accent", p.accent), ("accentInk", p.accentInk), ("good", p.good), ("error", p.error)] {
                let value = ratio(tone.dark, p.ink.light)
                XCTAssertGreaterThanOrEqual(value, 4.5, label(p, "\(name)OnDark on the band", value))
            }
        }
    }

    func testTileTypeHoldsThreeToOneMidFill() {
        for p in everyLook {
            for key in SR.HueKey.allCases {
                let hue = p.hue(key)
                let value = ratio(hue.onFill, SRRGB.mix(hue.base, hue.glow, 0.5))
                XCTAssertGreaterThanOrEqual(value, 3, label(p, "type on the \(key.rawValue) tile", value))
            }
        }
    }

    func testEveryPresetIsComplete() {
        XCTAssertEqual(Set(SRPalette.presets.map(\.id)).count, SRPalette.presets.count)
        XCTAssertEqual(SRPalette.presets.first?.id, SRLooks.daylightID, "Daylight is the default and comes first")
        for p in SRPalette.presets {
            XCTAssertEqual(Set(p.hues.keys), Set(SR.HueKey.allCases), "\(p.name) is missing a hue")
            XCTAssertEqual(p.people.count, 8, "\(p.name) needs a colour for each of eight people")
            XCTAssertEqual(Set(p.people).count, 8, "\(p.name) gives two people one colour")
            XCTAssertEqual(p.iconGround.count, 4)
        }
        // The primary icon is Prism's; every other look has its own.
        XCTAssertNil(SRPalette.prism.icon)
        let alternates = SRPalette.presets.compactMap(\.icon)
        XCTAssertEqual(alternates.count, SRPalette.presets.count - 1)
        XCTAssertEqual(Set(alternates).count, alternates.count)
    }

    func testEveryAlternateIconShipsInTheBundle() {
        // actool writes the alternates into Info.plist from the asset catalogue
        // (`ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`). A palette whose
        // icon is not here would ask iOS for an icon that does not exist.
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let shipped = (icons?["CFBundleAlternateIcons"] as? [String: Any]).map { Set($0.keys) } ?? []
        for icon in SRPalette.presets.compactMap(\.icon) {
            XCTAssertTrue(shipped.contains(icon), "\(icon) is not in the bundle's alternate icons: \(shipped.sorted())")
        }
    }

    func testEveryPaletteIsOffered() {
        // The first six, the eight added on 2026-10-27 and the five looks of
        // 2026-12-22. A stored choice names its preset by id, so an id that
        // went missing would quietly send that reader back to Daylight.
        let ids = SRPalette.presets.map(\.id)
        let expected = ["prism", "sherbet", "ocean", "sunset", "meadow", "classic",
                        "candy", "citrus", "berry", "lavender", "arctic", "forest", "terracotta", "graphite",
                        "daylight", "posters", "ember", "aurora", "signal"]
        XCTAssertGreaterThanOrEqual(ids.count, expected.count)
        for id in expected {
            XCTAssertTrue(ids.contains(id), "\(id) is not offered")
            XCTAssertEqual(SRPalette.preset(id).id, id)
        }
    }

    // MARK: - The reader's own colours

    func testAPickedAccentIsMadeLegibleEitherWay() {
        // Too pale for the light page, too deep for the dark one.
        for picked: UInt32 in [0xFFFF66, 0x000033, 0x7FFFD4, 0xFF00FF] {
            for p in SRPalette.presets {
                let (accent, deep) = SRPalette.derivedAccent(picked, in: p)
                XCTAssertGreaterThanOrEqual(ratio(accent.light, p.paper.light), 4.5, "\(p.name) \(String(picked, radix: 16)) light")
                XCTAssertGreaterThanOrEqual(ratio(accent.light, p.surface.light), 4.5)
                XCTAssertGreaterThanOrEqual(ratio(accent.dark, p.paper.dark), 4.5, "\(p.name) \(String(picked, radix: 16)) dark")
                XCTAssertGreaterThanOrEqual(ratio(accent.dark, p.surface.dark), 4.5)
                XCTAssertGreaterThanOrEqual(ratio(accent.dark, p.ink.light), 4.5, "on the band")
                XCTAssertGreaterThanOrEqual(ratio(SRRGB.white, deep.light), 4.5)
                XCTAssertGreaterThanOrEqual(ratio(p.paper.light, deep.light), 4.5)
            }
        }
    }

    func testAnAccentThatAlreadyReadsIsLeftAlone() {
        let (accent, _) = SRPalette.derivedAccent(0x5233F0, in: .prism)
        XCTAssertEqual(accent.light, 0x5233F0)
    }

    func testAPickedHueChoosesItsOwnType() {
        let yellow = SRHueSpec.from(0xFFE600, ink: 0x15123A)
        XCTAssertEqual(yellow.onFill, 0x15123A, "white on yellow fails")
        let navy = SRHueSpec.from(0x1E2A78, ink: 0x15123A)
        XCTAssertEqual(navy.onFill, SRRGB.white)
        XCTAssertEqual(navy.base, 0x1E2A78)
    }

    func testPicksBelongToTheirPreset() {
        var choice = SRPaletteChoice()
        choice.preset = "ocean"
        choice.pick(.family, 0x123456)
        XCTAssertEqual(SRPalette.resolve(choice).hue(.family).base, 0x123456)
        choice.preset = "prism"
        XCTAssertEqual(SRPalette.resolve(choice).hue(.family).base, SRPalette.prism.hue(.family).base,
                       "a colour picked on Ocean leaked into Prism")
        choice.preset = "ocean"
        XCTAssertTrue(choice.customised)
        choice.resetCurrent()
        XCTAssertFalse(choice.customised)
        XCTAssertEqual(SRPalette.resolve(choice), SRPalette.ocean)
    }

    func testUnpickingAHueRemovesIt() {
        var choice = SRPaletteChoice()
        choice.pick(.steps, 0xABCDEF)
        choice.pick(.steps, nil)
        XCTAssertFalse(choice.customised)
        XCTAssertNil(choice.hues[SRLooks.daylightID])
    }

    // MARK: - Storage

    func testTheChoiceSurvivesTheRoundTrip() {
        var choice = SRPaletteChoice()
        choice.preset = "sunset"
        choice.pick(.trips, 0x00FF00)
        choice.accent["sunset"] = 0x112233
        choice.glow = .soft
        choice.iconFollows = false
        XCTAssertEqual(SRPaletteChoice.decode(choice.raw), choice)
    }

    func testAnythingUnreadableIsWhatANewPhoneWears() {
        XCTAssertEqual(SRPaletteChoice.decode(nil), SRPaletteChoice())
        XCTAssertEqual(SRPaletteChoice.decode("not json"), SRPaletteChoice())
        // A field from a later build is ignored, not fatal.
        let later = SRPaletteChoice.decode(#"{"preset":"ocean","glow":"neon","future":1}"#)
        XCTAssertEqual(later.preset, "ocean")
        XCTAssertEqual(later.glow, .vivid)
        // A preset this build does not have resolves to Daylight.
        var gone = SRPaletteChoice()
        gone.preset = "retired"
        XCTAssertEqual(SRPalette.resolve(gone).id, SRLooks.daylightID)
    }

    func testAPickedColourComesBackAsTheSameHex() {
        for hex: UInt32 in [0x000000, 0xFFFFFF, 0x5233F0, 0xE85D00] {
            XCTAssertEqual(SRRGB.hex(of: SRRGB.color(hex)), hex)
        }
    }

    // MARK: - Paint and the widgets

    func testPaintIsThePalette() {
        let paint = SRPaint(SRPalette.ocean)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(paint.accent).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(Int(round(r * 255)) << 16 | Int(round(g * 255)) << 8 | Int(round(b * 255)), 0x0B5FD6)
        UIColor(paint.accent).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(Int(round(r * 255)) << 16 | Int(round(g * 255)) << 8 | Int(round(b * 255)), 0x6CB2FF)
        XCTAssertEqual(paint.people.count, 8)
    }

    private func hex(_ colour: Color, _ style: UIUserInterfaceStyle) -> UInt32 {
        SRRGB.hex(of: Color(uiColor: UIColor(colour).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))))
    }

    /// Drawn on the page a hue is the one worked out for that page; filled, it
    /// is the palette's own.
    func testPaintDrawsWithWhatReads() {
        for look in everyLook {
            let paint = SRPaint(look), light = SRInks(look, dark: false), dark = SRInks(look, dark: true)
            for key in SR.HueKey.allCases {
                let hue = paint.hue(key)
                XCTAssertEqual(hex(hue.onPage, .light), light.hues[key]?.onPage, "\(look.name) \(key.rawValue)")
                XCTAssertEqual(hex(hue.onPage, .dark), dark.hues[key]?.onPage, "\(look.name) \(key.rawValue)")
                XCTAssertEqual(hex(hue.base, .dark), look.hue(key).base)
                // The ink band is dark in both modes.
                XCTAssertEqual(hex(hue.onBand, .light), hex(hue.onBand, .dark))
                XCTAssertGreaterThanOrEqual(ratio(hex(hue.onBand, .light), look.ink.light), 3, "\(look.name) \(key.rawValue) on the band")
            }
            XCTAssertEqual(hex(paint.accent, .dark), dark.accent)
            XCTAssertEqual(paint.rings.count, 3, look.name)
        }
    }

    /// On a poster, what means something keeps its colour and a feature's hue
    /// gives way to the poster's own.
    func testAPosterKeepsTheColoursThatMeanSomething() throws {
        let paint = SRPaint.current
        for colour in [SR.ink, SR.accent, SR.good, SR.warn, SR.error] { XCTAssertTrue(paint.means(colour)) }
        for hue in [SR.Hue.trips, .family, .steps] { XCTAssertFalse(paint.means(hue.onPage)) }

        let posters = SRPaint(SRLooks.posters)
        XCTAssertTrue(posters.isPosters && posters.isFlat)
        let first = try XCTUnwrap(posters.poster(0, on: .home, dark: true))
        XCTAssertEqual(first.scheme, .dark)
        XCTAssertEqual(first.drawn(SR.warn), SR.warn)
        XCTAssertEqual(first.drawn(SR.Hue.trips.onPage), first.mark)
        XCTAssertEqual(posters.poster(99, on: .home, dark: true)?.poster, SRLooks.posters.posters(on: .home, dark: true).last)
        XCTAssertNil(SRPaint(SRPalette.ocean).poster(0, on: .home, dark: true), "only Posters has any")
        XCTAssertFalse(SRPaint(SRPalette.ocean).isFlat)
    }

    /// A page pulled past either end shows its first poster above it and its
    /// last below, and nothing between two that meet.
    @MainActor func testThePostersRunOnPastThePage() throws {
        let paint = SRPaint(SRLooks.posters)
        let first = try XCTUnwrap(paint.poster(0, on: .home, dark: true)), second = try XCTUnwrap(paint.poster(1, on: .home, dark: true))
        let wall = SRPosterWall(pieces: [.init(top: 0, ink: first), .init(top: 120.4, ink: second)], size: CGSize(width: 40, height: 200))
        let image = try XCTUnwrap(ImageRenderer(content: wall.padding(.vertical, 300)).cgImage)
        XCTAssertEqual(image.height, 800)
        for y in [2, 299, 300, 418] { try assertPixel(image, 20, y, is: first.poster.ground) }
        for y in [422, 499, 500, 797] { try assertPixel(image, 20, y, is: second.poster.ground) }
    }

    /// A card in a flat look is one colour with a line round it, and nothing
    /// under it. Glass had a shadow, which a list row cut off square.
    @MainActor func testAFlatLooksCardCastsNothing() throws {
        let was = SRPaint.current
        defer { SRPaint.current = was }
        for look in [SRLooks.posters, SRLooks.signal] {
            SRPaint.current = SRPaint(look)
            let page: UInt32 = 0x7DB8C2
            let card = Color.clear.frame(width: 60, height: 40).srGlass(.paper, in: Rectangle()).padding(20)
                .background(Color(hex: page)).environment(\.colorScheme, .light)
            let image = try XCTUnwrap(ImageRenderer(content: card).cgImage)
            try assertPixel(image, 50, 40, is: look.lifted(dark: false))
            for y in [2, 16, 63, 77] { try assertPixel(image, 50, y, is: page) }
        }
    }

    /// So is a widget's ground, which has only the look's palette to go by.
    @MainActor func testAFlatLooksWidgetIsFlat() throws {
        for look in [SRLooks.posters, SRLooks.signal] {
            let hue = look.widget.steps
            let image = try XCTUnwrap(ImageRenderer(content: FamilyWidgetGround(hue: hue).frame(width: 60, height: 60)).cgImage)
            for at in [2, 30, 57] { try assertPixel(image, at, at, is: hue.base) }
        }
    }

    private func assertPixel(_ image: CGImage, _ x: Int, _ y: Int, is wanted: UInt32, line: UInt = #line) throws {
        let one = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        for (got, want) in zip(bytes, [wanted >> 16, (wanted >> 8) & 0xFF, wanted & 0xFF, 0xFF]) {
            XCTAssertLessThanOrEqual(abs(Int(got) - Int(want)), 2, "at \(x), \(y)", line: line)
        }
    }

    /// Signal keeps amber for what is waiting, and the activity rings are not:
    /// their row, and the line beside it, are grey like any other feature's.
    @MainActor func testSignalsRingsAreNotAmber() {
        let was = SRPaint.current
        defer { SRPaint.current = was }
        SRPaint.current = SRPaint(SRLooks.signal)
        for style in [UIUserInterfaceStyle.light, .dark] {
            XCTAssertEqual(hex(SR.Hue.rings.onPage, style), hex(SR.Hue.health.onPage, style))
            XCTAssertNotEqual(hex(SR.Hue.rings.onPage, style), hex(SR.Hue.move.onPage, style))
        }
        var choice = SRPaletteChoice()
        choice.preset = "signal"
        choice.pick(.move, 0x1B7F5C)
        for paint in [SRPaint(choice), SRPaint(SRLooks.ember)] {
            SRPaint.current = paint
            XCTAssertEqual(hex(SR.Hue.rings.onPage, .dark), hex(SR.Hue.move.onPage, .dark))
        }
    }

    /// Type on a token is the page's own colour; on a game's fixed one, white.
    func testTypeOnAFill() {
        for fill in [SR.accent, SR.accentInk, SR.good, SR.warn, SR.error] { XCTAssertEqual(SR.on(fill), SR.paper) }
        XCTAssertEqual(SR.on(Color(hex: 0x1D4ED8)), .white)
    }

    /// The hour changes the page, and never what is left for a widget.
    func testDaylightTurnsAndTheWidgetsDoNot() {
        let choice = SRPaletteChoice()
        let papers = SRDayPhase.allCases.map { hex(SRPaint(choice, phase: $0).paper, .light) }
        XCTAssertEqual(Set(papers).count, 4)
        for phase in SRDayPhase.allCases {
            XCTAssertEqual(SRPaint(choice, phase: phase).still.widget, SRWidgetPalette.daylight)
            XCTAssertEqual(SRPaint(choice, phase: phase).still.watch, WatchPalette.daylight)
        }
    }

    /// Daylight builds every screen again when it turns, so it waits until
    /// nothing would be lost by that.
    @MainActor func testDaylightWaitsForAPageNobodyIsInTheMiddleOf() {
        let router = Router()
        XCTAssertTrue(router.onFirstPages)
        router.sheet = .settings
        XCTAssertFalse(router.onFirstPages)
        XCTAssertFalse(router.atRest)
        router.sheet = nil
        router.games.append("a game half played")
        XCTAssertFalse(router.onFirstPages)
        XCTAssertFalse(router.atRest)
    }

    func testTheWidgetsGetThePalettesHues() {
        let widget = SRPalette.sunset.widget
        XCTAssertEqual(widget.steps, SRPalette.sunset.hue(.steps))
        XCTAssertEqual(widget.tasks, SRPalette.sunset.hue(.tasks))
        XCTAssertEqual(widget.family, SRPalette.sunset.hue(.family))
        XCTAssertEqual(widget.trips, SRPalette.sunset.hue(.trips))
        XCTAssertEqual(widget.gamesHue, SRPalette.sunset.hue(.games))
        XCTAssertEqual(widget.healthHue, SRPalette.sunset.hue(.health))
        XCTAssertEqual(widget.people, SRPalette.sunset.people)
        XCTAssertEqual(widget.person(1), SRPalette.sunset.people[1])
        XCTAssertEqual(widget.person(SRPalette.sunset.people.count), SRPalette.sunset.people[0], "slots wrap round")
        // The extension's fallback is what a new phone wears, exactly; and what
        // fills the gaps in an old one is Prism's.
        XCTAssertEqual(SRWidgetPalette.daylight, SRLooks.still.widget)
        XCTAssertEqual(SRWidgetPalette.prism, SRPalette.prism.widget)
    }

    /// A palette left on the shelf before the glance widgets reads, and
    /// paints their hues and circles in Prism's.
    func testAWidgetPaletteFromBeforeTheGlanceWidgetsStillReads() throws {
        var old = SRPalette.meadow.widget
        old.games = nil
        old.health = nil
        old.people = nil
        let decoded = try JSONDecoder().decode(SRWidgetPalette.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(decoded.steps, SRPalette.meadow.widget.steps)
        XCTAssertEqual(decoded.gamesHue, SRWidgetPalette.prism.gamesHue)
        XCTAssertEqual(decoded.healthHue, SRWidgetPalette.prism.healthHue)
        XCTAssertEqual(decoded.person(0), SRWidgetPalette.prismPeople[0])
    }

    func testTheWidgetPaletteRoundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(SRPalette.meadow.widget)
        XCTAssertEqual(try JSONDecoder().decode(SRWidgetPalette.self, from: data), SRPalette.meadow.widget)
    }

    // MARK: - The sheet

    func testTheSheetOffersOnlyTheColoursThisPersonSees() {
        let member = SRPaletteSheet.keys(access: AppAccess(family: true), sitePaired: false)
        // With the Travel kit withdrawn, a member with no trips board has no
        // tile in the trips hue, so no Trips colour is offered.
        XCTAssertEqual(member, [.family, .health, .move])
        let owner = SRPaletteSheet.keys(access: .everything, sitePaired: true)
        XCTAssertEqual(owner.first, .family)
        XCTAssertTrue(owner.contains(.alerts))
        XCTAssertTrue(owner.contains(.daydream))
        XCTAssertEqual(Set(owner).count, owner.count, "a hue listed twice")
    }

    func testTheSheetSaysWhatAColourWillDo() {
        let plain = SRPaletteSheet.wheelNote(SRPalette.ocean)
        XCTAssertNotEqual(SRPaletteSheet.wheelNote(SRLooks.posters), plain, "a poster draws its own marks")
        XCTAssertNotEqual(SRPaletteSheet.wheelNote(SRLooks.signal), plain, "Signal is grey")
        XCTAssertEqual(SRPaletteSheet.wheelNote(SRLooks.daylight(.night)), plain)
    }
}
