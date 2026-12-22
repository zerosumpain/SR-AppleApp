import SwiftUI
import UIKit

// The palette as the app's extensions see it: `SRColourMath.swift`'s values as
// colours on a screen, and what a widget is painted with.
//
// SHARED with the widget extension (`SRAppleLive`) and the share extension
// (`SRAppleShare`), see watch.yml: nothing here may reach for the app's own
// types. The app picks a palette (`SRPalette.swift`), resolves it, and leaves
// the few colours a widget or a Live Activity paints with on the Keychain
// shelf (`FamilyShelf`, account `.palette`); the extension reads them back
// here. A shelf with nothing on it — a build with no team, or an app that has
// not run since this shipped — reads as Daylight, what a new install wears.

extension SRRGB {
    static func ui(_ hex: UInt32, alpha: Double = 1) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    static func color(_ hex: UInt32, alpha: Double = 1) -> Color {
        Color(uiColor: ui(hex, alpha: alpha))
    }

    /// A picked colour, back to a hex. Resolved for a light phone: a picker
    /// hands back a plain sRGB colour, so the trait changes nothing.
    static func hex(of color: Color) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }
}

extension SRTone {
    /// Follows the phone's appearance. A fresh `UIColor` per call, so a view
    /// built after the palette changed never holds the old one.
    func color(alpha: Double = 1) -> Color {
        Color(uiColor: ui(alpha: alpha))
    }

    func ui(alpha: Double = 1) -> UIColor {
        let light = SRRGB.ui(self.light, alpha: alpha), dark = SRRGB.ui(self.dark, alpha: alpha)
        return UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }
}

extension SRHueSpec {
    var gradient: LinearGradient {
        LinearGradient(colors: [SRRGB.color(glow), SRRGB.color(base)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// What a widget or a Live Activity paints with: the reading tokens and the
/// four hues their cards are filled with.
struct SRWidgetPalette: Codable, Equatable {
    var paper: SRTone
    var ink: SRTone
    var accent: SRTone
    var good: SRTone
    var error: SRTone
    var steps: SRHueSpec
    var tasks: SRHueSpec
    var family: SRHueSpec
    var trips: SRHueSpec
    /// The glance widgets' grounds and the family's circles. Optional, so a
    /// palette left on the shelf before they existed still reads; nil is
    /// Prism's own (`gamesHue`, `healthHue`, `person`).
    var games: SRHueSpec? = nil
    var health: SRHueSpec? = nil
    /// `SR.PersonHue`'s colours, in order: a person's slot picks theirs.
    var people: [UInt32]? = nil

    var gamesHue: SRHueSpec { games ?? Self.prism.games! }
    var healthHue: SRHueSpec { health ?? Self.prism.health! }

    /// The colour of the person in `slot`, as their pin and circle wear it.
    func person(_ slot: Int) -> UInt32 {
        let colours = people.flatMap { $0.isEmpty ? nil : $0 } ?? Self.prismPeople
        return colours[((slot % colours.count) + colours.count) % colours.count]
    }

    static let prismPeople: [UInt32] = [0xFF4D6D, 0x2F80ED, 0x12B76A, 0xF79009, 0x9B51E0, 0x06AED4, 0xEE46BC, 0x84CC16]

    /// What a new phone wears, for a shelf with nothing on it: Daylight's own
    /// (`SRLooks.still`), midday on a light phone and night on a dark one.
    /// Written out, because the looks are the app's and not an extension's;
    /// `PaletteTests` holds it to them.
    static let daylight = SRWidgetPalette(
        paper: SRTone(0xEFF8FF, 0x090D22),
        ink: SRTone(0x0C2438, 0xF1F3FF),
        accent: SRTone(0x0A62AA, 0xAEB9FF),
        good: SRTone(0x0A7045, 0x66DDA0),
        error: SRTone(0xBC1E3C, 0xFF8093),
        steps: SRHueSpec(base: 0xE9801C, glow: 0xFFC46A, onFill: 0x1B1B33),
        tasks: SRHueSpec(base: 0xF0AE2A, glow: 0xFFDD86, onFill: 0x1B1B33),
        family: SRHueSpec(base: 0xEE6A3A, glow: 0xFFB45E, onFill: 0x1B1B33),
        trips: SRHueSpec(base: 0x3B74E0, glow: 0x8BB8FF, onFill: 0x1B1B33),
        games: SRHueSpec(base: 0x8752DE, glow: 0xC7A2FF, onFill: 0xFFFFFF),
        health: SRHueSpec(base: 0x1E9E6C, glow: 0x6FE0AC, onFill: 0x1B1B33),
        people: [0xFF4D6D, 0x9B51E0, 0xF79009, 0x12B76A, 0x2F80ED, 0x06AED4, 0xEE46BC, 0x84CC16]
    )

    /// Prism's own: what fills the gaps in a palette saved before widgets had a
    /// games hue, a health hue or people.
    static let prism = SRWidgetPalette(
        paper: SRTone(0xF4F3FB, 0x0B0A1C),
        ink: SRTone(0x15123A, 0xF4F3FB),
        accent: SRTone(0x5233F0, 0xA194FF),
        good: SRTone(0x0A8048, 0x4ADE80),
        error: SRTone(0xD7193F, 0xFF6B85),
        steps: SRHueSpec(base: 0xE85D00, glow: 0xFF9E2C, onFill: 0x15123A),
        tasks: SRHueSpec(base: 0xFFB800, glow: 0xFFE14D, onFill: 0x15123A),
        family: SRHueSpec(base: 0xE62E5C, glow: 0xFF7A59, onFill: 0xFFFFFF),
        trips: SRHueSpec(base: 0x1E63E9, glow: 0x2EC5FF, onFill: 0xFFFFFF),
        games: SRHueSpec(base: 0x7C3AED, glow: 0xC026D3, dark: 0x15123A),
        health: SRHueSpec(base: 0x0E9F5A, glow: 0x3DDC84, dark: 0x15123A),
        people: prismPeople
    )
}
