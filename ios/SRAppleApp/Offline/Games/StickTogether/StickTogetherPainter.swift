import SwiftUI

/// Draws one frame of a level into a canvas. Everything is a plain shape
/// drawn here: blobs with faces, goo with a slow wave, planks and plates.
struct StickTogetherPainter {
    let picture: StickTogetherPicture
    let plan: StickTogetherLevel
    /// My blob, or nil for a spectator.
    let me: Int?
    let names: [String]
    /// Seconds, for the goo and for blinking. Any steady clock will do.
    let time: Double
    /// Points to a tile.
    let unit: CGFloat

    private var world: StickTogetherWorld { picture.world }

    /// A plate, its gate and its bridge share a colour and a number of dots.
    static func colour(_ channel: Int) -> Color {
        switch channel {
        case 0: return SR.warn
        case 1: return SR.accent
        case 2: return SR.error
        default: return SR.inkSecondary
        }
    }

    // MARK: - Units

    private func length(_ units: Int) -> CGFloat { CGFloat(units) / 1000 * unit }

    private func length(_ units: Double) -> CGFloat { CGFloat(units) / 1000 * unit }

    private func rect(_ box: StickTogetherLevel.Box) -> CGRect {
        CGRect(x: length(box.x), y: length(box.y), width: length(box.w), height: length(box.h))
    }

    private func tileRect(_ column: Int, _ row: Int) -> CGRect {
        CGRect(x: CGFloat(column) * unit, y: CGFloat(row) * unit, width: unit, height: unit)
    }

    // MARK: - The frame

    func draw(in context: inout GraphicsContext, size: CGSize) {
        drawDoor(in: &context)
        drawCheckpoints(in: &context)
        drawTiles(in: &context)
        drawPlates(in: &context)
        drawLifts(in: &context)
        drawBlocks(in: &context)
        drawRope(in: &context)
        drawBlobs(in: &context)
        drawKey(in: &context)
        drawGoo(in: &context, size: size)
    }

    // MARK: - Ground, gates, bridges

    private func drawTiles(in context: inout GraphicsContext) {
        var walls = Path()
        var tops = Path()
        for row in 0..<plan.rows {
            for column in 0..<StickTogetherLevel.columns {
                let tile = plan.tile(column, row)
                switch tile {
                case .air, .goo:
                    break
                case .wall, .step:
                    guard world.isSolid(tile) else { continue }
                    // A hair over, so two tiles never show a seam.
                    walls.addRect(tileRect(column, row).insetBy(dx: -0.3, dy: -0.3))
                    let above = plan.tile(column, row - 1)
                    if row > 0, above != .goo, !world.isSolid(above) {
                        tops.addRect(CGRect(x: CGFloat(column) * unit, y: CGFloat(row) * unit, width: unit, height: unit * 0.14))
                    }
                case .gate(let channel):
                    drawGate(tileRect(column, row), channel: channel, solid: world.isSolid(tile), in: &context)
                case .bridge(let channel):
                    drawBridge(tileRect(column, row), channel: channel, solid: world.isSolid(tile), in: &context)
                }
            }
        }
        context.fill(walls, with: .color(SR.ink.opacity(0.78)))
        context.fill(tops, with: .color(SR.accent))
    }

    private func drawGate(_ rect: CGRect, channel: Int, solid: Bool, in context: inout GraphicsContext) {
        let tone = Self.colour(channel)
        let bar = CGRect(x: rect.midX - unit * 0.3, y: rect.minY, width: unit * 0.6, height: rect.height)
        if solid {
            context.fill(Path(bar), with: .color(tone))
            drawDots(channel, at: CGPoint(x: rect.midX, y: rect.midY), colour: SR.paper, in: &context)
        } else {
            let dash = StrokeStyle(lineWidth: 1.5, dash: [3, 4])
            context.stroke(Path(bar), with: .color(tone.opacity(0.45)), style: dash)
        }
    }

    private func drawBridge(_ rect: CGRect, channel: Int, solid: Bool, in context: inout GraphicsContext) {
        let tone = Self.colour(channel)
        if solid {
            context.fill(Path(rect.insetBy(dx: -0.3, dy: 0)), with: .color(tone))
            drawDots(channel, at: CGPoint(x: rect.midX, y: rect.midY), colour: SR.paper, in: &context)
        } else {
            let dash = StrokeStyle(lineWidth: 1.5, dash: [3, 4])
            context.stroke(Path(rect.insetBy(dx: 1, dy: 1)), with: .color(tone.opacity(0.45)), style: dash)
        }
    }

    /// One to four dots, so a plate and its gate match without colour.
    private func drawDots(_ channel: Int, at centre: CGPoint, colour: Color, in context: inout GraphicsContext) {
        let count = channel + 1
        let side = unit * 0.13
        let step = unit * 0.19
        var dots = Path()
        for index in 0..<count {
            let y = centre.y + (CGFloat(index) - CGFloat(count - 1) / 2) * step
            dots.addEllipse(in: CGRect(x: centre.x - side / 2, y: y - side / 2, width: side, height: side))
        }
        context.fill(dots, with: .color(colour))
    }

    // MARK: - Goo

    private func drawGoo(in context: inout GraphicsContext, size: CGSize) {
        var goo = Path()
        for row in 0..<plan.rows {
            for column in 0..<StickTogetherLevel.columns where plan.tile(column, row) == .goo {
                goo.addPath(gooTile(column, row))
            }
        }
        context.fill(goo, with: .color(SR.good.opacity(0.85)))
    }

    private func gooTile(_ column: Int, _ row: Int) -> Path {
        let rect = tileRect(column, row)
        guard row == 0 || plan.tile(column, row - 1) != .goo else { return Path(rect) }
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for part in 0...6 {
            let x = rect.minX + rect.width * CGFloat(part) / 6
            let phase = Double(x / unit) * 3.2 + time * 2.4
            let y = rect.minY + unit * (0.2 + 0.08 * CGFloat(sin(phase)))
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }

    // MARK: - Door, key, flags

    private func drawDoor(in context: inout GraphicsContext) {
        let frame = rect(plan.door).insetBy(dx: unit * 0.12, dy: 0)
        let arch = Path(roundedRect: CGRect(x: frame.minX, y: frame.minY + unit * 0.1, width: frame.width, height: frame.height - unit * 0.1),
                        cornerRadius: unit * 0.5)
        let tone = world.doorOpen ? SR.good : SR.inkMuted
        context.fill(arch, with: .color(tone.opacity(world.doorOpen ? 0.35 : 0.22)))
        context.stroke(arch, with: .color(tone), lineWidth: max(2, unit * 0.12))
        guard !world.doorOpen else { return }
        // A keyhole.
        let centre = CGPoint(x: frame.midX, y: frame.midY)
        var hole = Path()
        hole.addEllipse(in: CGRect(x: centre.x - unit * 0.17, y: centre.y - unit * 0.25, width: unit * 0.34, height: unit * 0.34))
        hole.addRect(CGRect(x: centre.x - unit * 0.07, y: centre.y, width: unit * 0.14, height: unit * 0.35))
        context.fill(hole, with: .color(tone))
    }

    private func drawCheckpoints(in context: inout GraphicsContext) {
        for (index, spot) in plan.checkpoints.enumerated() {
            let box = rect(spot)
            let reached = world.blobs.contains { !$0.away && $0.checkpoint >= index }
            let tone = reached ? SR.good : SR.inkMuted
            var pole = Path()
            pole.move(to: CGPoint(x: box.minX + unit * 0.25, y: box.maxY))
            pole.addLine(to: CGPoint(x: box.minX + unit * 0.25, y: box.minY + unit * 0.1))
            context.stroke(pole, with: .color(tone), lineWidth: max(1.5, unit * 0.08))
            var flag = Path()
            flag.move(to: CGPoint(x: box.minX + unit * 0.25, y: box.minY + unit * 0.1))
            flag.addLine(to: CGPoint(x: box.minX + unit * 0.8, y: box.minY + unit * 0.28))
            flag.addLine(to: CGPoint(x: box.minX + unit * 0.25, y: box.minY + unit * 0.46))
            flag.closeSubpath()
            context.fill(flag, with: .color(tone))
        }
    }

    private func drawKey(in context: inout GraphicsContext) {
        guard let key = plan.key, !world.doorOpen else { return }
        var centre = CGPoint(x: rect(key).midX, y: rect(key).midY + unit * 0.08 * CGFloat(sin(time * 3)))
        let holder = world.keyHolder
        if holder >= 0 {
            guard world.blobs.indices.contains(holder), world.blobs[holder].active else { return }
            let head = blobRect(holder)
            centre = CGPoint(x: head.midX, y: head.minY - unit * 0.35)
        }
        var shape = Path()
        let ring = CGRect(x: centre.x - unit * 0.42, y: centre.y - unit * 0.2, width: unit * 0.4, height: unit * 0.4)
        shape.addEllipse(in: ring.insetBy(dx: unit * 0.05, dy: unit * 0.05))
        shape.move(to: CGPoint(x: ring.maxX - unit * 0.05, y: centre.y))
        shape.addLine(to: CGPoint(x: centre.x + unit * 0.42, y: centre.y))
        shape.addLine(to: CGPoint(x: centre.x + unit * 0.42, y: centre.y + unit * 0.18))
        shape.move(to: CGPoint(x: centre.x + unit * 0.22, y: centre.y))
        shape.addLine(to: CGPoint(x: centre.x + unit * 0.22, y: centre.y + unit * 0.15))
        let line = StrokeStyle(lineWidth: max(2, unit * 0.13), lineCap: .round, lineJoin: .round)
        context.stroke(shape, with: .color(SR.warn), style: line)
    }

    // MARK: - Plates, lifts, blocks

    private func drawPlates(in context: inout GraphicsContext) {
        for plate in plan.plates {
            let tone = Self.colour(plate.channel)
            let down = world.on & (1 << plate.channel) != 0
            let box = rect(plate.box)
            let height = unit * (down ? 0.08 : 0.18)
            let pad = CGRect(x: box.minX + unit * 0.1, y: box.maxY - height, width: box.width - unit * 0.2, height: height)
            context.fill(Path(roundedRect: pad, cornerRadius: unit * 0.06), with: .color(tone))
            let need = (plan.plateNeeds[plate.channel] ?? .some(1)).of(world.team)
            if need > 1, !down {
                let on = min(need, world.weight(on: plate, plan))
                drawLabel("\(on)/\(need)", at: CGPoint(x: box.midX, y: box.minY - unit * 0.55), colour: tone, in: &context)
            } else if !down {
                drawDots(plate.channel, at: CGPoint(x: box.midX, y: box.maxY - unit * 0.5), colour: tone, in: &context)
            }
        }
    }

    private func drawLifts(in context: inout GraphicsContext) {
        for index in plan.lifts.indices {
            let box = rect(world.liftBox(index, plan))
            context.fill(Path(roundedRect: box, cornerRadius: unit * 0.12), with: .color(SR.accentDeep))
            guard case .load(let need) = plan.lifts[index].drive, world.lifts[index].along == 0 else { continue }
            let wanted = need.of(world.team)
            let on = min(wanted, world.aboard(index, plan))
            drawLabel("\(on)/\(wanted)", at: CGPoint(x: box.midX, y: box.maxY + unit * 0.4), colour: SR.accent, in: &context)
        }
    }

    private func drawBlocks(in context: inout GraphicsContext) {
        for index in plan.blocks.indices {
            let box = rect(world.blockBox(index, plan))
            let shape = Path(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: unit * 0.18)
            context.fill(shape, with: .color(SR.surface))
            context.stroke(shape, with: .color(SR.inkSecondary), lineWidth: max(2, unit * 0.12))
            guard !world.blocks[index].locked else { continue }
            let need = plan.blocks[index].need.of(world.team)
            let on = min(need, world.pushers(index, plan))
            drawLabel("\(on)/\(need)", at: CGPoint(x: box.midX, y: box.midY), colour: SR.ink, in: &context)
        }
    }

    private func drawLabel(_ text: String, at point: CGPoint, colour: Color, in context: inout GraphicsContext) {
        let font = Font.system(size: max(10, unit * 0.55), weight: .bold, design: .rounded)
        context.draw(Text(text).font(font).foregroundColor(colour), at: point)
    }

    // MARK: - Rope

    private func drawRope(in context: inout GraphicsContext) {
        guard let rope = plan.rope else { return }
        var path = Path()
        for link in world.ropeLinks() {
            let a = blobRect(link.0)
            let b = blobRect(link.1)
            let from = CGPoint(x: a.midX, y: a.midY)
            let to = CGPoint(x: b.midX, y: b.midY)
            let dx = to.x - from.x
            let dy = to.y - from.y
            let far = (dx * dx + dy * dy).squareRoot()
            // What is not stretched out hangs down.
            let sag = max(0, length(rope) - far) * 0.45
            path.move(to: from)
            path.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 + sag))
        }
        let line = StrokeStyle(lineWidth: max(2, unit * 0.11), lineCap: .round)
        context.stroke(path, with: .color(SR.inkSecondary), style: line)
    }

    // MARK: - Blobs

    private func blobRect(_ seat: Int) -> CGRect {
        guard picture.places.indices.contains(seat) else { return .zero }
        let place = picture.places[seat]
        return CGRect(x: length(place.x), y: length(place.y),
                      width: length(StickTogetherWorld.blobWidth), height: length(StickTogetherWorld.blobHeight))
    }

    private func drawBlobs(in context: inout GraphicsContext) {
        for seat in world.blobs.indices where world.blobs[seat].active && seat != me {
            drawBlob(seat, in: &context)
        }
        // Mine on top.
        if let me, world.blobs.indices.contains(me), world.blobs[me].active { drawBlob(me, in: &context) }
    }

    private func drawBlob(_ seat: Int, in context: inout GraphicsContext) {
        let blob = world.blobs[seat]
        let full = blobRect(seat)
        // Long when moving up or down fast, standing on the same feet.
        let stretch = min(0.14, CGFloat(abs(blob.vy)) / 242 * 0.14)
        let width = full.width * (1 - stretch)
        let body = CGRect(x: full.midX - width / 2, y: full.minY, width: width, height: full.height)
        let tone = OfflineSeatColour.of(seat)
        drawTopper(seat, on: body, tone: tone, in: &context)
        let shape = Path(roundedRect: body, cornerRadius: unit * 0.26)
        context.fill(shape, with: .color(tone))
        context.stroke(shape, with: .color(SR.paper.opacity(0.9)), lineWidth: seat == me ? 2 : 1)
        drawFace(blob, seat: seat, in: body, &context)
        if seat == me { drawMarker(above: body, tone: tone, in: &context) }
        if world.steps < 5 * StickTogetherWorld.stepsPerSecond, seat != me, names.indices.contains(seat) {
            let letter = String(names[seat].prefix(1)).uppercased()
            drawLabel(letter, at: CGPoint(x: body.midX, y: body.minY - unit * 0.55), colour: SR.ink, in: &context)
        }
    }

    private func drawFace(_ blob: StickTogetherWorld.Blob, seat: Int, in body: CGRect, _ context: inout GraphicsContext) {
        let look: CGFloat = blob.facesLeft ? -1 : 1
        let eye = unit * 0.2
        let centre = body.midX + look * unit * 0.08
        let y = body.minY + body.height * 0.36
        // Each blinks in its own time.
        let beat = (time + Double(seat) * 0.9).truncatingRemainder(dividingBy: 3.4)
        let open: CGFloat = beat < 0.12 ? 0.2 : 1
        var whites = Path()
        var pupils = Path()
        for side in [CGFloat(-1), CGFloat(1)] {
            let x = centre + side * unit * 0.15
            whites.addEllipse(in: CGRect(x: x - eye / 2, y: y - eye * open / 2, width: eye, height: eye * open))
            let dot = eye * 0.5
            pupils.addEllipse(in: CGRect(x: x - dot / 2 + look * eye * 0.18, y: y - dot * open / 2, width: dot, height: dot * open))
        }
        context.fill(whites, with: .color(Color.white))
        context.fill(pupils, with: .color(Color.black))
        let grin = blob.home ? unit * 0.2 : unit * 0.08
        var mouth = Path()
        let mouthY = body.minY + body.height * 0.62
        mouth.move(to: CGPoint(x: centre - unit * 0.13, y: mouthY))
        mouth.addQuadCurve(to: CGPoint(x: centre + unit * 0.13, y: mouthY), control: CGPoint(x: centre, y: mouthY + grin))
        let line = StrokeStyle(lineWidth: max(1.2, unit * 0.06), lineCap: .round)
        context.stroke(mouth, with: .color(Color.black.opacity(0.75)), style: line)
    }

    /// Something different on each head, so a blob is known by its shape as
    /// well as its colour.
    private func drawTopper(_ seat: Int, on body: CGRect, tone: Color, in context: inout GraphicsContext) {
        let top = body.minY + unit * 0.06
        let up = unit * 0.2
        var shape = Path()
        switch seat % 5 {
        case 0:
            // A tuft.
            shape.move(to: CGPoint(x: body.midX - up * 0.6, y: top))
            shape.addLine(to: CGPoint(x: body.midX, y: top - up))
            shape.addLine(to: CGPoint(x: body.midX + up * 0.6, y: top))
        case 1:
            // Two round ears.
            shape.addEllipse(in: CGRect(x: body.minX, y: top - up * 0.8, width: up * 1.2, height: up * 1.2))
            shape.addEllipse(in: CGRect(x: body.maxX - up * 1.2, y: top - up * 0.8, width: up * 1.2, height: up * 1.2))
        case 2:
            // A bobble.
            shape.addRect(CGRect(x: body.midX - unit * 0.03, y: top - up * 0.7, width: unit * 0.06, height: up))
            shape.addEllipse(in: CGRect(x: body.midX - up * 0.4, y: top - up * 1.3, width: up * 0.8, height: up * 0.8))
        case 3:
            // Two points.
            for x in [body.minX + up * 0.7, body.maxX - up * 0.7] {
                shape.move(to: CGPoint(x: x - up * 0.6, y: top + up * 0.3))
                shape.addLine(to: CGPoint(x: x, y: top - up))
                shape.addLine(to: CGPoint(x: x + up * 0.6, y: top + up * 0.3))
            }
        default:
            // A flat cap.
            shape.addRect(CGRect(x: body.minX + unit * 0.12, y: top - up * 0.6, width: body.width - unit * 0.24, height: up))
        }
        context.fill(shape, with: .color(tone))
    }

    private func drawMarker(above body: CGRect, tone: Color, in context: inout GraphicsContext) {
        let lift = world.keyHolder == me && !world.doorOpen ? unit * 0.75 : unit * 0.42
        let tip = CGPoint(x: body.midX, y: body.minY - lift + unit * 0.05 * CGFloat(sin(time * 4)))
        var arrow = Path()
        arrow.move(to: tip)
        arrow.addLine(to: CGPoint(x: tip.x - unit * 0.2, y: tip.y - unit * 0.26))
        arrow.addLine(to: CGPoint(x: tip.x + unit * 0.2, y: tip.y - unit * 0.26))
        arrow.closeSubpath()
        context.fill(arrow, with: .color(SR.ink))
    }
}
