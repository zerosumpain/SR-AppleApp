import Foundation

/// Where the family sits on Home's open Orbit, and where each name goes.
///
/// The Family tab's Orbit is a square disc of initials. Home's is wide and
/// shallow, straight on the page, and it says who is who in words — so it has
/// one more job: no name may land on a face, on another name, on the house, or
/// under the line that runs from the house down to the day. The outer ring says
/// how far away it is, clear of all of that too.
///
/// Points, y down. Foundation only and pure: the same people always give the
/// same picture, and the Linux harness tests it (`scripts/home-check.sh`).
enum HomeOrbitLayout {
    struct Face: Equatable {
        let id: String
        /// Unit coordinates on the disc, -1…1 (`FamilyOrbitMath.radius` out
        /// along the bearing). Ignored for somebody at home.
        let x: Double
        let y: Double
        let atHome: Bool
        /// The room the name and place want.
        let label: CGSize
    }

    struct Spot: Equatable {
        let id: String
        let centre: CGPoint
        let size: CGFloat
        /// Nil when there is nowhere clear to write it.
        let label: CGRect?
        /// The name is left of the face, so it is set flush right.
        let trailing: Bool
    }

    struct Frame: Equatable {
        /// The whole view; nothing is drawn outside it.
        let size: CGSize
        /// The rim's two radii.
        let radii: CGSize
        let face: CGFloat
        let sun: CGFloat
        /// Where the line leaves the picture for the first stop, or nil for no line.
        let end: CGPoint?

        var centre: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }

        init(size: CGSize, face: CGFloat, sun: CGFloat, end: CGPoint?) {
            self.size = size
            self.face = face
            self.sun = sun
            self.end = end
            radii = CGSize(width: max(1, size.width / 2 - face * 0.75), height: max(1, size.height / 2 - face * 0.6))
        }
    }

    // MARK: - The line

    /// The curve from the house to the first stop: straight down out of the
    /// house, then over to the rail. PURE.
    static func bend(from sun: CGPoint, to node: CGPoint) -> (CGPoint, CGPoint) {
        let drop = node.y - sun.y
        return (CGPoint(x: sun.x, y: sun.y + drop * 0.75), CGPoint(x: node.x, y: sun.y + drop * 0.52))
    }

    /// A curve of the line, from where it leaves.
    struct Curve: Equatable {
        let end: CGPoint
        let control1: CGPoint
        let control2: CGPoint
    }

    /// The way from a page's start to its first stop, clear of that stop's
    /// words: they begin at `words` across and `top` down. With room to fall it
    /// is the `bend` Home draws. With little, that curve is still crossing the
    /// words as it lands (it went through the "N" of Family's first stop), so
    /// it goes over sooner, and lands as low as leaves them clear. PURE.
    static func fall(from start: CGPoint, to node: CGPoint, words: CGFloat, top: CGFloat) -> Curve {
        let (a, b) = bend(from: start, to: node)
        guard curve(start, a, b, node, count: 60).contains(where: { $0.x > words && $0.y > top }) else {
            return Curve(end: node, control1: a, control2: b)
        }
        let full = node.y - start.y
        func over(_ drop: CGFloat) -> Curve {
            Curve(end: CGPoint(x: node.x, y: start.y + drop), control1: CGPoint(x: start.x, y: start.y + drop * 0.7),
                  control2: CGPoint(x: node.x, y: start.y + drop * 0.3))
        }
        // Its shape is the same at any drop, so it is always the same share of
        // the way down when it passes the edge of the words.
        let whole = over(full)
        let edge = curve(start, whole.control1, whole.control2, whole.end, count: 60).first { $0.x <= words }
        let share = max(0.1, ((edge?.y ?? node.y) - start.y) / max(1, full))
        return over(min(full, max(20, (top - start.y) / share)))
    }

    /// Points along the bend, for keeping things off it.
    static func samples(from a: CGPoint, to d: CGPoint, count: Int = 28) -> [CGPoint] {
        let (b, c) = bend(from: a, to: d)
        return curve(a, b, c, d, count: count)
    }

    private static func curve(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, count: Int) -> [CGPoint] {
        (0...count).map { step in
            let t = CGFloat(step) / CGFloat(count), u = 1 - t
            let k0 = u * u * u, k1 = 3 * u * u * t, k2 = 3 * u * t * t, k3 = t * t * t
            return CGPoint(x: k0 * a.x + k1 * b.x + k2 * c.x + k3 * d.x, y: k0 * a.y + k1 * b.y + k2 * c.y + k3 * d.y)
        }
    }

    // MARK: - Faces

    /// PURE.
    static func place(_ faces: [Face], in frame: Frame) -> [Spot] {
        let line = frame.end.map { samples(from: frame.centre, to: $0) } ?? []
        let home = faces.filter(\.atHome), away = faces.filter { !$0.atHome }
        let small = frame.face * 0.88
        let homeSpots = ring(home.count, face: small, frame: frame)
        let awaySpots = settle(away, frame: frame, fixed: homeSpots, line: line)
        // The people who are out first: their place is the news.
        let all = zip(away, awaySpots).map { ($0, $1, frame.face) } + zip(home, homeSpots).map { ($0, $1, small) }
        let labels = write(all.map { (label: $0.0.label, centre: $0.1, size: $0.2) }, frame: frame, line: line)
        let spots = zip(all, labels).map { item, label in
            Spot(id: item.0.id, centre: item.1, size: item.2, label: label?.rect, trailing: label?.trailing ?? false)
        }
        let byId = Dictionary(spots.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return faces.compactMap { byId[$0.id] }
    }

    /// Everybody at home, close round the house and clear of the line that
    /// leaves the bottom of it.
    private static func ring(_ count: Int, face: CGFloat, frame: Frame) -> [CGPoint] {
        guard count > 0 else { return [] }
        let close = (frame.sun + face) / 2 + 3
        let degrees: [Double]
        switch count {
        case 1: degrees = [12]
        case 2: degrees = [192, 12]
        case 3: degrees = [150, 12, -90]
        case 4: degrees = [211, -31, 149, 31]
        // Round the clock from lower left to lower right, leaving the foot open.
        default: degrees = (0..<count).map { 135 + 270 * Double($0) / Double(count - 1) }
        }
        // Far enough out that a big household does not overlap itself.
        let step = count > 4 ? 270.0 / Double(count - 1) : 60
        let apart = (face + 4) / (2 * CGFloat(sin(step / 2 * .pi / 180)))
        let r = max(close, apart)
        return degrees.map { angle in
            CGPoint(x: frame.centre.x + r * CGFloat(cos(angle * .pi / 180)), y: frame.centre.y + r * CGFloat(sin(angle * .pi / 180)))
        }
    }

    /// Everyone out, at their distance and direction, nudged until no face
    /// sits on another, on the house or on the line.
    private static func settle(_ faces: [Face], frame: Frame, fixed: [CGPoint], line: [CGPoint]) -> [CGPoint] {
        var spots = faces.map { face in
            CGPoint(x: frame.centre.x + CGFloat(face.x) * frame.radii.width, y: frame.centre.y + CGFloat(face.y) * frame.radii.height)
        }
        let edge = frame.face / 2 + 2
        func clamp(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, edge), max(edge, frame.size.width - edge)), y: min(max(p.y, edge), max(edge, frame.size.height - edge)))
        }
        /// How far `p` must move to be `gap` from `other`.
        func push(_ p: CGPoint, off other: CGPoint, gap: CGFloat, index: Int) -> CGPoint {
            let dx = p.x - other.x, dy = p.y - other.y
            let d = (dx * dx + dy * dy).squareRoot()
            guard d < gap else { return .zero }
            // Exactly on top of each other: any direction, but always the same one.
            guard d > 0.01 else { return CGPoint(x: index % 2 == 0 ? gap : -gap, y: 0) }
            return CGPoint(x: dx / d * (gap - d), y: dy / d * (gap - d))
        }
        for _ in 0..<60 {
            var moved = false
            for i in spots.indices {
                var shift = CGPoint.zero
                func add(_ by: CGPoint, _ share: CGFloat) { shift.x += by.x * share; shift.y += by.y * share }
                for j in spots.indices where j != i { add(push(spots[i], off: spots[j], gap: frame.face * 1.2, index: i), 0.5) }
                for other in fixed { add(push(spots[i], off: other, gap: frame.face * 1.15, index: i), 1) }
                add(push(spots[i], off: frame.centre, gap: (frame.sun + frame.face) / 2 + 8, index: i), 1)
                if let near = line.min(by: { distance($0, spots[i]) < distance($1, spots[i]) }) {
                    add(push(spots[i], off: near, gap: frame.face / 2 + 8, index: i), 1)
                }
                let next = clamp(CGPoint(x: spots[i].x + shift.x, y: spots[i].y + shift.y))
                if distance(next, spots[i]) > 0.25 { moved = true }
                spots[i] = next
            }
            if !moved { break }
        }
        return spots.map(clamp)
    }

    // MARK: - Names

    /// Each name beside its face: right of it, else left, else under or over,
    /// wherever covers least. Settled over a few rounds, since the first name
    /// written may be the one that should have moved. One that would still
    /// cover something is left out: VoiceOver and the Family tab have it.
    private static func write(_ items: [(label: CGSize, centre: CGPoint, size: CGFloat)], frame: Frame, line: [CGPoint]) -> [(rect: CGRect, trailing: Bool)?] {
        let bounds = CGRect(origin: .zero, size: frame.size)
        let sun = square(frame.centre, frame.sun)
        let faces = items.map { square($0.centre, $0.size) }
        let options = items.map { item -> [(rect: CGRect, trailing: Bool)] in
            let w = item.label.width, h = item.label.height, out = item.size / 2 + 7
            let c = item.centre
            return [
                (CGRect(x: c.x + out, y: c.y - h / 2, width: w, height: h), false),
                (CGRect(x: c.x - out - w, y: c.y - h / 2, width: w, height: h), true),
                (CGRect(x: c.x - w / 2, y: c.y + out, width: w, height: h), false),
                (CGRect(x: c.x - w / 2, y: c.y - out - h, width: w, height: h), false),
            ]
        }
        var chosen = [Int](repeating: 0, count: items.count)
        /// Points² of trouble: 0 is clear.
        func cost(_ i: Int, _ option: Int) -> CGFloat {
            let rect = options[i][option].rect
            var total = (area(rect) - overlap(rect, bounds)) * 3 + overlap(rect, sun)
            for j in items.indices where j != i { total += overlap(rect, faces[j]) + overlap(rect, options[j][chosen[j]].rect) }
            let wide = rect.insetBy(dx: -4, dy: -2)
            total += CGFloat(line.filter { wide.contains($0) }.count) * 60
            return total
        }
        for _ in 0..<4 {
            var changed = false
            for i in items.indices {
                // At home and left of the house, a name reads outward.
                let outward = items[i].centre.x < frame.centre.x - 1 && distance(items[i].centre, frame.centre) < frame.sun + items[i].size
                let taste: [CGFloat] = outward ? [30, 0, 60, 60] : [0, 30, 60, 60]
                let best = options[i].indices.min { (cost(i, $0) + taste[$0], $0) < (cost(i, $1) + taste[$1], $1) } ?? 0
                if best != chosen[i] { chosen[i] = best; changed = true }
            }
            if !changed { break }
        }
        var dropped = Set<Int>()
        for i in items.indices.reversed() {
            let rect = options[i][chosen[i]].rect
            var trouble = area(rect) - overlap(rect, bounds) + overlap(rect, sun)
            for j in items.indices where j != i {
                trouble += overlap(rect, faces[j])
                if !dropped.contains(j) { trouble += overlap(rect, options[j][chosen[j]].rect) }
            }
            if trouble > area(rect) * 0.04 { dropped.insert(i) }
        }
        return items.indices.map { dropped.contains($0) ? nil : options[$0][chosen[$0]] }
    }

    // MARK: - The scale

    /// Where the outer ring says how far away it is, once everybody and their
    /// names are placed: on the ring itself, starting where the Family tab
    /// writes it (low on the right) and going round to the first spot clear of
    /// every face, every name, the house and the line. With nowhere clear at
    /// all it takes the least crowded: the distance is always said. PURE.
    static func scale(_ size: CGSize, spots: [Spot], in frame: Frame) -> CGRect {
        let bounds = CGRect(origin: .zero, size: frame.size)
        let line = frame.end.map { samples(from: frame.centre, to: $0) } ?? []
        var taken: [CGRect] = [square(frame.centre, frame.sun)]
        for spot in spots {
            taken.append(square(spot.centre, spot.size + 6))
            if let name = spot.label { taken.append(name) }
        }
        // Both ways round from there, a little further each time.
        var turns: [CGFloat] = [0]
        for step in 1...18 { turns += [CGFloat(step) * -10, CGFloat(step) * 10] }
        var best = CGRect.zero, least = CGFloat.infinity
        for turn in turns {
            let angle: CGFloat = (45 + turn) * .pi / 180
            let middle = CGPoint(x: frame.centre.x + frame.radii.width * cos(angle), y: frame.centre.y + frame.radii.height * sin(angle))
            let rect = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
            let wide = rect.insetBy(dx: -4, dy: -3)
            let cut: CGFloat = rect.width * rect.height - overlap(rect, bounds)
            let crossed = CGFloat(line.filter { wide.contains($0) }.count)
            var trouble: CGFloat = cut * 3 + crossed * 60
            for other in taken { trouble += overlap(wide, other) }
            if trouble < 0.5 { return rect }
            if trouble < least { best = rect; least = trouble }
        }
        return best
    }

    // MARK: - Geometry

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }

    static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let w = min(a.maxX, b.maxX) - max(a.minX, b.minX), h = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        return w > 0 && h > 0 ? w * h : 0
    }

    private static func area(_ r: CGRect) -> CGFloat { r.width * r.height }

    private static func square(_ c: CGPoint, _ side: CGFloat) -> CGRect {
        CGRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side)
    }
}
