import Foundation

// The palette's arithmetic, and the values it is written in.
//
// SHARED with the widget extension (`SRAppleLive`) and the share extension
// (`SRAppleShare`), see watch.yml. Foundation only, so the Linux harness runs
// its tests (`scripts/home-check.sh`); what turns these into colours on a
// screen is in `SRPaletteShared.swift`.

/// A colour as the palette stores it: `0xRRGGBB`, sRGB.
///
/// The arithmetic the palette needs, PURE: WCAG luminance and contrast, a
/// mix, and a colour nudged until it reads.
enum SRRGB {
    static let white: UInt32 = 0xFFFFFF
    static let black: UInt32 = 0x000000

    /// WCAG 2.1 relative luminance.
    static func luminance(_ hex: UInt32) -> Double {
        func linear(_ channel: UInt32) -> Double {
            let value = Double(channel & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(hex >> 16) + 0.7152 * linear(hex >> 8) + 0.0722 * linear(hex)
    }

    /// WCAG contrast ratio, 1...21.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        ratio(luminance(a), luminance(b))
    }

    private static func ratio(_ x: Double, _ y: Double) -> Double {
        (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// `amount` of `a` over `b`, channel by channel.
    static func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
        let t = min(max(amount, 0), 1)
        var out: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] {
            let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
            out |= UInt32((x * t + y * (1 - t)).rounded()) << shift
        }
        return out
    }

    /// `hex` moved in small steps until it reaches `ratio` against every one
    /// of `grounds`, and no further: the colour asked for, kept as close to
    /// itself as legibility allows. It goes towards `toward` (black or white),
    /// by way of `via` when there is one: a hue brightens into its own brighter
    /// stop before it starts to go pale.
    static func legible(_ hex: UInt32, via: UInt32? = nil, toward: UInt32, on grounds: [UInt32], ratio floor: Double = 4.5) -> UInt32 {
        let lights = grounds.map(luminance)
        func reads(_ value: UInt32) -> Bool {
            let light = luminance(value)
            return lights.allSatisfy { ratio(light, $0) >= floor }
        }
        var from = hex
        for target in [via, toward].compactMap({ $0 }) {
            for step in 0...25 {
                let value = mix(target, from, Double(step) * 0.04)
                if reads(value) { return value }
            }
            from = target
        }
        return toward
    }
}

/// A token's pair: its value on a light phone and on a dark one.
struct SRTone: Codable, Equatable, Hashable {
    var light: UInt32
    var dark: UInt32

    init(_ light: UInt32, _ dark: UInt32) {
        self.light = light
        self.dark = dark
    }

    func at(dark isDark: Bool) -> UInt32 { isDark ? dark : light }
}

/// A feature's hue: the deeper stop, the brighter one, and the type on them.
struct SRHueSpec: Codable, Equatable, Hashable {
    var base: UInt32
    var glow: UInt32
    var onFill: UInt32

    /// The fill runs from `glow` to `base`; type is measured at its middle,
    /// which is where a tile's title sits. White while it holds 3:1 there —
    /// the vivid look — and the palette's dark ink on a fill too bright for
    /// it. (Prism shipped white on its green, orange and teal at 2.4–2.7:1.)
    init(base: UInt32, glow: UInt32, onFill: UInt32? = nil, dark ink: UInt32 = 0x15123A) {
        self.base = base
        self.glow = glow
        self.onFill = onFill ?? Self.typeColour(on: SRRGB.mix(base, glow, 0.5), ink: ink)
    }

    /// The hue on a disc or a capsule of `onFill`: a tile's symbol, its Play.
    /// The base, unless that disc is the dark one and the base is lost on it.
    var onDisc: UInt32 {
        SRRGB.contrast(base, onFill) >= 3 || SRRGB.contrast(glow, onFill) < SRRGB.contrast(base, onFill) ? base : glow
    }

    /// The hue on the Dynamic Island, which is black in either mode: the
    /// brighter stop. A flat look has none, and its one colour can be too deep
    /// to see there, so it is lifted until it reads.
    var onBlack: UInt32 { SRRGB.legible(glow, toward: SRRGB.white, on: [SRRGB.black]) }

    static func typeColour(on fill: UInt32, ink: UInt32) -> UInt32 {
        SRRGB.contrast(SRRGB.white, fill) >= 3 ? SRRGB.white : ink
    }

    /// One picked colour, made into a hue: the brighter stop is the same
    /// colour lifted towards white.
    static func from(_ picked: UInt32, ink: UInt32) -> SRHueSpec {
        SRHueSpec(base: picked, glow: SRRGB.mix(SRRGB.white, picked, 0.38), dark: ink)
    }
}
