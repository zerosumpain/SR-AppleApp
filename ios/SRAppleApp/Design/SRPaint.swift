import SwiftUI
import UIKit
import WidgetKit

// The reader's palette, as the colours every screen paints with, and the store
// that changes it. The values are in `SRPalette.swift` and `SRLooks.swift`; what
// each has to become to be read where it is drawn, in `SRScene.swift`.

extension SR {
    typealias HueKey = SRHueKey
}

// MARK: - Paint: the resolved palette, as colours

/// The resolved palette as the `Color`s every screen paints with. Built once
/// per change, so a token is a field read, and NEW colour objects per change,
/// so nothing built after a change can be holding the old one.
final class SRPaint {
    /// What `SR`'s tokens read. Set by `SRPaletteStore`; main thread only.
    static var current = SRPaint(SRPaletteChoice.stored, phase: SRDayClock.phase())

    let palette: SRPalette
    /// The same choice for what cannot follow the sun: a widget, a Live
    /// Activity, the wrist.
    let still: SRPalette
    /// Daylight's part of the day; the rest pay it no attention.
    let phase: SRDayPhase
    let glow: Double

    let paper: Color
    let surface: Color
    let ink: Color
    let inkSecondary: Color
    let inkMuted: Color
    let inkGhost: Color
    let band: Color
    let cream: Color
    let accent: Color
    let accentDeep: Color
    let accentOnDark: Color
    let accentInk: Color
    let accentInkOnDark: Color
    let good: Color
    let goodOnDark: Color
    let warn: Color
    let error: Color
    let errorOnDark: Color
    let line: Color
    let divider: Color
    let lineOnDark: Color
    let creamOnDark: Color

    /// The accent and the muted ink again, as UIKit's proxies want them.
    let accentUI: UIColor
    let inkMutedUI: UIColor

    /// Glass over the ground: the surface, lifted a touch in dark mode so a
    /// panel reads as a sheet rather than a hole.
    let lifted: SRTone
    let hues: [SR.HueKey: SR.Hue]
    /// Settings' door in More: no feature, so no feature's hue. The palette's
    /// own ink, light enough to have a picture on it.
    let settings: SR.Hue
    let people: [Color]

    /// The house at the middle of the family's orbit.
    let house: LinearGradient
    let houseHalo: Color
    let onHouse: Color
    /// Move, Exercise and Stand, outermost first.
    let rings: [Color]
    /// The line's own colours, in a look that has them; otherwise the page's.
    let thread: [Color]?

    private let posters: [SRPage: SRPair<[SRPosterInk]>]
    /// The colours that say something whatever they are drawn on.
    private let meanings: Set<Color>

    convenience init(_ choice: SRPaletteChoice, phase: SRDayPhase = .midday) {
        self.init(SRPalette.resolve(choice, phase: phase), glow: choice.glow.scale, still: SRPalette.resolveStill(choice), phase: phase)
    }

    init(_ p: SRPalette, glow: Double = 1, still: SRPalette? = nil, phase: SRDayPhase = .midday) {
        palette = p
        self.glow = glow
        self.still = still ?? p
        self.phase = phase
        let light = SRInks(p, dark: false), dark = SRInks(p, dark: true)

        paper = p.paper.color()
        surface = p.surface.color()
        ink = p.ink.color()
        inkSecondary = p.inkSecondary.color()
        inkMutedUI = Self.follow(SRRGB.ui(p.ink.light, alpha: light.muted), SRRGB.ui(p.ink.dark, alpha: dark.muted))
        inkMuted = Color(uiColor: inkMutedUI)
        inkGhost = p.ink.color(alpha: 0.45)
        band = SRRGB.color(p.ink.light)
        cream = SRRGB.color(p.paper.light)
        accentUI = SRTone(light.accent, dark.accent).ui()
        accent = Color(uiColor: accentUI)
        accentDeep = SRTone(light.accentDeep, dark.accentDeep).color()
        accentOnDark = SRRGB.color(dark.accent)
        accentInk = SRTone(light.accentInk, dark.accentInk).color()
        accentInkOnDark = SRRGB.color(dark.accentInk)
        good = SRTone(light.good, dark.good).color()
        goodOnDark = SRRGB.color(dark.good)
        warn = SRTone(light.warn, dark.warn).color()
        error = SRTone(light.error, dark.error).color()
        errorOnDark = SRRGB.color(dark.error)
        line = p.ink.color(alpha: 0.18)
        divider = p.ink.color(alpha: 0.08)
        lineOnDark = SRRGB.color(p.paper.light, alpha: 0.14)
        creamOnDark = SRRGB.color(p.paper.light, alpha: 0.72)
        lifted = SRTone(p.lifted(dark: false), p.lifted(dark: true))

        var hues: [SR.HueKey: SR.Hue] = [:]
        for key in SR.HueKey.allCases {
            guard let onLight = light.hues[key], let onDark = dark.hues[key] else { continue }
            hues[key] = SR.Hue(p.hue(key), light: onLight, dark: onDark, band: p.ink.light, own: p.picked.contains(key) ? p.hue(key).base : nil)
        }
        self.hues = hues
        let slate = SRRGB.mix(p.inkSecondary.light, p.ink.light, 0.5)
        let door = SRHueSpec(base: slate, glow: p.scene.flat ? slate : SRRGB.mix(SRRGB.white, p.inkSecondary.light, 0.22), dark: p.ink.light)
        let plain = SRInks.Hue(onPage: p.inkSecondary.light, markTop: door.glow, markFoot: door.base, onMark: door.onFill)
        settings = SR.Hue(door, light: plain, dark: .init(onPage: p.inkSecondary.dark, markTop: door.glow, markFoot: door.base, onMark: door.onFill),
                          band: p.ink.light, own: nil)
        people = p.people.map { SRRGB.color($0) }

        house = LinearGradient(colors: [SRTone(light.house.top, dark.house.top).color(), SRTone(light.house.foot, dark.house.foot).color()],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
        houseHalo = p.scene.flat ? .clear : SRTone(light.house.top, dark.house.top).color(alpha: 0.55)
        onHouse = SRTone(light.house.symbol, dark.house.symbol).color()
        rings = zip(light.rings, dark.rings).map { SRTone($0, $1).color() }
        thread = p.scene.line.map { line in zip(line.light, line.dark).map { SRTone($0, $1).color() } }

        posters = p.scene.wall.mapValues { SRPair($0.light.map(SRPosterInk.init), $0.dark.map(SRPosterInk.init)) }
        meanings = [ink, inkSecondary, inkMuted, inkGhost, accent, accentDeep, accentInk, good, warn, error]
    }

    private static func follow(_ light: UIColor, _ dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    func hue(_ key: SR.HueKey) -> SR.Hue { hues[key] ?? settings }

    /// Whether a colour says something in itself (late, done, the accent)
    /// rather than whose it is. Those are read on a poster as they are.
    func means(_ colour: Color) -> Bool { meanings.contains(colour) }

    /// Whether its main pages are made of posters.
    var isPosters: Bool { !posters.isEmpty }

    /// Flat colour: no light, no gradient, no soft shadow. Posters and Signal.
    var isFlat: Bool { palette.scene.flat }

    /// Every feature in one grey, so none of them can light a switch: Signal.
    var isGrey: Bool { palette.scene.hueMark != nil }

    /// The poster section `index` of `page` is painted as; nil in any other look.
    func poster(_ index: Int, on page: SRPage, dark: Bool) -> SRPosterInk? {
        guard let wall = posters[page]?.at(dark: dark), !wall.isEmpty else { return nil }
        return wall[min(max(0, index), wall.count - 1)]
    }
}

/// A poster's colours, ready to draw. The section reads its own from
/// `@Environment(\.srPoster)`, and so does anything on it.
struct SRPosterInk: Equatable {
    let poster: SRPoster
    let ground: Color
    let mark: Color
    let onMark: Color
    let two: Color
    let three: Color
    let line: Color
    let target: [Color]

    init(_ poster: SRPoster) {
        self.poster = poster
        ground = SRRGB.color(poster.ground)
        mark = SRRGB.color(poster.mark)
        onMark = SRRGB.color(poster.onMark)
        two = SRRGB.color(poster.two)
        three = SRRGB.color(poster.three)
        line = SRRGB.color(poster.line)
        target = poster.target.map { SRRGB.color($0) }
    }

    /// Cream words, so the section draws in the dark half of every colour.
    var scheme: ColorScheme { poster.dark ? .dark : .light }

    /// Something asked for in `colour`, drawn here. What means something keeps
    /// its colour; a feature's hue, made to be read on paper, gives way to the
    /// poster's own mark.
    func drawn(_ colour: Color) -> Color {
        SRPaint.current.means(colour) ? colour : mark
    }

    static func == (a: SRPosterInk, b: SRPosterInk) -> Bool { a.poster == b.poster }
}

extension EnvironmentValues {
    /// The poster this view is drawn on; nil everywhere but a main page's
    /// sections in a look made of them (`srPoster`).
    var srPoster: SRPosterInk? {
        get { self[SRPosterKey.self] }
        set { self[SRPosterKey.self] = newValue }
    }

    /// Which main page this is (`srGround`).
    var srPage: SRPage? {
        get { self[SRPageKey.self] }
        set { self[SRPageKey.self] = newValue }
    }
}

private struct SRPosterKey: EnvironmentKey { static let defaultValue: SRPosterInk? = nil }
private struct SRPageKey: EnvironmentKey { static let defaultValue: SRPage? = nil }

extension SR.Hue {
    init(_ spec: SRHueSpec, light: SRInks.Hue, dark: SRInks.Hue, band: UInt32, own: UInt32?) {
        self.init(
            base: SRRGB.color(spec.base), glow: SRRGB.color(spec.glow), onFill: SRRGB.color(spec.onFill), onDisc: SRRGB.color(spec.onDisc),
            onPage: SRTone(light.onPage, dark.onPage).color(),
            markTop: SRTone(light.markTop, dark.markTop).color(), markFoot: SRTone(light.markFoot, dark.markFoot).color(),
            onMark: SRTone(light.onMark, dark.onMark).color(),
            onBand: SRRGB.color(SRRGB.contrast(spec.glow, band) >= 4.5 ? spec.glow : dark.onPage), own: own
        )
    }
}

// MARK: - Off the page

extension SRPalette {
    /// What the Watch needs of this palette: always dark, so the dark page,
    /// the lifted partners, and a bright stop for each of Today's rings.
    var watch: WatchPalette {
        // A look with rings of its own wears them, and keeps the accent for
        // Readiness, the figure the wrist is raised for.
        let own = scene.rings?.dark ?? []
        let ring = picked.contains(.move) ? nil : own.first { $0 != accent.dark && $0 != own.dropFirst().first }
        return WatchPalette(
            ground: paper.dark, cream: ink.dark, accent: accent.dark, good: good.dark, warn: warn.dark, bad: error.dark,
            move: ring ?? hue(.move).glow,
            recovery: own.dropFirst().first ?? hue(.health).glow, readiness: accent.dark
        )
    }

    /// What a widget or Live Activity needs of this palette.
    var widget: SRWidgetPalette {
        SRWidgetPalette(
            paper: paper, ink: ink, accent: accent, good: good, error: error,
            steps: hue(.steps), tasks: hue(.tasks), family: hue(.family), trips: hue(.trips),
            games: hue(.games), health: hue(.health), people: people
        )
    }
}

// MARK: - The store

extension SRPaletteChoice {
    /// What this phone chose. The screenshot harness always starts on what a
    /// new phone wears, or on `-SRPalette <id>` when a run asks for one.
    static var stored: SRPaletteChoice {
        #if DEBUG
        if SRDemo.isShowcase {
            var choice = SRPaletteChoice()
            let args = ProcessInfo.processInfo.arguments
            if let at = args.firstIndex(of: "-SRPalette"), at + 1 < args.count { choice.preset = args[at + 1] }
            return choice
        }
        #endif
        return decode(UserDefaults.standard.string(forKey: key))
    }
}

/// Holds the choice, persists it, and tells the app when to redraw.
@MainActor
final class SRPaletteStore: ObservableObject {
    static let shared = SRPaletteStore()

    @Published private(set) var choice: SRPaletteChoice
    /// Bumped a moment after the last change: the app's tab view takes it as
    /// part of its identity, so every screen is rebuilt in the new colours.
    /// Debounced, because a colour wheel changes the choice on every frame of
    /// a drag and a rebuild per frame would reload every tab's data.
    @Published private(set) var epoch = 0
    private var pending: Task<Void, Never>?

    private init() {
        choice = SRPaletteChoice.stored
    }

    var palette: SRPalette { SRPaint.current.palette }

    func update(_ change: (inout SRPaletteChoice) -> Void) {
        var next = choice
        change(&next)
        guard next != choice else { return }
        // Picked just now, Daylight starts at the hour it is; while a colour
        // is being changed the hour stays where it was.
        let phase = next.preset == choice.preset ? SRPaint.current.phase : SRDayClock.phase()
        choice = next
        UserDefaults.standard.set(next.raw, forKey: SRPaletteChoice.key)
        SRPaint.current = SRPaint(next, phase: phase)
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self else { return }
            self.epoch += 1
            self.shareWithWidgets()
        }
    }

    /// Daylight, moved on to the part of the day it is now. Only from
    /// `SRDayClock`, which knows when that is safe: a new epoch builds every
    /// screen again.
    func turn(to phase: SRDayPhase) {
        guard choice.preset == SRLooks.daylightID, phase != SRPaint.current.phase else { return }
        SRPaint.current = SRPaint(choice, phase: phase)
        epoch += 1
    }

    /// Leave the widgets' colours on the shelf, and reload them if those
    /// changed. Also at launch, so a phone updated to this build gets its
    /// palette onto the Home Screen without visiting the sheet.
    func shareWithWidgets() {
        if FamilyShelf.save(SRPaint.current.still.widget, .palette) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// The icon the choice asks for: the palette's own, or the primary.
    var wantedIcon: String? {
        choice.iconFollows ? SRPaint.current.palette.icon : nil
    }

    /// Change the Home Screen icon to match. Only when the Colours sheet
    /// closes: iOS says so in an alert every time, and one alert per palette
    /// tapped through would be a nuisance. Never in the screenshot harness,
    /// where that alert would sit over every later shot, and never for
    /// somebody who opened the sheet to look and chose nothing: Daylight came
    /// to them, and their icon did not ask to change.
    func syncIcon() {
        guard !SRDemo.isShowcase, UserDefaults.standard.string(forKey: SRPaletteChoice.key) != nil else { return }
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.applicationState == .active,
              app.alternateIconName != wantedIcon else { return }
        app.setAlternateIconName(wantedIcon) { _ in }
    }
}
