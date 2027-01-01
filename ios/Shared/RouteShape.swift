import Foundation

/// The shape of a route, small enough to be a picture of it: north up, true to
/// its own proportions, in a square of one. PURE.
enum RouteShape {
    static func points(_ track: [(lat: Double, lon: Double)], most: Int = 140) -> [CGPoint] {
        guard track.count > 1 else { return [] }
        let step = max(1, track.count / most)
        var kept = track.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        if let last = track.last { kept.append(last) }
        let lats = kept.map(\.lat), lons = kept.map(\.lon)
        guard let south = lats.min(), let north = lats.max(), let west = lons.min(), let east = lons.max() else { return [] }
        // A degree of longitude is shorter the further from the equator.
        let squash = cos((south + north) / 2 * .pi / 180)
        let wide = (east - west) * squash, tall = north - south
        let side = max(wide, tall)
        // Round and round one spot is not a shape.
        guard side > 0.0002 else { return [] }
        return kept.map { point in
            CGPoint(x: 0.5 + ((point.lon - (west + east) / 2) * squash) / side, y: 0.5 - (point.lat - (south + north) / 2) / side)
        }
    }
}
