import SwiftUI

/// The sky, drawn afresh each time the clock ticks: a still picture whenever
/// a climb isn't on.
struct SkyHopSkyView: View {
    @ObservedObject var clock: SkyHopClock
    let game: SkyHopGame
    let calm: Bool

    var body: some View {
        let scene = SkyHopScene(run: game.run, bursts: game.bursts, marker: game.marker, waiting: game.standing > 0, calm: calm)
        Canvas(rendersAsynchronously: false) { context, size in
            scene.draw(in: context, size: size)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One frame, as values: drawn, never kept.
struct SkyHopScene {
    let run: SkyHopRun
    let bursts: [SkyHopBurst]
    let marker: Int?
    let waiting: Bool
    /// Reduce Motion: no stretching, no drifting scenery, no sparkles.
    let calm: Bool

    func draw(in context: GraphicsContext, size: CGSize) {
        let unit = size.width / CGFloat(SkyHopRules.width)
        drawSky(context, size: size)
        drawMarker(context, size: size, unit: unit)
        for platform in run.platforms { drawPlatform(context, platform, size: size, unit: unit) }
        for star in run.stars { drawStar(context, star, size: size, unit: unit) }
        for gift in run.gifts { drawGift(context, gift, size: size, unit: unit) }
        for cloud in run.clouds { drawCloud(context, cloud, size: size, unit: unit) }
        drawHopper(context, size: size, unit: unit)
        if !calm { drawBursts(context, size: size, unit: unit) }
        if waiting { drawReady(context, size: size) }
    }

    /// Where a place in the world is on the screen.
    private func point(_ x: Double, _ y: Double, _ size: CGSize, _ unit: CGFloat) -> CGPoint {
        CGPoint(x: CGFloat(x) * unit, y: size.height - CGFloat(y - run.camera) * unit)
    }

    private func onScreen(_ p: CGPoint, _ size: CGSize, _ unit: CGFloat) -> Bool {
        p.y > -unit * 2 && p.y < size.height + unit * 2
    }

    private func disc(_ centre: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }

    /// A steady 0..<1 for each `i`.
    private static func scatter(_ i: Int) -> Double {
        let x = sin(Double(i) * 12.9898) * 43758.5453
        return x - x.rounded(.down)
    }

    // MARK: - Scenery

    private func drawSky(_ c: GraphicsContext, size: CGSize) {
        let colours = SkyHopPaint.sky(at: run.camera)
        c.fill(Path(CGRect(origin: .zero, size: size)),
               with: .linearGradient(Gradient(colors: colours), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        let night = SkyHopPaint.night(at: run.camera)
        if night > 0 {
            for i in 0..<26 {
                let at = CGPoint(x: size.width * CGFloat(Self.scatter(i)), y: size.height * CGFloat(Self.scatter(i + 50)))
                let strength = night * (0.3 + 0.5 * Self.scatter(i + 90))
                c.fill(disc(at, 1.2), with: .color(Color.white.opacity(strength)))
            }
        }
        if !calm { drawPuffs(c, size: size, strength: 0.28 * (1 - night)) }
    }

    /// Fair-weather clouds a long way off, going by more slowly than the
    /// platforms. Pale and high, so never taken for a storm.
    private func drawPuffs(_ c: GraphicsContext, size: CGSize, strength: Double) {
        guard strength > 0.02 else { return }
        let span = Double(size.height) * 1.3
        for i in 0..<4 {
            let drift = run.camera * 9 + span * (Double(i) / 4 + 0.1 * Self.scatter(i))
            let y = CGFloat(drift.truncatingRemainder(dividingBy: span)) - size.height * 0.15
            let x = size.width * CGFloat(0.1 + 0.8 * Self.scatter(i + 20))
            let r = size.width * CGFloat(0.06 + 0.03 * Self.scatter(i + 40))
            var puff = disc(CGPoint(x: x, y: y), r)
            puff.addPath(disc(CGPoint(x: x + r * 1.1, y: y + r * 0.25), r * 0.75))
            puff.addPath(disc(CGPoint(x: x - r * 1.1, y: y + r * 0.3), r * 0.7))
            c.fill(puff, with: .color(Color.white.opacity(strength)))
        }
    }

    /// A dashed line across the sky at your own best height.
    private func drawMarker(_ c: GraphicsContext, size: CGSize, unit: CGFloat) {
        guard let marker else { return }
        let y = point(0, Double(marker), size, unit).y
        guard y > -20, y < size.height + 20 else { return }
        var line = Path()
        line.move(to: CGPoint(x: 0, y: y))
        line.addLine(to: CGPoint(x: size.width, y: y))
        c.stroke(line, with: .color(SkyHopPaint.gold), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
        let words = Text("Your best: \(marker) m").font(SR.Text.label()).foregroundColor(SkyHopPaint.ink)
        let label = c.resolve(words)
        let wide = label.measure(in: size)
        let box = CGRect(x: 8, y: y - wide.height - 8, width: wide.width + 14, height: wide.height + 5)
        c.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(SkyHopPaint.gold))
        c.draw(label, at: CGPoint(x: box.midX, y: box.midY))
    }

    private func drawReady(_ c: GraphicsContext, size: CGSize) {
        let words = Text("Ready?").font(SR.Text.figure(34)).foregroundColor(Color.white)
        let label = c.resolve(words)
        let wide = label.measure(in: size)
        let centre = CGPoint(x: size.width / 2, y: size.height * 0.3)
        let box = CGRect(x: centre.x - wide.width / 2 - 18, y: centre.y - wide.height / 2 - 8,
                         width: wide.width + 36, height: wide.height + 16)
        c.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(Color.black.opacity(0.45)))
        c.draw(label, at: centre)
    }

    // MARK: - Platforms

    private func drawPlatform(_ context: GraphicsContext, _ p: SkyHopPlatform, size: CGSize, unit: CGFloat) {
        var at = point(p.x(at: run.time), p.y, size, unit)
        var c = context
        if p.kind == .grass {
            drawGrass(c, top: at.y, size: size, unit: unit)
            return
        }
        if let broken = p.brokenAt {
            // It drops away and fades.
            let age = run.time - broken
            guard age < 0.5 else { return }
            c.opacity = 1 - age / 0.5
            if !calm { at.y += CGFloat(age * age * 14) * unit }
        } else if let pressed = p.pressedAt, !calm, run.time - pressed < 0.16 {
            at.y += unit * CGFloat(0.12 * (1 - (run.time - pressed) / 0.16))
        }
        guard onScreen(at, size, unit) else { return }
        let half = CGFloat(p.half) * unit
        let bar = CGRect(x: at.x - half, y: at.y, width: half * 2, height: unit * 0.42)
        let shape = Path(roundedRect: bar, cornerRadius: unit * 0.21)
        c.fill(shape, with: .color(SkyHopPaint.platform(p.kind)))
        c.stroke(shape, with: .color(SkyHopPaint.ink.opacity(0.35)), lineWidth: 1)
        drawBadge(c, p.kind, bar: bar, unit: unit)
    }

    /// What tells the kinds apart without relying on their colour.
    private func drawBadge(_ c: GraphicsContext, _ kind: SkyHopPlatform.Kind, bar: CGRect, unit: CGFloat) {
        let ink = GraphicsContext.Shading.color(SkyHopPaint.ink.opacity(0.6))
        var mark = Path()
        switch kind {
        case .grass, .solid:
            return
        case .moving:
            // An arrowhead at each end.
            let r = unit * 0.1
            mark.move(to: CGPoint(x: bar.minX + unit * 0.36, y: bar.midY - r))
            mark.addLine(to: CGPoint(x: bar.minX + unit * 0.24, y: bar.midY))
            mark.addLine(to: CGPoint(x: bar.minX + unit * 0.36, y: bar.midY + r))
            mark.move(to: CGPoint(x: bar.maxX - unit * 0.36, y: bar.midY - r))
            mark.addLine(to: CGPoint(x: bar.maxX - unit * 0.24, y: bar.midY))
            mark.addLine(to: CGPoint(x: bar.maxX - unit * 0.36, y: bar.midY + r))
        case .crumbling:
            // Cracks.
            for k in 1...3 {
                let x = bar.minX + bar.width * CGFloat(k) / 4
                mark.move(to: CGPoint(x: x - unit * 0.06, y: bar.minY))
                mark.addLine(to: CGPoint(x: x + unit * 0.07, y: bar.midY))
                mark.addLine(to: CGPoint(x: x - unit * 0.04, y: bar.maxY))
            }
        case .springy:
            // A coil standing on it.
            let left = bar.midX - unit * 0.28
            mark.move(to: CGPoint(x: left, y: bar.minY))
            for k in 1...4 {
                let y = k % 2 == 1 ? bar.minY - unit * 0.26 : bar.minY
                mark.addLine(to: CGPoint(x: left + unit * 0.14 * CGFloat(k), y: y))
            }
        }
        c.stroke(mark, with: ink, style: StrokeStyle(lineWidth: max(1.5, unit * 0.06), lineCap: .round, lineJoin: .round))
    }

    private func drawGrass(_ c: GraphicsContext, top: CGFloat, size: CGSize, unit: CGFloat) {
        guard top < size.height + unit else { return }
        let ground = CGRect(x: 0, y: top, width: size.width, height: max(0, size.height - top) + unit)
        c.fill(Path(ground), with: .color(SkyHopPaint.grassDark))
        c.fill(Path(CGRect(x: 0, y: top, width: size.width, height: unit * 0.3)), with: .color(SkyHopPaint.grass))
    }

    // MARK: - Things to pick up, and clouds

    private func drawStar(_ c: GraphicsContext, _ star: SkyHopStar, size: CGSize, unit: CGFloat) {
        let at = point(star.x, star.y, size, unit)
        guard onScreen(at, size, unit) else { return }
        var path = Path()
        for k in 0..<10 {
            let r = unit * (k % 2 == 0 ? 0.38 : 0.17)
            let angle = Double(k) * Double.pi / 5 - Double.pi / 2
            let corner = CGPoint(x: at.x + r * CGFloat(cos(angle)), y: at.y + r * CGFloat(sin(angle)))
            if k == 0 { path.move(to: corner) } else { path.addLine(to: corner) }
        }
        path.closeSubpath()
        c.fill(path, with: .color(SkyHopPaint.gold))
        c.stroke(path, with: .color(SkyHopPaint.ink.opacity(0.4)), lineWidth: 1)
    }

    private func drawGift(_ c: GraphicsContext, _ gift: SkyHopGift, size: CGSize, unit: CGFloat) {
        let at = point(gift.x, gift.y, size, unit)
        guard onScreen(at, size, unit) else { return }
        let bubble = disc(at, unit * 0.48)
        c.fill(bubble, with: .color(Color.white))
        c.stroke(bubble, with: .color(SkyHopPaint.body), lineWidth: 2)
        let side = unit * 0.5
        var picture = c.resolve(Image(systemName: SkyHopPaint.icon(gift.power)))
        picture.shading = .color(SkyHopPaint.body)
        let whole = picture.size
        let scale = side / max(1, max(whole.width, whole.height))
        let box = CGSize(width: whole.width * scale, height: whole.height * scale)
        c.draw(picture, in: CGRect(x: at.x - box.width / 2, y: at.y - box.height / 2, width: box.width, height: box.height))
    }

    private func drawCloud(_ c: GraphicsContext, _ cloud: SkyHopCloud, size: CGSize, unit: CGFloat) {
        let x = cloud.x(at: run.time)
        for shift in copies(x, near: 1.2) {
            let at = point(x + shift, cloud.y, size, unit)
            guard onScreen(at, size, unit) else { continue }
            drawStorm(c, at: at, unit: unit)
        }
    }

    private func drawStorm(_ c: GraphicsContext, at: CGPoint, unit: CGFloat) {
        var puffs = disc(CGPoint(x: at.x - unit * 0.42, y: at.y + unit * 0.08), unit * 0.32)
        puffs.addPath(disc(CGPoint(x: at.x + unit * 0.42, y: at.y + unit * 0.08), unit * 0.32))
        puffs.addPath(disc(CGPoint(x: at.x, y: at.y - unit * 0.1), unit * 0.46))
        c.fill(puffs, with: .color(SkyHopPaint.storm))
        let foot = CGRect(x: at.x - unit * 0.6, y: at.y + unit * 0.14, width: unit * 1.2, height: unit * 0.26)
        c.fill(Path(roundedRect: foot, cornerRadius: unit * 0.13), with: .color(SkyHopPaint.stormDark))
        var bolt = Path()
        bolt.move(to: CGPoint(x: at.x + unit * 0.1, y: at.y - unit * 0.1))
        bolt.addLine(to: CGPoint(x: at.x - unit * 0.16, y: at.y + unit * 0.3))
        bolt.addLine(to: CGPoint(x: at.x, y: at.y + unit * 0.3))
        bolt.addLine(to: CGPoint(x: at.x - unit * 0.08, y: at.y + unit * 0.66))
        bolt.addLine(to: CGPoint(x: at.x + unit * 0.2, y: at.y + unit * 0.2))
        bolt.addLine(to: CGPoint(x: at.x + unit * 0.03, y: at.y + unit * 0.2))
        bolt.closeSubpath()
        c.fill(bolt, with: .color(SkyHopPaint.gold))
    }

    /// Something half over an edge shows on both sides.
    private func copies(_ x: Double, near reach: Double) -> [Double] {
        if x < reach { return [0, SkyHopRules.width] }
        if x > SkyHopRules.width - reach { return [0, -SkyHopRules.width] }
        return [0]
    }

    // MARK: - The hopper

    private func drawHopper(_ c: GraphicsContext, size: CGSize, unit: CGFloat) {
        let hopper = run.hopper
        for shift in copies(hopper.x, near: 0.9) {
            var here = c
            let feet = point(hopper.x + shift, hopper.y, size, unit)
            here.translateBy(x: feet.x, y: feet.y)
            if hopper.zapped && !calm { here.rotate(by: .radians(run.time * 7)) }
            if hopper.balloon > 0 { drawBalloon(here, unit: unit) }
            if hopper.shield { drawShield(here, unit: unit) }
            if !calm {
                // Squashed as it lands, stretched as it goes.
                let since = run.time - hopper.hoppedAt
                let squash = since < 0.12 ? 0.22 * (1 - since / 0.12) : 0
                let stretch = min(0.14, abs(hopper.vy) / 150)
                let tall = CGFloat(1 + stretch - squash)
                here.scaleBy(x: 1 / tall, y: tall)
            }
            drawBody(here, hopper, unit: unit)
        }
    }

    /// Round, orange and big-eyed, with two springy feelers. Its feet are at
    /// the origin.
    private func drawBody(_ c: GraphicsContext, _ hopper: SkyHopper, unit: CGFloat) {
        let look = CGFloat(max(-1, min(1, hopper.vx / SkyHopRules.topSpeed)))
        let edge = GraphicsContext.Shading.color(SkyHopPaint.ink)
        var feelers = Path()
        for side in [CGFloat(-1), CGFloat(1)] {
            feelers.move(to: CGPoint(x: side * unit * 0.16, y: -unit * 0.86))
            feelers.addQuadCurve(to: CGPoint(x: side * unit * 0.3 - look * unit * 0.14, y: -unit * 1.2),
                                 control: CGPoint(x: side * unit * 0.14, y: -unit * 1.12))
        }
        c.stroke(feelers, with: edge, style: StrokeStyle(lineWidth: unit * 0.06, lineCap: .round))
        for side in [CGFloat(-1), CGFloat(1)] {
            c.fill(disc(CGPoint(x: side * unit * 0.3 - look * unit * 0.14, y: -unit * 1.2), unit * 0.08), with: .color(SkyHopPaint.gold))
            let foot = CGRect(x: side * unit * 0.2 - unit * 0.15, y: -unit * 0.16, width: unit * 0.3, height: unit * 0.16)
            let shoe = hopper.boots > 0 ? SkyHopPaint.springy : SkyHopPaint.ink
            c.fill(Path(ellipseIn: foot), with: .color(shoe))
        }
        let middle = CGPoint(x: 0, y: -unit * 0.5)
        c.fill(disc(middle, unit * 0.42), with: .color(SkyHopPaint.body))
        c.fill(disc(CGPoint(x: look * unit * 0.08, y: -unit * 0.36), unit * 0.22), with: .color(SkyHopPaint.belly))
        c.stroke(disc(middle, unit * 0.42), with: .color(SkyHopPaint.ink.opacity(0.5)), lineWidth: 1)
        for side in [CGFloat(-1), CGFloat(1)] {
            let eye = CGPoint(x: side * unit * 0.15 + look * unit * 0.1, y: -unit * 0.62)
            c.fill(disc(eye, unit * 0.12), with: .color(Color.white))
            c.fill(disc(CGPoint(x: eye.x + look * unit * 0.04, y: eye.y - unit * 0.01), unit * 0.06), with: edge)
        }
    }

    private func drawBalloon(_ c: GraphicsContext, unit: CGFloat) {
        var string = Path()
        string.move(to: CGPoint(x: 0, y: -unit * 0.9))
        string.addLine(to: CGPoint(x: 0, y: -unit * 1.7))
        c.stroke(string, with: .color(SkyHopPaint.ink), lineWidth: 1.5)
        let skin = CGRect(x: -unit * 0.5, y: -unit * 2.8, width: unit, height: unit * 1.15)
        c.fill(Path(ellipseIn: skin), with: .color(SkyHopPaint.springy))
        c.fill(Path(ellipseIn: CGRect(x: -unit * 0.28, y: -unit * 2.62, width: unit * 0.2, height: unit * 0.3)),
               with: .color(Color.white.opacity(0.6)))
    }

    private func drawShield(_ c: GraphicsContext, unit: CGFloat) {
        let bubble = disc(CGPoint(x: 0, y: -unit * 0.55), unit * 0.82)
        c.fill(bubble, with: .color(SkyHopPaint.shield.opacity(0.22)))
        c.stroke(bubble, with: .color(SkyHopPaint.shield), lineWidth: 2)
    }

    // MARK: - Flourishes

    private func drawBursts(_ c: GraphicsContext, size: CGSize, unit: CGFloat) {
        for burst in bursts {
            let age = run.time - burst.born
            guard age >= 0, age < SkyHopBurst.lifetime else { continue }
            let t = CGFloat(age / SkyHopBurst.lifetime)
            let at = point(burst.x, burst.y, size, unit)
            let colour = tint(burst.kind)
            for k in 0..<8 {
                let angle = Double(k) * Double.pi / 4 + 0.3
                let far = unit * (0.4 + 1.1 * t)
                let spot = CGPoint(x: at.x + far * CGFloat(cos(angle)), y: at.y + far * CGFloat(sin(angle)))
                c.fill(disc(spot, unit * 0.1 * (1 - t * 0.6)), with: .color(colour.opacity(Double(1 - t))))
            }
        }
    }

    private func tint(_ kind: SkyHopBurst.Kind) -> Color {
        switch kind {
        case .star, .zap: return SkyHopPaint.gold
        case .gift: return SkyHopPaint.shield
        case .puff: return SkyHopPaint.crumbling
        }
    }
}
