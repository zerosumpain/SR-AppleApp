import Foundation

/// A steady pair of hands: heads for the highest platform it can come down
/// on, and goes round storm clouds. It plays the demo (so the screenshots
/// move), and the tests use it to show the sky can be climbed by a hopper
/// that obeys the physics.
enum SkyHopPilot {
    /// How hard to steer now, −1 … 1.
    static func steer(for run: SkyHopRun) -> Double {
        let hopper = run.hopper
        guard hopper.balloon <= 0, !hopper.zapped else { return 0 }
        var best: (y: Double, dx: Double)? = nil
        var risky: (y: Double, dx: Double)? = nil
        for p in run.platforms where p.brokenAt == nil && p.y > run.camera + 0.1 {
            if let best, best.y >= p.y { continue }
            guard let seconds = landing(on: p.y, hopper) else { continue }
            let short = SkyHopRules.delta(from: hopper.x, to: p.x(at: run.time + seconds))
            let long = short > 0 ? short - SkyHopRules.width : short + SkyHopRules.width
            for dx in [short, long] {
                let need = max(0, abs(dx) - p.half * 0.6)
                guard need <= SkyHopRules.topSpeed * max(0, seconds - 0.14) else { continue }
                if clear(run, dx: dx, seconds: seconds) {
                    best = (p.y, dx)
                    break
                } else if risky == nil || (risky?.y ?? 0) > p.y {
                    risky = (p.y, dx)
                }
            }
        }
        guard let target = best ?? risky else { return 0 }
        return min(1, max(-1, target.dx / 0.5))
    }

    /// Seconds until the feet come down to `y`, or nil if they won't.
    private static func landing(on y: Double, _ hopper: SkyHopper) -> Double? {
        let left = hopper.vy * hopper.vy + 2 * SkyHopRules.gravity * (hopper.y - y - 0.15)
        guard left >= 0 else { return nil }
        let seconds = (hopper.vy + left.squareRoot()) / SkyHopRules.gravity
        return seconds > 0 ? seconds : nil
    }

    /// Whether going `dx` along over the next `seconds` misses every cloud.
    private static func clear(_ run: SkyHopRun, dx: Double, seconds: Double) -> Bool {
        guard !run.clouds.isEmpty else { return true }
        let hopper = run.hopper
        let side = dx < 0 ? -1.0 : 1.0
        let wide = SkyHopRules.cloudRadius + SkyHopRules.hurtRadius + 0.3
        for i in 0...10 {
            let s = seconds * Double(i) / 10
            let vy = hopper.vy - SkyHopRules.gravity * s
            if hopper.carried && vy > 0 { continue }
            let y = hopper.middle + hopper.vy * s - SkyHopRules.gravity * s * s / 2
            let x = hopper.x + side * min(abs(dx), SkyHopRules.topSpeed * s)
            for cloud in run.clouds where abs(cloud.y - y) < wide {
                let off = SkyHopRules.delta(from: x, to: cloud.x(at: run.time + s))
                let up = cloud.y - y
                if off * off + up * up < wide * wide { return false }
            }
        }
        return true
    }
}
