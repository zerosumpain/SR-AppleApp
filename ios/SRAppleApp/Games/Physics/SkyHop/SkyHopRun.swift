import Foundation

/// What happened during a frame, for the haptics, the sparkles and the end.
struct SkyHopEvents: OptionSet, Equatable {
    let rawValue: Int

    static let bounced = SkyHopEvents(rawValue: 1 << 0)
    static let sprang = SkyHopEvents(rawValue: 1 << 1)
    static let crumbled = SkyHopEvents(rawValue: 1 << 2)
    static let star = SkyHopEvents(rawValue: 1 << 3)
    static let gift = SkyHopEvents(rawValue: 1 << 4)
    static let saved = SkyHopEvents(rawValue: 1 << 5)
    static let zapped = SkyHopEvents(rawValue: 1 << 6)
    static let over = SkyHopEvents(rawValue: 1 << 7)
}

/// The one who hops. `y` is the feet.
struct SkyHopper: Equatable {
    var x = SkyHopRules.width / 2
    var y = 0.0
    var vx = 0.0
    var vy = SkyHopRules.bounce
    /// Spring-boot hops left.
    var boots = 0
    /// Seconds of balloon left.
    var balloon = 0.0
    var shield = false
    /// Going up on a spring, the boots, a balloon or the shield: storm clouds
    /// can't touch it until it starts to come down.
    var carried = false
    /// Caught by a cloud: no more hopping, just the way down.
    var zapped = false
    /// When it last left a platform, in run seconds.
    var hoppedAt = 0.0

    var middle: Double { y + SkyHopRules.hopperRadius }
}

/// One climb, rolled on in fixed steps: the same seed and the same steering
/// always go the same way.
struct SkyHopRun {
    private var course: SkyHopCourse
    private(set) var hopper = SkyHopper()
    private(set) var platforms: [SkyHopPlatform] = []
    private(set) var stars: [SkyHopStar] = []
    private(set) var gifts: [SkyHopGift] = []
    private(set) var clouds: [SkyHopCloud] = []
    private(set) var time = 0.0
    /// The bottom of the view. It only ever goes up.
    private(set) var camera = 0.0
    /// The highest the feet have been.
    private(set) var peak = 0.0
    private(set) var starsTaken = 0
    private(set) var isOver = false
    private var owed = 0.0
    /// Tests: only the way up, with no extras and nothing to pick up.
    private let bare: Bool

    private static let ease = 1 - exp(-SkyHopRules.grip * SkyHopRules.step)
    private static let lift = 1 - exp(-6 * SkyHopRules.step)

    init(seed: UInt64, bare: Bool = false) {
        course = SkyHopCourse(seed: seed)
        self.bare = bare
        platforms.reserveCapacity(48)
        platforms.append(SkyHopCourse.ground)
        build()
    }

    var metres: Int { max(0, Int(peak)) }
    var score: Int { metres + starsTaken * SkyHopRules.starPoints }

    /// Roll on by a frame's `dt`, steering −1 (left) … 1 (right).
    mutating func advance(steer: Double, dt: Double) -> SkyHopEvents {
        var events: SkyHopEvents = []
        guard !isOver, dt > 0 else { return events }
        let push = steer.isFinite ? min(1, max(-1, steer)) : 0
        owed += min(dt, SkyHopRules.longestFrame)
        while owed >= SkyHopRules.step && !isOver {
            owed -= SkyHopRules.step
            tick(push, &events)
        }
        return events
    }

    // MARK: - One step

    private mutating func tick(_ steer: Double, _ events: inout SkyHopEvents) {
        let dt = SkyHopRules.step
        time += dt
        let push = hopper.zapped ? 0 : steer
        hopper.vx += (push * SkyHopRules.topSpeed - hopper.vx) * Self.ease
        hopper.x = SkyHopRules.wrap(hopper.x + hopper.vx * dt)

        let before = hopper.y
        if hopper.balloon > 0 {
            hopper.balloon = max(0, hopper.balloon - dt)
            hopper.vy += (SkyHopRules.balloonSpeed - hopper.vy) * Self.lift
        } else {
            hopper.vy = max(-SkyHopRules.fallLimit, hopper.vy - SkyHopRules.gravity * dt)
        }
        hopper.y += hopper.vy * dt
        if hopper.vy <= 0 { hopper.carried = false }

        if !hopper.zapped {
            if hopper.vy < 0 { land(from: before, &events) }
            pickUp(&events)
            touchClouds(&events)
        }
        if hopper.y > peak { peak = hopper.y }
        if hopper.y - SkyHopRules.follow > camera {
            camera = hopper.y - SkyHopRules.follow
            build()
        }
        if hopper.y < camera - 1 { dropped(&events) }
    }

    private mutating func land(from before: Double, _ events: inout SkyHopEvents) {
        var found: Int? = nil
        for i in platforms.indices {
            let p = platforms[i]
            guard p.brokenAt == nil, before >= p.y, hopper.y <= p.y else { continue }
            let off = abs(SkyHopRules.delta(from: hopper.x, to: p.x(at: time)))
            guard off <= p.half + SkyHopRules.footing else { continue }
            if let best = found, platforms[best].y >= p.y { continue }
            found = i
        }
        guard let i = found else { return }
        let kind = platforms[i].kind
        platforms[i].pressedAt = time
        hopper.y = platforms[i].y
        hopper.hoppedAt = time
        events.insert(.bounced)
        if kind == .crumbling {
            platforms[i].brokenAt = time
            events.insert(.crumbled)
        }
        if kind == .springy {
            hopper.vy = SkyHopRules.spring
            hopper.carried = true
            events.insert(.sprang)
        } else if hopper.boots > 0 {
            hopper.boots -= 1
            hopper.vy = SkyHopRules.boots
            hopper.carried = true
            events.insert(.sprang)
        } else {
            hopper.vy = SkyHopRules.bounce
        }
    }

    private func near(_ x: Double, _ y: Double, within reach: Double) -> Bool {
        let dy = y - hopper.middle
        guard abs(dy) <= reach else { return false }
        let dx = SkyHopRules.delta(from: hopper.x, to: x)
        return dx * dx + dy * dy <= reach * reach
    }

    private mutating func pickUp(_ events: inout SkyHopEvents) {
        if let i = stars.firstIndex(where: { near($0.x, $0.y, within: SkyHopRules.pickUpRadius) }) {
            stars.remove(at: i)
            starsTaken += 1
            events.insert(.star)
        }
        if let i = gifts.firstIndex(where: { near($0.x, $0.y, within: SkyHopRules.pickUpRadius) }) {
            let power = gifts.remove(at: i).power
            events.insert(.gift)
            switch power {
            case .boots:
                hopper.boots = SkyHopRules.bootHops
            case .balloon:
                hopper.balloon = SkyHopRules.balloonSeconds
                hopper.carried = true
                // At once on the way up, even if it was falling.
                hopper.vy = max(hopper.vy, 2)
            case .shield:
                hopper.shield = true
            }
        }
    }

    private mutating func touchClouds(_ events: inout SkyHopEvents) {
        guard !hopper.carried else { return }
        let reach = SkyHopRules.cloudRadius + SkyHopRules.hurtRadius
        guard let i = clouds.firstIndex(where: { near($0.x(at: time), $0.y, within: reach) }) else { return }
        clouds.remove(at: i)
        if hopper.shield {
            hopper.shield = false
            hopper.vy = SkyHopRules.bounce
            hopper.carried = true
            events.insert(.saved)
        } else {
            hopper.zapped = true
            hopper.vy = 7
            events.insert(.zapped)
        }
    }

    private mutating func dropped(_ events: inout SkyHopEvents) {
        if hopper.shield && !hopper.zapped {
            hopper.shield = false
            hopper.vy = SkyHopRules.rescue
            hopper.carried = true
            events.insert(.saved)
        } else {
            isOver = true
            events.insert(.over)
        }
    }

    // MARK: - The sky ahead

    /// Builds the course to well above the view, and lets go of what has
    /// dropped below it. Does nothing at all on most steps.
    private mutating func build() {
        guard course.lastY < camera + SkyHopRules.viewHeight + 4 else { return }
        while course.lastY < camera + SkyHopRules.viewHeight + 8 {
            let row = course.next()
            platforms.append(row.platform)
            if let cloud = row.cloud { clouds.append(cloud) }
            if bare { continue }
            if let extra = row.extra { platforms.append(extra) }
            if let star = row.star { stars.append(star) }
            if let gift = row.gift { gifts.append(gift) }
        }
        let floor = camera - 2
        platforms.removeAll { $0.y < floor }
        stars.removeAll { $0.y < floor }
        gifts.removeAll { $0.y < floor }
        clouds.removeAll { $0.y < floor }
    }
}
