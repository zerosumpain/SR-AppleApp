import SwiftUI

/// Sky Hop's colours. The sky is a place, not a page, so it keeps its own
/// whatever the app's look: morning at the grass, evening on the way up, and
/// stars at the top.
enum SkyHopPaint {
    static let backTop = Color(hex: 0x16233F)
    static let backFoot = Color(hex: 0x0B1226)

    static let gold = Color(hex: 0xFFD45C)
    static let grass = Color(hex: 0x5FB65B)
    static let grassDark = Color(hex: 0x3F8A45)
    static let solid = Color(hex: 0xFFF6E4)
    static let moving = Color(hex: 0x7FD6E8)
    static let crumbling = Color(hex: 0xB9B4AE)
    static let springy = Color(hex: 0xFF8FB1)
    static let ink = Color(hex: 0x23272E)
    static let body = Color(hex: 0xF2703F)
    static let belly = Color(hex: 0xFFC79A)
    static let storm = Color(hex: 0x4B4F63)
    static let stormDark = Color(hex: 0x34374A)
    static let shield = Color(hex: 0x9BE7FF)

    static func platform(_ kind: SkyHopPlatform.Kind) -> Color {
        switch kind {
        case .grass: return grass
        case .solid: return solid
        case .moving: return moving
        case .crumbling: return crumbling
        case .springy: return springy
        }
    }

    static func icon(_ power: SkyHopPower) -> String {
        switch power {
        case .boots: return "arrow.up"
        case .balloon: return "balloon.fill"
        case .shield: return "shield.fill"
        }
    }

    // MARK: - The sky

    /// A colour as three numbers, so two can be mixed.
    private struct Mix {
        let r: Double
        let g: Double
        let b: Double

        func to(_ other: Mix, _ t: Double) -> Color {
            Color(.sRGB, red: r + (other.r - r) * t, green: g + (other.g - g) * t, blue: b + (other.b - b) * t, opacity: 1)
        }
    }

    private struct Hour {
        let from: Double
        let top: Mix
        let foot: Mix
    }

    private static let hours: [Hour] = [
        Hour(from: 0, top: Mix(r: 0.42, g: 0.72, b: 0.93), foot: Mix(r: 0.80, g: 0.92, b: 0.97)),
        Hour(from: 150, top: Mix(r: 0.27, g: 0.52, b: 0.84), foot: Mix(r: 0.62, g: 0.80, b: 0.95)),
        Hour(from: 300, top: Mix(r: 0.33, g: 0.30, b: 0.62), foot: Mix(r: 0.95, g: 0.62, b: 0.50)),
        Hour(from: 450, top: Mix(r: 0.06, g: 0.08, b: 0.22), foot: Mix(r: 0.20, g: 0.20, b: 0.44)),
    ]

    /// The sky's top and foot at a height.
    static func sky(at height: Double) -> [Color] {
        let next = hours.firstIndex { $0.from > height } ?? hours.count
        let a = hours[max(0, next - 1)]
        let b = hours[min(hours.count - 1, next)]
        let t = b.from > a.from ? min(1, max(0, (height - a.from) / (b.from - a.from))) : 0
        return [a.top.to(b.top, t), a.foot.to(b.foot, t)]
    }

    /// How far the stars are out: 0 by day, 1 at night.
    static func night(at height: Double) -> Double { min(1, max(0, (height - 280) / 170)) }
}
