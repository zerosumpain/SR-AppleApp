import Foundation

// Sky Hop's world: the sizes, the speeds, and the things in the sky. One
// unit is a metre. The world is `width` across and wraps at the edges; y goes
// up from the grass at 0. Foundation only: nothing here draws or keeps time.

enum SkyHopRules {
    /// Across the world, edge to edge.
    static let width = 10.0
    /// How much of the sky is on screen, the same on every phone, so a climb
    /// is as hard on a small one as on a big one.
    static let viewHeight = 16.0

    static let gravity = 26.0
    /// Upwards speed off an ordinary platform: about four metres up.
    static let bounce = 14.5
    /// Off a springy one: about nine.
    static let spring = 22.0
    /// Off anything in spring boots: about six and a half.
    static let boots = 18.5
    /// Back into the sky when the shield saves a fall.
    static let rescue = 21.0
    static let balloonSpeed = 9.0
    static let balloonSeconds = 2.6
    static let bootHops = 6
    static let fallLimit = 20.0

    /// Fastest sideways, and how quickly it gets there (a rate, per second).
    static let topSpeed = 9.0
    static let grip = 14.0

    /// The fixed step, and the longest frame made up in one go.
    static let step = 1.0 / 120
    static let longestFrame = 0.1

    /// How far past a platform's end the feet still catch it.
    static let footing = 0.32
    static let hopperRadius = 0.42
    /// The hopper's part that a storm cloud can touch: less than is drawn.
    static let hurtRadius = 0.34
    static let cloudRadius = 0.5
    static let pickUpRadius = 0.85

    /// The view starts to climb when the hopper is this far up it.
    static let follow = 7.2
    static let starPoints = 5

    /// How high an ordinary bounce goes.
    static var apex: Double { bounce * bounce / (2 * gravity) }

    /// Seconds from an ordinary bounce to coming down on something `rise` higher.
    static func airtime(rise: Double) -> Double {
        let left = bounce * bounce - 2 * gravity * rise
        guard left >= 0 else { return 0 }
        return (bounce + left.squareRoot()) / gravity
    }

    /// How far sideways that bounce can be steered, even when it starts at
    /// full speed the wrong way.
    static func reach(rise: Double) -> Double {
        max(0, topSpeed * (airtime(rise: rise) - 2 / grip))
    }

    /// `x` brought back onto the world.
    static func wrap(_ x: Double) -> Double {
        let r = x.truncatingRemainder(dividingBy: width)
        return r < 0 ? r + width : r
    }

    /// The short way from `a` to `b`, −5…5: positive is to the right.
    static func delta(from a: Double, to b: Double) -> Double {
        let d = wrap(b - a)
        return d > width / 2 ? d - width : d
    }
}

/// A small, fast, seeded generator (SplitMix64): a seed always builds the
/// same course, on every phone.
struct SkyHopRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0 ..< 1.
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    mutating func between(_ low: Double, _ high: Double) -> Double { low + (high - low) * unit() }

    mutating func chance(_ p: Double) -> Bool { unit() < p }
}

/// Something that slides from side to side, or stays put when `sway` is 0.
struct SkyHopSlide: Equatable {
    var middle: Double
    var sway = 0.0
    var period = 4.0
    var phase = 0.0

    func x(at time: Double) -> Double {
        guard sway > 0 else { return middle }
        return middle + sway * sin(2 * Double.pi * time / period + phase)
    }
}

struct SkyHopPlatform: Equatable, Identifiable {
    enum Kind: Equatable {
        case grass
        case solid
        case moving
        /// One bounce, then it falls away.
        case crumbling
        case springy
    }

    let id: Int
    let kind: Kind
    let y: Double
    /// Half its length.
    let half: Double
    let slide: SkyHopSlide
    /// Part of the way up that is always there. The rest are extras.
    let onPath: Bool
    /// When it gave way, or was last bounced on, in run seconds.
    var brokenAt: Double? = nil
    var pressedAt: Double? = nil

    func x(at time: Double) -> Double { slide.x(at: time) }
}

struct SkyHopStar: Equatable, Identifiable {
    let id: Int
    let x: Double
    let y: Double
}

enum SkyHopPower: String, CaseIterable, Equatable {
    case boots, balloon, shield

    var title: String {
        switch self {
        case .boots: return "Spring boots"
        case .balloon: return "Balloon"
        case .shield: return "Shield"
        }
    }

    var line: String {
        switch self {
        case .boots: return "Six bigger hops."
        case .balloon: return "Carries you straight up for a bit."
        case .shield: return "Saves you once, from a cloud or a fall."
        }
    }
}

struct SkyHopGift: Equatable, Identifiable {
    let id: Int
    let power: SkyHopPower
    let x: Double
    let y: Double
}

/// A storm cloud. Touch it and the climb is over, unless you have a shield
/// or something is carrying you up.
struct SkyHopCloud: Equatable, Identifiable {
    let id: Int
    let y: Double
    let slide: SkyHopSlide

    func x(at time: Double) -> Double { SkyHopRules.wrap(slide.x(at: time)) }
}
