import Foundation

// How a look draws its pages, beyond the colours it is read in: what lights
// the page, the house and the rings, the line's own colours, and the flat
// posters of the look that has them. And `SRInks`, which works out what each
// colour has to become to be read where it is drawn.
//
// Foundation only, so the Linux harness runs its tests (`LookTests`,
// `scripts/home-check.sh`). The views are in `SRGround.swift` and `SRLine.swift`.

/// Where a colour is going: one of the app's main pages, or `wire`, the pages
/// pushed over them that are about something that happened (Flows, Wildmind).
/// News is pushed too, and long enough to be a main page (John, 2026-12-28).
enum SRPage: String, CaseIterable {
    case home, family, health, chat, games, more, news, research, wire

    /// The feature whose hue lights it, where the look has no light of its own.
    var hue: SRHueKey? {
        switch self {
        case .home, .family: return .family
        case .health: return .health
        case .chat: return .chat
        case .games: return .games
        // Not News's own: that is a sage in Lavender, and no light at all.
        case .wire, .news: return .trips
        // The colour it has in More, and on Home.
        case .research: return .backlog
        case .more: return nil
        }
    }

    /// Drawn round something: the house, the rings. Its light sits on that, and
    /// moves with it; any other page is lit from its top corner.
    var hasCentre: Bool { self == .home || self == .family || self == .health }
}

/// A value for a light phone and one for a dark one.
struct SRPair<Value: Equatable>: Equatable {
    var light: Value
    var dark: Value

    init(_ light: Value, _ dark: Value) {
        self.light = light
        self.dark = dark
    }

    func at(dark isDark: Bool) -> Value { isDark ? dark : light }
}

/// The light on a page: ONE colour, strongest at its middle and gone at its
/// edge. One, because the ground used to be lit by three features at once and
/// the places they met went to mud (Home's red over its blue was brown).
struct SRLamp: Equatable {
    var colour: UInt32
    var strength: Double
    /// Its bright heart, on the pages drawn round something.
    var core: UInt32? = nil
    var coreStrength = 0.0
    /// Another light in the far corner: Aurora's violet.
    var second: UInt32? = nil
    var secondStrength = 0.0
}

/// The house at the middle of the family's orbit.
struct SRHouse: Equatable {
    var top: UInt32
    var foot: UInt32
    var symbol: UInt32

    init(_ top: UInt32, _ foot: UInt32, symbol: UInt32 = SRRGB.white) {
        self.top = top
        self.foot = foot
        self.symbol = symbol
    }
}

/// One flat section of a page and what is drawn on it, as the website's front
/// page is made: a whole section in each colour, no gradients, and cream words
/// or ink ones by which can be read there (John, 2026-12-22: "which uses a
/// range of bold colors in a beautiful way").
struct SRPoster: Equatable {
    let ground: UInt32
    /// Cream words: the section takes the dark half of every colour, whatever
    /// the phone is set to. Otherwise ink words, and the light half.
    let dark: Bool
    /// Dots, symbols, trends, the house; and what is drawn inside one.
    let mark: UInt32
    let onMark: UInt32
    /// The second and third rings.
    let two: UInt32
    let three: UInt32
    let line: UInt32

    /// The orbit's three grounds, outermost first: the poster's own colour a
    /// shade nearer its words each time, like a target.
    var target: [UInt32] {
        let toward = dark ? SRRGB.black : SRRGB.white
        // Ink is too dark to darken, so it lightens.
        guard SRRGB.luminance(ground) > 0.02 else { return [0.035, 0.07, 0.11].map { SRRGB.mix(three, ground, $0) } }
        return [0.08, 0.16, 0.24].map { SRRGB.mix(toward, ground, $0) }
    }

    /// A colour the reader picked for themselves, as a mark on this poster:
    /// moved until it can be seen here, and what is drawn inside it.
    func own(_ picked: UInt32) -> (mark: UInt32, onMark: UInt32) {
        let mark = SRRGB.legible(picked, toward: dark ? SRRGB.white : SRRGB.black, on: [ground], ratio: 3)
        return (mark, SRRGB.contrast(SRRGB.white, mark) >= 3 ? SRRGB.white : onMarkInk)
    }

    private var onMarkInk: UInt32 { 0x1A1008 }
}

/// Everything about a look that is not a colour to read in. Left alone, a
/// page is lit softly in its own feature's hue.
struct SRScene: Equatable {
    /// The light on Home, where the look's own family hue would go muddy on
    /// its paper (coral over blue, blush over lilac); on every page when
    /// `everywhere`, and always when the look has only the one.
    var light: SRTone? = nil
    /// Every page takes Home's light, not its own feature's.
    var everywhere = false
    /// How strong that light is, when not the usual.
    var strength: Double? = nil
    /// A light of the look's own, the same on every page.
    var lamp: SRPair<SRLamp>? = nil
    /// The page's colour from its top to its foot; none is the paper, flat.
    var sky: SRPair<[UInt32]>? = nil
    var stars = false
    /// Flat: no light, no gradient on a mark, no halo.
    var flat = false
    var house: SRPair<SRHouse>? = nil
    /// The line's colours, top to bottom, on every page.
    var line: SRPair<[UInt32]>? = nil
    /// Move, Exercise and Stand.
    var rings: SRPair<[UInt32]>? = nil
    /// One colour for every feature's figures, and one for its mark: Signal.
    var hueInk: SRTone? = nil
    var hueMark: SRTone? = nil
    /// The features that keep their own colour all the same: what is waiting
    /// on you has to be seen on a grey page too.
    var loud: Set<SRHueKey> = []
    /// Each main page's sections, top to bottom: Posters.
    var wall: [SRPage: SRPair<[SRPoster]>] = [:]
}

extension SRPalette {
    /// Glass and cards over the page: the surface, lifted a touch in dark mode
    /// so a panel reads as a sheet rather than a hole.
    func lifted(dark: Bool) -> UInt32 {
        dark ? SRRGB.mix(ink.dark, surface.dark, 0.05) : surface.light
    }

    /// What lights `page`; nil in a flat look.
    func lamp(on page: SRPage, dark: Bool) -> SRLamp? {
        guard !scene.flat else { return nil }
        if var lamp = scene.lamp?.at(dark: dark) {
            guard page != .home else { return lamp }
            lamp.strength *= 0.85
            lamp.coreStrength = page.hasCentre ? lamp.coreStrength * 0.5 : 0
            return lamp
        }
        let colour: UInt32
        if let light = scene.light, page == .home || page == .family || scene.everywhere {
            colour = light.at(dark: dark)
        } else if let key = scene.everywhere ? SRHueKey.family : page.hue {
            let spec = hue(key)
            colour = SRRGB.mix(spec.glow, spec.base, 0.4)
        } else {
            colour = accent.at(dark: dark)
        }
        var lamp = SRLamp(colour: colour, strength: (scene.strength ?? (dark ? 0.30 : 0.24)) * (page == .home ? 1 : 0.85))
        if page == .home || page == .family {
            lamp.core = SRRGB.mix(SRRGB.white, colour, 0.35)
            lamp.coreStrength = dark ? 0.10 : 0.30
        }
        return lamp
    }

    /// The posters `page` is made of, top to bottom; none in any other look.
    func posters(on page: SRPage, dark: Bool) -> [SRPoster] {
        scene.wall[page]?.at(dark: dark) ?? []
    }

    /// The poster section `index` of `page` is painted as. Past the last, the
    /// last again: a page may be longer today than it was drawn for.
    func poster(_ index: Int, on page: SRPage, dark: Bool) -> SRPoster? {
        let wall = posters(on: page, dark: dark)
        return wall.isEmpty ? nil : wall[min(max(0, index), wall.count - 1)]
    }

    /// Everything words can sit on in this mode: the paper, a card, the sky,
    /// and the page where its light falls on it, taken at the 45% of its
    /// middle that the words nearest it get.
    func grounds(dark: Bool) -> [UInt32] {
        let page = paper.at(dark: dark), sky = scene.sky?.at(dark: dark) ?? []
        var out = [page, lifted(dark: dark)] + sky
        for place in SRPage.allCases {
            guard let lamp = lamp(on: place, dark: dark) else { continue }
            out.append(SRRGB.mix(lamp.colour, sky.first ?? page, lamp.strength * SRLamp.reach))
            if let second = lamp.second { out.append(SRRGB.mix(second, sky.first ?? page, lamp.secondStrength * SRLamp.reach)) }
        }
        return out
    }

    /// And every poster with words of this mode's colour on it, whichever mode
    /// the phone is in when it is drawn.
    func wallGrounds(dark: Bool) -> [UInt32] {
        var out: [UInt32] = []
        for wall in scene.wall.values {
            for poster in wall.light + wall.dark where poster.dark == dark && !out.contains(poster.ground) { out.append(poster.ground) }
        }
        return out.sorted()
    }
}

extension SRLamp {
    /// How much of the light's middle falls where words are.
    static let reach = 0.45
}

/// What a palette draws with in one mode, each colour moved only as far as it
/// takes to be read on every ground this palette has there. PURE.
///
/// A hue's `base` is tuned to be FILLED, with type on top: a tile, a button.
/// Drawn straight on a dark page it was too dim to read (ten of Prism's
/// fifteen measured under 4.5:1), so a mark, a figure or a chart takes
/// `onPage` instead.
struct SRInks: Equatable {
    struct Hue: Equatable {
        /// Drawn on the page: 4.5:1 or better, so it can be type.
        let onPage: UInt32
        /// A mark's disc, top left to bottom right, and the symbol in it.
        let markTop: UInt32
        let markFoot: UInt32
        let onMark: UInt32
    }

    let accent: UInt32
    let accentDeep: UInt32
    let accentInk: UInt32
    let good: UInt32
    let warn: UInt32
    let error: UInt32
    /// How much of the ink the muted words take: 65%, or more where a bold
    /// ground needs it.
    let muted: Double
    let hues: [SRHueKey: Hue]
    let house: SRHouse
    /// Move, Exercise, Stand.
    let rings: [UInt32]

    init(_ palette: SRPalette, dark: Bool) {
        let page = palette.grounds(dark: dark), all = page + palette.wallGrounds(dark: dark)
        let far = dark ? SRRGB.white : SRRGB.black, ink = palette.ink.at(dark: dark)
        func words(_ tone: SRTone) -> UInt32 { SRRGB.legible(tone.at(dark: dark), toward: far, on: all) }
        accent = words(palette.accent)
        accentDeep = words(palette.accentDeep)
        accentInk = words(palette.accentInk)
        good = words(palette.good)
        warn = words(palette.warn)
        error = words(palette.error)

        var share = 65
        while share < 90, !all.allSatisfy({ SRRGB.contrast(SRRGB.mix(ink, $0, Double(share) / 100), $0) >= 4.5 }) { share += 1 }
        muted = Double(share) / 100

        let scene = palette.scene
        var hues: [SRHueKey: Hue] = [:]
        for key in SRHueKey.allCases {
            let spec = palette.hue(key), own = palette.picked.contains(key) || scene.loud.contains(key)
            let drawn = SRRGB.legible(spec.base, via: dark ? spec.glow : nil, toward: far, on: page)
            var top = scene.flat ? drawn : SRRGB.mix(spec.glow, drawn, 0.45), foot = drawn
            if let flat = scene.hueMark?.at(dark: dark), !own { (top, foot) = (flat, flat) }
            hues[key] = Hue(onPage: own ? drawn : scene.hueInk?.at(dark: dark) ?? drawn, markTop: top, markFoot: foot,
                            onMark: Self.symbol(on: SRRGB.mix(top, foot, 0.5), palette, dark: dark))
        }
        self.hues = hues
        var rings = scene.rings?.at(dark: dark) ?? [SRHueKey.move, .steps, .trips].map { hues[$0]?.onPage ?? far }
        if palette.picked.contains(.move), let own = hues[.move]?.onPage { rings[0] = own }
        self.rings = rings
        // The family's own colour, so it is theirs once it has been re-picked.
        let family = palette.hue(.family), usual = SRHouse(family.glow, family.base, symbol: family.onFill)
        house = palette.picked.contains(.family) ? usual : scene.house?.at(dark: dark) ?? usual
    }

    /// White while it can be made out, and the look's own ink when not.
    private static func symbol(on disc: UInt32, _ palette: SRPalette, dark: Bool) -> UInt32 {
        SRRGB.contrast(SRRGB.white, disc) >= 3 ? SRRGB.white : (dark ? palette.paper.dark : palette.ink.light)
    }
}
