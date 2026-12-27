import Foundation

/// One step up the course: a platform on the way up, and what comes with it.
struct SkyHopRow: Equatable {
    var platform: SkyHopPlatform
    var extra: SkyHopPlatform? = nil
    var star: SkyHopStar? = nil
    var gift: SkyHopGift? = nil
    var cloud: SkyHopCloud? = nil
}

/// The sky, built a row at a time from a seed, for ever.
///
/// There is always a way up. Every row has one platform that never breaks,
/// never more than `gap(at:).upperBound` above the last, which is well inside
/// an ordinary bounce; and the world is narrow enough that a bounce can reach
/// any point of the next row, whichever way the hopper was going. Platforms
/// that crumble are only ever extras.
///
/// Storm clouds are fair by the same kind of rule. For the rows round a cloud
/// the way up stays inside a narrow column, and the cloud hangs on the far
/// side of the world from it.
struct SkyHopCourse {
    let seed: UInt64
    private var random: SkyHopRandom
    private(set) var lastY = 0.0
    private var lastX = SkyHopRules.width / 2
    private var nextID = 1
    /// Rows left of the column round a cloud, and its middle.
    private var columnRows = 0
    private var columnX = 0.0
    private var rowsSinceCloud = 0
    private var rowsSinceGift = 4

    static let columnLength = 5
    /// How far either side of the column's middle a platform's own middle goes.
    static let columnHalf = 0.9
    static let cloudsFrom = 100.0
    static let movingFrom = 25.0
    static let crumblingFrom = 40.0

    init(seed: UInt64) {
        self.seed = seed
        random = SkyHopRandom(seed: seed)
    }

    /// The grass everyone starts on.
    static var ground: SkyHopPlatform {
        SkyHopPlatform(id: 0, kind: .grass, y: 0, half: SkyHopRules.width / 2,
                       slide: SkyHopSlide(middle: SkyHopRules.width / 2), onPath: true)
    }

    /// How hard the course is at a height: 0 on the grass, 1 from 500 metres.
    static func hardness(at height: Double) -> Double { min(1, max(0, height / 500)) }

    private static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

    /// The least and most between one row and the next.
    static func gap(at height: Double) -> ClosedRange<Double> {
        let t = hardness(at: height)
        return mix(1.7, 2.3, t)...mix(2.3, 3.1, t)
    }

    static func half(at height: Double) -> Double { mix(1.1, 0.75, hardness(at: height)) }

    mutating func next() -> SkyHopRow {
        let t = Self.hardness(at: lastY)
        let gap = Self.gap(at: lastY)
        let y = lastY + random.between(gap.lowerBound, gap.upperBound)
        let half = Self.half(at: lastY)

        startColumnIfDue(at: y, t: t, half: half)
        let inColumn = columnRows > 0
        let platform = inColumn ? columnPlatform(y: y, half: half) : openPlatform(y: y, half: half, t: t)
        var row = SkyHopRow(platform: platform)

        if inColumn {
            columnRows -= 1
            // Next to the column's fourth row: everything that can bounce up
            // to it is in the column by then.
            if columnRows == 1 { row.cloud = cloud(y: y, half: half, t: t) }
        } else {
            rowsSinceCloud += 1
            row.extra = extra(beside: platform, gap: gap.lowerBound, t: t)
        }
        decorate(&row, t: t)
        lastY = y
        lastX = platform.slide.middle
        return row
    }

    private mutating func takeID() -> Int {
        defer { nextID += 1 }
        return nextID
    }

    // MARK: - The way up

    private mutating func openPlatform(y: Double, half: Double, t: Double) -> SkyHopPlatform {
        let roll = random.unit()
        let away = random.between(0.6, Self.mix(2.6, 4.2, t))
        let side = random.chance(0.5) ? 1.0 : -1.0
        let wanted = SkyHopRules.wrap(lastX + away * side)
        let moving = y > Self.movingFrom && roll < Self.mix(0.1, 0.4, t)
        let springy = !moving && y > 8 && roll > 0.93
        var slide = SkyHopSlide(middle: wanted)
        if moving {
            slide.sway = random.between(0.9, Self.mix(1.3, 2.2, t))
            slide.period = random.between(Self.mix(4.6, 3.4, t), 5.4)
            slide.phase = random.between(0, 2 * Double.pi)
        }
        // Never hanging over an edge, wherever it slides to.
        let margin = half + slide.sway + 0.1
        slide.middle = min(SkyHopRules.width - margin, max(margin, wanted))
        return SkyHopPlatform(id: takeID(), kind: moving ? .moving : (springy ? .springy : .solid),
                              y: y, half: half, slide: slide, onPath: true)
    }

    /// A platform off to the side, or up a shortcut. Never needed.
    private mutating func extra(beside platform: SkyHopPlatform, gap: Double, t: Double) -> SkyHopPlatform? {
        guard random.chance(Self.mix(0.55, 0.3, t)) else { return nil }
        let half = platform.half
        let away = random.between(3.4, 6.6)
        let y = platform.y + random.between(0.3, gap - 0.5)
        let x = min(SkyHopRules.width - half - 0.1, max(half + 0.1, SkyHopRules.wrap(platform.slide.middle + away)))
        let crumbles = y > Self.crumblingFrom && random.chance(Self.mix(0.5, 0.9, t))
        // Brought in off the edge it could end up on top of the platform.
        let clear = platform.half + platform.slide.sway + half + 0.3
        guard abs(SkyHopRules.delta(from: x, to: platform.slide.middle)) > clear else { return nil }
        return SkyHopPlatform(id: takeID(), kind: crumbles ? .crumbling : .solid, y: y, half: half,
                              slide: SkyHopSlide(middle: x), onPath: false)
    }

    // MARK: - Clouds

    private mutating func startColumnIfDue(at y: Double, t: Double, half: Double) {
        guard columnRows == 0, y > Self.cloudsFrom, rowsSinceCloud > 3 else { return }
        guard random.chance(Self.mix(0.06, 0.22, t)) else { return }
        columnRows = Self.columnLength
        rowsSinceCloud = 0
        let margin = half + 0.1 + Self.columnHalf
        columnX = min(SkyHopRules.width - margin, max(margin, lastX))
    }

    private mutating func columnPlatform(y: Double, half: Double) -> SkyHopPlatform {
        let x = columnX + random.between(-Self.columnHalf, Self.columnHalf)
        return SkyHopPlatform(id: takeID(), kind: .solid, y: y, half: half, slide: SkyHopSlide(middle: x), onPath: true)
    }

    private mutating func cloud(y: Double, half: Double, t: Double) -> SkyHopCloud {
        let far = SkyHopRules.wrap(columnX + SkyHopRules.width / 2)
        // What is left of the far side once the column, the hopper's reach
        // off its edges and a clear half metre are taken away.
        let column = Self.columnHalf + half + SkyHopRules.footing
        let room = SkyHopRules.width / 2 - column - SkyHopRules.cloudRadius - SkyHopRules.hurtRadius - 0.5
        let sway = max(0, min(room, random.between(0, Self.mix(0.6, 1.6, t))))
        let slide = SkyHopSlide(middle: far, sway: sway, period: random.between(3.6, 5.6),
                                phase: random.between(0, 2 * Double.pi))
        return SkyHopCloud(id: takeID(), y: y + 0.4, slide: slide)
    }

    // MARK: - Things to pick up

    private mutating func decorate(_ row: inout SkyHopRow, t: Double) {
        let platform = row.platform
        rowsSinceGift += 1
        let giftDue = platform.kind == .solid && rowsSinceGift > 9 && random.chance(0.12)
        if giftDue {
            rowsSinceGift = 0
            let roll = random.unit()
            let power: SkyHopPower = roll < 0.4 ? .boots : (roll < 0.7 ? .balloon : .shield)
            row.gift = SkyHopGift(id: takeID(), power: power, x: platform.slide.middle, y: platform.y + 0.6)
        } else if random.chance(0.3) {
            row.star = SkyHopStar(id: takeID(), x: platform.slide.middle, y: platform.y + random.between(1.2, 2.8))
        }
    }
}
