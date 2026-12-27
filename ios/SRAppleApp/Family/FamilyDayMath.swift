import Foundation

// Everyone's day, by how far from home: the arithmetic behind
// `FamilyDayLanes`. PURE and Foundation-only (`FamilyDayMathTests`, on Linux).
//
// A phone that is not moving sends next to nothing, so a trail is bursts with
// long silences between them. Drawn as it comes, a day at school was a blip on
// the way in, a blip on the way out and nothing for the six hours that matter.
// A silence that ends where it began is somebody staying put, and is drawn as
// that; only one that ends somewhere else is a stretch nobody saw.
enum FamilyDayMath {
    struct Sample: Equatable {
        /// Seconds since the window opened.
        let t: Double
        let km: Double
        let lat: Double
        let lon: Double
    }

    /// One person's day: what is known, and the silences they moved in.
    struct Day: Equatable {
        var stretches: [[Sample]] = []
        /// From the last fix before to the first one after.
        var gaps: [Gap] = []

        struct Gap: Equatable {
            let from: Sample
            let to: Sample
        }
    }

    /// Nearer than this is home (`FamilyOrbitMath.homeKm`).
    static let homeKm = 0.15
    /// The scale's knee: a walk to school and a drive to the coast both show.
    static let knee = 0.3
    /// A silence longer than this needs explaining.
    static let gapSeconds = 600.0
    /// It ended where it began, give or take a building and a poor fix.
    static let samePlaceKm = 0.25
    /// Past this long unheard from, away from home, nobody can say.
    static let holdSeconds = 3600.0

    /// The day from its fixes, oldest first, on to `end`.
    static func day(_ samples: [Sample], end: Double) -> Day {
        var out = Day(), current: [Sample] = []
        for sample in samples where sample.t >= 0 && sample.t <= end {
            if let last = current.last {
                if sample.t <= last.t { continue }
                if sample.t - last.t > gapSeconds && !samePlace(last, sample) {
                    out.stretches.append(current)
                    out.gaps.append(.init(from: last, to: sample))
                    current = []
                }
            }
            current.append(sample)
        }
        guard let last = current.last else { return out }
        // Back to the morning: whoever is first heard from at home woke there.
        if out.stretches.isEmpty, let first = current.first, first.km < homeKm, first.t > 0 {
            current.insert(.init(t: 0, km: first.km, lat: first.lat, lon: first.lon), at: 0)
        } else if let first = out.stretches.first?.first, first.km < homeKm, first.t > 0 {
            out.stretches[0].insert(.init(t: 0, km: first.km, lat: first.lat, lon: first.lon), at: 0)
        }
        // On to now: at home until heard otherwise, elsewhere for an hour.
        let until = last.km < homeKm ? end : min(end, last.t + holdSeconds)
        if until > last.t { current.append(.init(t: until, km: last.km, lat: last.lat, lon: last.lon)) }
        out.stretches.append(current)
        return out
    }

    static func samePlace(_ a: Sample, _ b: Sample) -> Bool {
        if a.km < homeKm && b.km < homeKm { return true }
        let north = (b.lat - a.lat) * 111.32
        let east = (b.lon - a.lon) * 111.32 * cos(a.lat * .pi / 180)
        return (north * north + east * east).squareRoot() < samePlaceKm
    }

    /// How far from home at `t`; nil where nobody saw.
    static func km(_ day: Day, at t: Double) -> Double? {
        for stretch in day.stretches {
            guard let first = stretch.first, let last = stretch.last, t >= first.t, t <= last.t else { continue }
            guard let next = stretch.firstIndex(where: { $0.t >= t }), next > 0 else { return first.km }
            let a = stretch[next - 1], b = stretch[next]
            return a.km + (b.km - a.km) * (t - a.t) / max(b.t - a.t, 1)
        }
        return nil
    }

    /// Height, 0…1, on one log scale for everyone, so two people's days
    /// compare. Home is flat: a fix that wanders round the house is not a trip.
    static func height(km: Double, maxKm: Double) -> Double {
        guard maxKm > 0, km >= homeKm else { return 0 }
        return min(1, log1p(km / knee) / log1p(maxKm / knee))
    }

    struct Point: Equatable {
        var x: Double
        var y: Double
    }

    /// The slopes of a smooth line through `points` that never passes a peak or
    /// dips under a plateau (Fritsch and Carlson): a curve must not say
    /// somebody went further than they did.
    static func slopes(_ points: [Point]) -> [Double] {
        guard points.count > 1 else { return points.map { _ in 0 } }
        let steps = zip(points, points.dropFirst()).map { a, b in b.x > a.x ? (b.y - a.y) / (b.x - a.x) : 0 }
        var out = [steps[0]]
        for i in 1..<points.count - 1 {
            let a = steps[i - 1], b = steps[i]
            out.append(a * b <= 0 ? 0 : 2 * a * b / (a + b))
        }
        out.append(steps[steps.count - 1])
        return out
    }

    /// The hours to write under it: every one, two, three or six, whichever
    /// first leaves each `room` to be read in.
    static func hourStep(span: Double, width: Double, room: Double) -> Int {
        let hour = width * 3600 / max(span, 1)
        return [1, 2, 3, 6].first { hour * Double($0) >= room } ?? 12
    }

    /// The window: 05:00 today (or the first fix, if somebody was out
    /// earlier) to now.
    static func window(now: Date, trails: [[[Double]]], calendar: Calendar = .current) -> (start: Double, end: Double) {
        let five = calendar.date(bySettingHour: 5, minute: 0, second: 0, of: now) ?? calendar.startOfDay(for: now)
        let earliest = trails.compactMap { $0.first(where: { $0.count >= 3 })?[2] }.min()
        let dayStart = calendar.startOfDay(for: now).timeIntervalSince1970
        let start = min(five.timeIntervalSince1970, max(earliest ?? .infinity, dayStart))
        return (start, max(now.timeIntervalSince1970, start + 3600))
    }
}
