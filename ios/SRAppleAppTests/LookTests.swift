import Foundation
import XCTest
@testable import SRAppleApp

/// Every look, light and dark, held to what it is drawn on. Runs on Linux too
/// (`scripts/home-check.sh`): the palettes are values, and so is this.
final class LookTests: XCTestCase {
    /// Every palette on offer, and Daylight at each part of its day.
    private var looks: [(name: String, palette: SRPalette)] {
        SRPalette.presets.filter { $0.id != SRLooks.daylightID }.map { ($0.name, $0) }
            + SRDayPhase.allCases.map { ("Daylight, \($0.title)", SRLooks.daylight($0)) }
    }

    private func assert(_ what: String, _ colour: UInt32, on grounds: [UInt32], reads floor: Double, file: StaticString = #filePath, line: UInt = #line) {
        for ground in grounds {
            let ratio = SRRGB.contrast(colour, ground)
            XCTAssertGreaterThanOrEqual(ratio, floor, "\(what): \(hex(colour)) on \(hex(ground)) measures \(String(format: "%.2f", ratio)):1", file: file, line: line)
        }
    }

    private func hex(_ value: UInt32) -> String { String(format: "%06X", value) }

    // MARK: - Reading

    /// The words and the meanings, on the paper, a card, the sky, where the
    /// light falls, and every poster that carries them.
    func testEveryWordReadsOnEveryGround() {
        for (name, look) in looks {
            for dark in [false, true] {
                let mode = "\(name) \(dark ? "dark" : "light")", inks = SRInks(look, dark: dark)
                let grounds = look.grounds(dark: dark) + look.wallGrounds(dark: dark)
                assert("\(mode) ink", look.ink.at(dark: dark), on: grounds, reads: 4.5)
                assert("\(mode) second ink", look.inkSecondary.at(dark: dark), on: grounds, reads: 4.5)
                for (word, colour) in [("accent", inks.accent), ("deep accent", inks.accentDeep), ("counter-accent", inks.accentInk),
                                       ("good", inks.good), ("warn", inks.warn), ("error", inks.error)] {
                    assert("\(mode) \(word)", colour, on: grounds, reads: 4.5)
                }
                for ground in grounds {
                    assert("\(mode) muted", SRRGB.mix(look.ink.at(dark: dark), ground, inks.muted), on: [ground], reads: 4.5)
                }
                // Paper type on the accent: the Ask button, a lit chip.
                assert("\(mode) type on the accent", look.paper.at(dark: dark), on: [inks.accent, inks.accentDeep], reads: 4.5)
            }
        }
    }

    /// The Dynamic Island is black in either mode. The flat looks have no
    /// brighter stop to draw on it: Signal's greys measured 1.6:1.
    func testEveryHueReadsOnTheIsland() {
        for (name, look) in looks {
            for key in SRHueKey.allCases {
                let hue = look.hue(key)
                assert("\(name) \(key.rawValue)", hue.onBlack, on: [SRRGB.black], reads: 4.5)
                if SRRGB.contrast(hue.glow, SRRGB.black) >= 4.5 { XCTAssertEqual(hue.onBlack, hue.glow, "\(name) \(key.rawValue) moved") }
            }
        }
        for picked: UInt32 in [0x000000, 0x101080, 0x5A0A0A, 0xFFFFFF] {
            assert("picked", SRHueSpec.from(picked, ink: 0x15123A).onBlack, on: [SRRGB.black], reads: 4.5)
        }
    }

    /// A feature's hue drawn straight on the page. Ten of Prism's fifteen used
    /// to measure under 4.5:1 on its dark ground.
    func testEveryHueReadsOnThePage() {
        for (name, look) in looks {
            for dark in [false, true] {
                let mode = "\(name) \(dark ? "dark" : "light")", inks = SRInks(look, dark: dark)
                XCTAssertEqual(inks.hues.count, SRHueKey.allCases.count)
                for (key, hue) in inks.hues {
                    assert("\(mode) \(key.rawValue)", hue.onPage, on: look.grounds(dark: dark), reads: 4.5)
                    assert("\(mode) \(key.rawValue) mark’s symbol", hue.onMark, on: [SRRGB.mix(hue.markTop, hue.markFoot, 0.5)], reads: 3)
                    // Filled: the disc a tile's symbol is on.
                    assert("\(mode) \(key.rawValue) on its disc", look.hue(key).onDisc, on: [look.hue(key).onFill], reads: 3)
                }
                for (index, ring) in inks.rings.enumerated() { assert("\(mode) ring \(index)", ring, on: look.grounds(dark: dark), reads: 3) }
                assert("\(mode) house’s symbol", inks.house.symbol, on: [SRRGB.mix(inks.house.top, inks.house.foot, 0.5)], reads: 3)
            }
        }
    }

    /// Whatever the reader picks: the worst colours there are, for one feature
    /// and for the accent, on every look.
    func testAnyPickedColourStillReads() {
        for preset in SRPalette.presets {
            for picked: UInt32 in [0x000000, 0xFFFFFF, 0xFFFF00, 0x101040, 0x808080, 0xFF0000] {
                var choice = SRPaletteChoice()
                choice.preset = preset.id
                choice.pick(.trips, picked)
                choice.pick(.family, picked)
                choice.accent[preset.id] = picked
                for phase in preset.id == SRLooks.daylightID ? SRDayPhase.allCases : [.midday] {
                    let look = SRPalette.resolve(choice, phase: phase)
                    for dark in [false, true] {
                        let inks = SRInks(look, dark: dark), what = "\(preset.name) \(dark ? "dark" : "light"), \(hex(picked)) picked"
                        for key in [SRHueKey.trips, .family] {
                            guard let hue = inks.hues[key] else { return XCTFail("\(what): no hue") }
                            assert(what, hue.onPage, on: look.grounds(dark: dark), reads: 4.5)
                            assert("\(what), its symbol", hue.onMark, on: [SRRGB.mix(hue.markTop, hue.markFoot, 0.5)], reads: 3)
                        }
                        assert("\(what) as the accent", inks.accent, on: look.grounds(dark: dark) + look.wallGrounds(dark: dark), reads: 4.5)
                    }
                    for poster in SRPage.allCases.flatMap({ look.posters(on: $0, dark: false) + look.posters(on: $0, dark: true) }) {
                        let own = poster.own(picked)
                        assert("\(preset.name): \(hex(picked)) as a mark", own.mark, on: [poster.ground], reads: 3)
                        assert("\(preset.name): in \(hex(picked)) as a mark", own.onMark, on: [own.mark], reads: 3)
                    }
                }
            }
        }
    }

    /// What is waiting on you is marked in Move's colour. It has to look
    /// pressing, and not look like something that failed.
    func testWaitingIsNotAnError() {
        for (name, look) in looks where SRLooks.all.contains(where: { $0.id == look.id }) {
            for dark in [false, true] {
                let inks = SRInks(look, dark: dark), waiting = inks.hues[.move]?.onPage ?? 0
                XCTAssertGreaterThan(apart(waiting, inks.error), 0.08, "\(name) \(dark ? "dark" : "light"): waiting looks like an error")
                XCTAssertGreaterThan(apart(waiting, inks.hues[.flows]?.onPage ?? 0), 0.08, "\(name): waiting looks like any other")
            }
        }
    }

    /// How far apart two colours look (OKLab): 0.02 can just be told side by
    /// side, and marks on two different screens want about four times that.
    private func apart(_ a: UInt32, _ b: UInt32) -> Double {
        func channel(_ value: UInt32, _ shift: UInt32) -> Double {
            let v = Double((value >> shift) & 0xFF) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        func sum(_ by: (Double, Double, Double), _ of: (Double, Double, Double)) -> Double {
            let first = by.0 * of.0, second = by.1 * of.1, third = by.2 * of.2
            return first + second + third
        }
        func lab(_ value: UInt32) -> (Double, Double, Double) {
            let rgb = (channel(value, 16), channel(value, 8), channel(value, 0))
            let cones = (cbrt(sum((0.4122214708, 0.5363325363, 0.0514459929), rgb)),
                         cbrt(sum((0.2119034982, 0.6806995451, 0.1073969566), rgb)),
                         cbrt(sum((0.0883024619, 0.2817188376, 0.6299787005), rgb)))
            return (sum((0.2104542553, 0.7936177850, -0.0040720468), cones),
                    sum((1.9779984951, -2.4285922050, 0.4505937099), cones),
                    sum((0.0259040371, 0.7827717662, -0.8086757660), cones))
        }
        let x = lab(a), y = lab(b)
        let off = (x.0 - y.0, x.1 - y.1, x.2 - y.2)
        return sum(off, off).squareRoot()
    }

    /// Signal and Posters have three colours of their own for the rings, until
    /// the reader picks one for Move's.
    func testAPickedMoveRingIsTheRing() {
        for look in SRLooks.all {
            var choice = SRPaletteChoice()
            choice.preset = look.id
            choice.pick(.move, 0x1B7F5C)
            for dark in [false, true] {
                let inks = SRInks(SRPalette.resolve(choice, phase: .midday), dark: dark)
                XCTAssertEqual(inks.rings.count, 3)
                XCTAssertEqual(inks.rings.first, inks.hues[.move]?.onPage, look.name)
            }
        }
    }

    /// A colour that already reads is left as it was drawn.
    func testAColourThatReadsIsNotMoved() {
        XCTAssertEqual(SRRGB.legible(0x5233F0, toward: SRRGB.black, on: [0xF4F3FB, 0xFFFFFF]), 0x5233F0)
        // Brightens into its own glow before it goes pale.
        let blue = SRRGB.legible(0x3B4BF5, via: 0x6E8BFF, toward: SRRGB.white, on: [0x0B0A1C])
        XCTAssertGreaterThanOrEqual(SRRGB.contrast(blue, 0x0B0A1C), 4.5)
        XCTAssertLessThanOrEqual(SRRGB.luminance(blue), SRRGB.luminance(0x6E8BFF))
        // Nothing reads on everything; it still ends somewhere.
        XCTAssertEqual(SRRGB.legible(0x808080, toward: SRRGB.white, on: [0xFFFFFF]), SRRGB.white)
    }

    // MARK: - The light

    /// The words at the very middle of the light, not only where most of them sit.
    func testInkReadsAtTheMiddleOfTheLight() {
        for (name, look) in looks {
            for dark in [false, true] {
                for page in SRPage.allCases {
                    guard let lamp = look.lamp(on: page, dark: dark) else { continue }
                    let under = look.scene.sky?.at(dark: dark).first ?? look.paper.at(dark: dark)
                    let lit = SRRGB.mix(lamp.colour, under, lamp.strength), what = "\(name) \(dark ? "dark" : "light"), \(page.rawValue)"
                    assert("\(what): ink", look.ink.at(dark: dark), on: [lit], reads: 4.5)
                    assert("\(what): second ink", look.inkSecondary.at(dark: dark), on: [lit], reads: 4.5)
                }
            }
        }
    }

    /// One colour to a page, and one that is still a colour once it is on the
    /// paper. The ground used to be lit by three features at once, and where
    /// red met blue it was brown.
    func testNoPageGoesToMud() {
        func colourfulness(_ value: UInt32) -> Int {
            let channels = [value >> 16 & 0xFF, value >> 8 & 0xFF, value & 0xFF].map(Int.init)
            return (channels.max() ?? 0) - (channels.min() ?? 0)
        }
        for (name, look) in looks where !look.scene.flat {
            for page in SRPage.allCases {
                for dark in [false, true] {
                    guard let lamp = look.lamp(on: page, dark: dark) else { XCTFail("\(name) has no light on \(page.rawValue)"); continue }
                    let under = look.scene.sky?.at(dark: dark).first ?? look.paper.at(dark: dark)
                    let lit = SRRGB.mix(lamp.colour, under, lamp.strength)
                    XCTAssertGreaterThanOrEqual(colourfulness(lit), 12, "\(name) \(dark ? "dark" : "light") goes grey on \(page.rawValue)")
                }
            }
        }
        for look in [SRLooks.signal, SRLooks.posters] {
            for page in SRPage.allCases { XCTAssertNil(look.lamp(on: page, dark: true), "\(look.name) is flat") }
        }
    }

    func testGlowIsStrongestOnHomeAndHasAHeartOnlyWhereThereIsSomethingToSitOn() {
        for look in [SRPalette.prism, SRLooks.daylight(.dusk), SRLooks.ember] {
            let home = look.lamp(on: .home, dark: true), chat = look.lamp(on: .chat, dark: true)
            XCTAssertGreaterThan(home?.strength ?? 0, chat?.strength ?? 1)
            XCTAssertGreaterThan(home?.coreStrength ?? 0, 0)
            XCTAssertEqual(chat?.coreStrength, 0)
        }
    }

    // MARK: - Posters

    /// Everything a poster draws, on that poster.
    func testEveryPosterCarriesWhatIsDrawnOnIt() {
        let look = SRLooks.posters
        XCTAssertEqual(Set(look.scene.wall.keys), Set(SRPage.allCases).subtracting([.wire]), "every main page has its posters")
        for (page, wall) in look.scene.wall {
            for poster in wall.light + wall.dark {
                let what = "\(page.rawValue), \(hex(poster.ground))"
                for (thing, colour) in [("mark", poster.mark), ("second ring", poster.two), ("third ring", poster.three), ("line", poster.line)] {
                    assert("\(what): \(thing)", colour, on: [poster.ground], reads: 3)
                }
                assert("\(what): the house on its target", poster.mark, on: poster.target, reads: 3)
                assert("\(what): in a mark", poster.onMark, on: [poster.mark], reads: 3)
                assert("\(what): names round the house", look.ink.at(dark: poster.dark), on: poster.target, reads: 4.5)
                XCTAssertEqual(poster.target.count, 3)
            }
        }
    }

    /// The bar and the pinned chips over a page do not scroll and take the
    /// phone's own mode, so the first poster has to carry that mode's words.
    func testAPageOpensInThePhonesOwnMode() {
        for (page, wall) in SRLooks.posters.scene.wall {
            XCTAssertEqual(wall.light.first?.dark, false, page.rawValue)
            XCTAssertEqual(wall.dark.first?.dark, true, page.rawValue)
        }
    }

    func testEveryPageOpensOnAColourOfItsOwn() {
        for dark in [false, true] {
            let openings = SRPage.allCases.compactMap { SRLooks.posters.poster(0, on: $0, dark: dark)?.ground }
            XCTAssertEqual(openings.count, 6)
            XCTAssertEqual(Set(openings).count, openings.count, "two pages open on one colour")
        }
    }

    func testNoTwoPostersThatMeetAreAlike() {
        for (page, wall) in SRLooks.posters.scene.wall {
            for posters in [wall.light, wall.dark] {
                // A section may be missing, so the next but one can meet it too.
                for gap in [1, 2] {
                    for (upper, lower) in zip(posters, posters.dropFirst(gap)) {
                        XCTAssertNotEqual(upper.ground, lower.ground, page.rawValue)
                    }
                }
            }
        }
    }

    func testPastTheLastPosterIsTheLastAgain() {
        let look = SRLooks.posters
        XCTAssertEqual(look.poster(9, on: .home, dark: true), look.posters(on: .home, dark: true).last)
        XCTAssertEqual(look.poster(-1, on: .home, dark: true), look.posters(on: .home, dark: true).first)
        XCTAssertNil(SRPalette.prism.poster(0, on: .home, dark: true), "only Posters has any")
        XCTAssertNil(look.poster(0, on: .wire, dark: true), "a pushed page is plain paper")
    }

    // MARK: - Choosing

    func testTheLooksComeFirstAndEveryIdIsItsOwn() {
        XCTAssertEqual(SRPalette.presets.prefix(5).map(\.id), ["daylight", "posters", "ember", "aurora", "signal"])
        XCTAssertEqual(SRPalette.presets.count, 19)
        XCTAssertEqual(Set(SRPalette.presets.map(\.id)).count, 19)
        XCTAssertEqual(Set(SRPalette.presets.map(\.name)).count, 19)
        for look in SRPalette.presets {
            XCTAssertEqual(look.people.count, 8, look.name)
            XCTAssertEqual(Set(look.people).count, 8, "\(look.name): two people in one colour")
            XCTAssertEqual(look.hues.count, SRHueKey.allCases.count, look.name)
        }
    }

    /// Daylight until somebody chooses. What they chose is theirs.
    func testANewPhoneWearsDaylightAndAnOldChoiceIsKept() {
        XCTAssertEqual(SRPaletteChoice.decode(nil).preset, SRLooks.daylightID)
        XCTAssertEqual(SRPaletteChoice.decode("nonsense").preset, SRLooks.daylightID)
        XCTAssertEqual(SRPalette.resolve(SRPaletteChoice()).id, SRLooks.daylightID)
        // As builds before this one saved it, with Prism only ever the default.
        let kept = SRPaletteChoice.decode(#"{"preset":"prism","hues":{},"accent":{},"glow":"soft","iconFollows":true}"#)
        XCTAssertEqual(SRPalette.resolve(kept).id, "prism")
        XCTAssertEqual(kept.glow, .soft)
        for look in SRPalette.classics {
            XCTAssertEqual(SRPalette.resolve(SRPaletteChoice.decode(#"{"preset":"\#(look.id)"}"#)).id, look.id)
        }
    }

    func testAPickedColourOutlivesThePartOfTheDay() {
        var choice = SRPaletteChoice()
        choice.pick(.steps, 0x123456)
        choice.accent[SRLooks.daylightID] = 0x0A7A45
        for phase in SRDayPhase.allCases {
            let look = SRPalette.resolve(choice, phase: phase)
            XCTAssertEqual(look.hue(.steps).base, 0x123456)
            XCTAssertEqual(look.hue(.trips), SRLooks.daylight(phase).hue(.trips), "nothing else moved")
            XCTAssertNotEqual(look.accent, SRLooks.daylight(phase).accent)
        }
        let still = SRPalette.resolveStill(choice)
        XCTAssertEqual(still.hue(.steps).base, 0x123456)
        XCTAssertNotEqual(still.accent, SRLooks.still.accent)
    }

    /// Features and people are known by their colour, so the hour never moves it.
    func testDaylightKeepsEveryFeatureAndPersonTheirColour() {
        let midday = SRLooks.daylight(.midday)
        for phase in SRDayPhase.allCases {
            XCTAssertEqual(SRLooks.daylight(phase).hues, midday.hues)
            XCTAssertEqual(SRLooks.daylight(phase).people, midday.people)
            XCTAssertEqual(SRLooks.daylight(phase).id, SRLooks.daylightID)
        }
        XCTAssertEqual(Set(SRDayPhase.allCases.map { SRLooks.daylight($0).paper.dark }).count, 4, "and four different papers")
    }

    func testAWidgetWearsDaylightAtMiddayOrAtNight() {
        XCTAssertEqual(SRLooks.still.paper.light, SRLooks.daylight(.midday).paper.light)
        XCTAssertEqual(SRLooks.still.paper.dark, SRLooks.daylight(.night).paper.dark)
        XCTAssertEqual(SRLooks.still.error.dark, SRLooks.daylight(.night).error.dark)
        XCTAssertEqual(SRPalette.resolveStill(SRPaletteChoice()), SRLooks.still)
        var ocean = SRPaletteChoice()
        ocean.preset = "ocean"
        XCTAssertEqual(SRPalette.resolveStill(ocean), SRPalette.ocean, "the rest are the same all day")
    }

    // MARK: - The sun

    private func at(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    /// Against a second, longer method (NOAA's), to three minutes.
    func testSunriseAndSunset() {
        let places: [(String, Double, Double, String, String, String)] = [
            ("London in December", 51.5074, -0.1278, "2026-12-22T12:00:00Z", "2026-12-22T08:04:14Z", "2026-12-22T15:53:56Z"),
            ("London in June", 51.5074, -0.1278, "2026-06-21T12:00:00Z", "2026-06-21T03:43:05Z", "2026-06-21T20:21:34Z"),
            ("the middle of England", 52.6, -1.5, "2026-12-22T17:01:00Z", "2026-12-22T08:15:28Z", "2026-12-22T15:53:40Z"),
            ("Rome", 41.9028, 12.4964, "2026-12-22T09:00:00Z", "2026-12-22T06:34:46Z", "2026-12-22T15:42:22Z"),
            ("Sydney", -33.8688, 151.2093, "2026-12-21T02:00:00Z", "2026-12-20T18:40:38Z", "2026-12-21T09:05:25Z"),
            ("New York", 40.7128, -74.006, "2026-07-04T17:00:00Z", "2026-07-04T09:30:15Z", "2026-07-05T00:30:32Z"),
            ("Inverness at the equinox", 57.4778, -4.2247, "2026-03-20T12:00:00Z", "2026-03-20T06:19:03Z", "2026-03-20T18:30:51Z"),
        ]
        for (name, latitude, longitude, date, rise, set) in places {
            guard case .rises(let up, sets: let down) = SRSun.day(at: at(date), .init(latitude: latitude, longitude: longitude)) else {
                XCTFail("\(name): no sunrise"); continue
            }
            XCTAssertEqual(up.timeIntervalSince(at(rise)), 0, accuracy: 180, "\(name): sunrise")
            XCTAssertEqual(down.timeIntervalSince(at(set)), 0, accuracy: 180, "\(name): sunset")
        }
    }

    func testThePartsOfAnEnglishDay() {
        // The shortest day: up at 08:15, down at 15:54.
        for (time, phase) in [("03:00", SRDayPhase.night), ("07:25", .night), ("07:35", .morning), ("11:00", .morning), ("11:30", .midday),
                              ("14:00", .midday), ("14:30", .dusk), ("17:01", .dusk), ("17:30", .night), ("23:59", .night)] {
            XCTAssertEqual(SRDayPhase.at(at("2026-12-22T\(time):00Z")), phase, "\(time) on 22 December")
        }
        // The longest, in UTC: up at 03:42, down at 20:33.
        for (time, phase) in [("02:30", SRDayPhase.night), ("03:10", .morning), ("06:30", .morning), ("07:00", .midday), ("18:30", .midday),
                              ("19:15", .dusk), ("21:50", .dusk), ("22:10", .night)] {
            XCTAssertEqual(SRDayPhase.at(at("2026-06-21T\(time):00Z")), phase, "\(time) on 21 June")
        }
    }

    /// Every day of a year, here and further afield: each part comes once, in
    /// order, and there is always a midday.
    func testEveryDayHasItsFourPartsInOrder() {
        for place in [SRSun.Place.middle, .init(latitude: 41.9, longitude: 12.5), .init(latitude: -33.9, longitude: 151.2), .init(latitude: 21.3, longitude: -157.9)] {
            for day in stride(from: 0, to: 365, by: 5) {
                let noon = at("2026-01-01T12:00:00Z").addingTimeInterval(Double(day) * 86_400 - place.longitude * 240)
                var seen: [SRDayPhase] = []
                for step in stride(from: -720, to: 720, by: 10) {
                    let phase = SRDayPhase.at(noon.addingTimeInterval(Double(step) * 60), place)
                    if seen.last != phase { seen.append(phase) }
                }
                XCTAssertEqual(seen, [.night, .morning, .midday, .dusk, .night], "day \(day) at \(place)")
            }
        }
    }

    func testWhereTheSunDoesNotRiseOrDoesNotSet() {
        let north = SRSun.Place(latitude: 78.2, longitude: 15.6)
        XCTAssertEqual(SRSun.day(at: at("2026-12-21T12:00:00Z"), north), .neverUp)
        XCTAssertEqual(SRSun.day(at: at("2026-06-21T12:00:00Z"), north), .alwaysUp)
        XCTAssertEqual(SRDayPhase.at(at("2026-12-21T12:00:00Z"), north), .night)
        XCTAssertEqual(SRDayPhase.at(at("2026-06-21T00:00:00Z"), north), .midday)
        XCTAssertEqual(SRSun.day(at: at("2026-12-21T12:00:00Z"), .init(latitude: -80, longitude: 0)), .alwaysUp)
    }
}
