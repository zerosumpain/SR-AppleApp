import SwiftUI

/// A look as the picker shows it: a small drawing of a page IN it. The sentence,
/// the house with everybody round it, the line, three stops. All of it from the
/// look's own colours, by the rules the pages are drawn by (`SRInks`,
/// `SRPalette.lamp`, `SRPoster`), so a card is what the app would be.
///
/// Daylight is four of them side by side, dawn to night: one page, going
/// through the day.
///
/// Equatable, and used so: working out nineteen looks' colours takes a moment,
/// and a wheel being turned below asks for the whole sheet again every frame.
struct SRLookPicture: View, Equatable {
    /// One look, or Daylight's parts of the day.
    let looks: [SRPalette]
    let dark: Bool
    /// How strongly the reader has the light set.
    var glow = 1.0

    /// What it is drawn at; the card scales it.
    static let size = CGSize(width: 138, height: 196)

    var body: some View {
        let pages = looks.map { SRLookPage($0, dark: dark, glow: glow) }
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
            for (index, page) in pages.enumerated() {
                // Each covers the rest of the one before it, so no sliver of
                // the card shows between two.
                let from = Self.size.width * CGFloat(index) / CGFloat(pages.count)
                context.drawLayer { layer in
                    layer.clip(to: Path(CGRect(x: from, y: 0, width: Self.size.width - from, height: Self.size.height)))
                    page.draw(in: &layer)
                }
            }
        }
        .aspectRatio(Self.size.width / Self.size.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The page on one card, in one look and one mode.
private struct SRLookPage {
    private let palette: SRPalette
    private let dark: Bool
    private let glow: Double
    private let inks: SRInks
    private let posters: [SRPoster]
    /// The other half of every colour, for the posters whose words are in it.
    private let turned: SRInks?

    init(_ palette: SRPalette, dark: Bool, glow: Double) {
        self.palette = palette
        self.dark = dark
        self.glow = glow
        inks = SRInks(palette, dark: dark)
        posters = palette.posters(on: .home, dark: dark)
        turned = posters.contains { $0.dark != dark } ? SRInks(palette, dark: !dark) : nil
    }

    // Where things are, on a card `SRLookPicture.size`.
    private static let wide = SRLookPicture.size.width
    private static let tall = SRLookPicture.size.height
    private static let house = CGPoint(x: 69, y: 73)
    private static let orbit = CGSize(width: 55, height: 33)
    private static let sections: [CGFloat] = [0, 117, 161]
    private static let line: CGFloat = 21

    /// What section `index` is drawn in.
    private struct Ink {
        let words: UInt32
        let soft: UInt32
        let muted: Double
        let accent: UInt32
        let poster: SRPoster?
    }

    private func ink(_ index: Int) -> Ink {
        let poster = posters.isEmpty ? nil : posters[min(index, posters.count - 1)]
        let dark = poster?.dark ?? self.dark, inks = dark == self.dark ? self.inks : turned ?? self.inks
        return Ink(words: palette.ink.at(dark: dark), soft: palette.inkSecondary.at(dark: dark), muted: inks.muted, accent: inks.accent, poster: poster)
    }

    func draw(in context: inout GraphicsContext) {
        ground(&context)
        let top = ink(0)
        bar(&context, 12, 14, 38, 5.4, top.words)
        bar(&context, 54, 14, 62, 5.4, top.soft, 0.55)
        bar(&context, 12, 25, 28, 5.4, top.soft, 0.55)
        bar(&context, 44, 25, 46, 5.4, top.words)
        rings(&context, top)
        thread(&context)
        home(&context, top)
        stops(&context)
    }

    // MARK: - The page

    private func ground(_ context: inout GraphicsContext) {
        let page = CGRect(origin: .zero, size: SRLookPicture.size)
        guard posters.isEmpty else {
            for (index, top) in Self.sections.enumerated() {
                let rest = CGRect(x: 0, y: top, width: page.width, height: page.height - top)
                context.fill(Path(rest), with: .color(SRRGB.color(posters[min(index, posters.count - 1)].ground)))
            }
            return
        }
        context.fill(Path(page), with: .color(SRRGB.color(palette.paper.at(dark: dark))))
        if let sky = palette.scene.sky?.at(dark: dark) {
            context.fill(Path(page), with: .linearGradient(Gradient(colors: sky.map { SRRGB.color($0) }), startPoint: .zero, endPoint: CGPoint(x: 0, y: page.height)))
        }
        if dark, palette.scene.stars {
            for star in SRStars.sky {
                dot(&context, CGPoint(x: star.x / 402 * page.width, y: star.y / 874 * page.height), star.radius * 0.6, SRRGB.white, star.light)
            }
        }
        guard let lamp = palette.lamp(on: .home, dark: dark) else { return }
        if let second = lamp.second { light(&context, second, lamp.secondStrength * glow, CGPoint(x: page.width, y: 26), 104) }
        light(&context, lamp.colour, lamp.strength * glow, Self.house, 114)
        if let core = lamp.core { light(&context, core, lamp.coreStrength * glow, Self.house, 45) }
    }

    /// The orbit: three thin rings, or on a poster a target.
    private func rings(_ context: inout GraphicsContext, _ ink: Ink) {
        func ring(_ share: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: Self.house.x - Self.orbit.width * share, y: Self.house.y - Self.orbit.height * share,
                                   width: Self.orbit.width * share * 2, height: Self.orbit.height * share * 2))
        }
        let shares: [CGFloat] = [1, 0.63, 0.27]
        if let poster = ink.poster {
            for (share, colour) in zip(shares, poster.target) { context.fill(ring(share), with: .color(SRRGB.color(colour))) }
        } else {
            for share in shares {
                let style = StrokeStyle(lineWidth: 0.8, dash: share == 0.63 ? [2, 2.4] : [])
                context.stroke(ring(share), with: .color(SRRGB.color(ink.words, alpha: 0.2)), style: style)
            }
        }
    }

    /// The line, from the house to the foot of the card.
    private func thread(_ context: inout GraphicsContext) {
        var path = Path()
        path.move(to: Self.house)
        path.addCurve(to: CGPoint(x: Self.line, y: 125), control1: CGPoint(x: Self.house.x, y: Self.house.y + 26),
                      control2: CGPoint(x: Self.line, y: Self.house.y + 21))
        path.addLine(to: CGPoint(x: Self.line, y: Self.tall + 4))
        let style = StrokeStyle(lineWidth: 2.6, lineCap: .round)
        guard posters.isEmpty else {
            for (index, top) in Self.sections.enumerated() {
                let foot = index + 1 < Self.sections.count ? Self.sections[index + 1] : Self.tall
                context.drawLayer { layer in
                    layer.clip(to: Path(CGRect(x: 0, y: top, width: Self.wide, height: foot - top)))
                    layer.stroke(path, with: .color(SRRGB.color(posters[min(index, posters.count - 1)].line)), style: style)
                }
            }
            return
        }
        let ramp = palette.scene.line?.at(dark: dark) ?? [hue(.family).onPage, inks.accent, hue(.trips).onPage]
        context.stroke(path, with: .linearGradient(Gradient(colors: ramp.map { SRRGB.color($0) }), startPoint: CGPoint(x: 0, y: Self.house.y),
                                                   endPoint: CGPoint(x: 0, y: Self.tall)), style: style)
    }

    /// The house, and everybody at it but one.
    private func home(_ context: inout GraphicsContext, _ ink: Ink) {
        let at = Self.house, top = ink.poster?.mark ?? inks.house.top, foot = ink.poster?.mark ?? inks.house.foot
        if !palette.scene.flat { light(&context, top, 0.5, at, 17) }
        disc(&context, at, 9.4, top, foot)
        symbol(&context, "house.fill", at, 11, ink.poster?.onMark ?? inks.house.symbol)
        let places = [CGPoint(x: -15.5, y: -9.5), CGPoint(x: 15.5, y: -9.5), CGPoint(x: -15.5, y: 9.5), CGPoint(x: 15.5, y: 9.5)]
        for (index, place) in places.enumerated() {
            face(&context, CGPoint(x: at.x + place.x, y: at.y + place.y), 5.9, index)
        }
        face(&context, CGPoint(x: at.x + 33, y: at.y - 26), 5.2, 4)
    }

    private func stops(_ context: inout GraphicsContext) {
        let near = ink(1), far = ink(2), x = Self.line

        mark(&context, CGPoint(x: x, y: 131), "house.fill", .family, near)
        words(&context, 131, 34, 46, near)
        for index in [2, 1, 0] { face(&context, CGPoint(x: 106.2 + CGFloat(index) * 7.4, y: 131), 4.4, index) }

        mark(&context, CGPoint(x: x, y: 149), "heart.fill", .health, near)
        words(&context, 149, 26, 38, near)
        bar(&context, 110, 143.6, 16, 4.4, near.poster == nil ? hue(.health).onPage : near.words)
        var trend = Path()
        trend.addLines([CGPoint(x: 98, y: 155.5), CGPoint(x: 105, y: 153.6), CGPoint(x: 112, y: 154.6), CGPoint(x: 119, y: 151.6), CGPoint(x: 126, y: 152.6)])
        context.stroke(trend, with: .color(SRRGB.color(near.poster?.mark ?? hue(.health).onPage)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))

        let behind = far.poster?.ground ?? palette.scene.sky?.at(dark: dark).last ?? palette.paper.at(dark: dark)
        dot(&context, CGPoint(x: x, y: 177), 5.4, far.poster?.mark ?? far.accent)
        dot(&context, CGPoint(x: x, y: 177), 3, behind)
        words(&context, 177, 42, 30, far)
        bar(&context, 108, 174.8, 18, 4.4, far.accent)
    }

    // MARK: - What it is drawn with

    private func hue(_ key: SRHueKey) -> SRInks.Hue {
        inks.hues[key] ?? SRInks.Hue(onPage: inks.accent, markTop: inks.accent, markFoot: inks.accent, onMark: palette.paper.at(dark: dark))
    }

    /// A stroke standing for words.
    private func bar(_ context: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ colour: UInt32, _ alpha: Double = 1) {
        context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: height / 2), with: .color(SRRGB.color(colour, alpha: alpha)))
    }

    private func words(_ context: inout GraphicsContext, _ y: CGFloat, _ title: CGFloat, _ detail: CGFloat, _ ink: Ink) {
        bar(&context, 34, y - 5.2, title, 4.4, ink.words)
        bar(&context, 34, y + 2.2, detail, 3, ink.words, ink.muted)
    }

    private func circle(_ at: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
    }

    private func dot(_ context: inout GraphicsContext, _ at: CGPoint, _ radius: CGFloat, _ colour: UInt32, _ alpha: Double = 1) {
        context.fill(circle(at, radius), with: .color(SRRGB.color(colour, alpha: alpha)))
    }

    private func disc(_ context: inout GraphicsContext, _ at: CGPoint, _ radius: CGFloat, _ top: UInt32, _ foot: UInt32) {
        context.fill(circle(at, radius), with: .linearGradient(Gradient(colors: [SRRGB.color(top), SRRGB.color(foot)]),
                                                               startPoint: CGPoint(x: at.x - radius, y: at.y - radius), endPoint: CGPoint(x: at.x + radius, y: at.y + radius)))
    }

    private func light(_ context: inout GraphicsContext, _ colour: UInt32, _ strength: Double, _ at: CGPoint, _ radius: CGFloat) {
        guard strength > 0 else { return }
        context.fill(circle(at, radius), with: .radialGradient(SRLight.fall(colour, strength), center: at, startRadius: 0, endRadius: radius))
    }

    private func symbol(_ context: inout GraphicsContext, _ name: String, _ at: CGPoint, _ side: CGFloat, _ colour: UInt32) {
        var picture = context.resolve(Image(systemName: name))
        guard picture.size.width > 0, picture.size.height > 0 else { return }
        picture.shading = .color(SRRGB.color(colour))
        let scale = side / max(picture.size.width, picture.size.height)
        let width = picture.size.width * scale, height = picture.size.height * scale
        context.draw(picture, in: CGRect(x: at.x - width / 2, y: at.y - height / 2, width: width, height: height))
    }

    private func face(_ context: inout GraphicsContext, _ at: CGPoint, _ radius: CGFloat, _ index: Int) {
        guard !palette.people.isEmpty else { return }
        dot(&context, at, radius + 1, SRRGB.white)
        dot(&context, at, radius, palette.people[index % palette.people.count])
    }

    private func mark(_ context: inout GraphicsContext, _ at: CGPoint, _ name: String, _ key: SRHueKey, _ ink: Ink) {
        let hue = hue(key)
        if let poster = ink.poster {
            let own = palette.picked.contains(key) ? poster.own(palette.hue(key).base) : (mark: poster.mark, onMark: poster.onMark)
            dot(&context, at, 7, own.mark)
            symbol(&context, name, at, 8, own.onMark)
        } else {
            disc(&context, at, 7, hue.markTop, hue.markFoot)
            symbol(&context, name, at, 8, hue.onMark)
        }
    }
}
