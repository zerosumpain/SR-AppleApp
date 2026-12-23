import Foundation

// Where the sun is, for the look that follows it.
//
// Real sun, not clock hours: dusk is before four in the afternoon in December
// and gone nine in June. Foundation only, so the Linux harness runs its tests
// (`LookTests`, `scripts/home-check.sh`). Who asks, and when a phone may change
// colour, is `SRDayClock`.

/// Daylight's four parts of a day.
enum SRDayPhase: String, CaseIterable, Identifiable {
    case morning, midday, dusk, night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: return "Morning"
        case .midday: return "Midday"
        case .dusk: return "Dusk"
        case .night: return "Night"
        }
    }
}

/// Sunrise and sunset, to within a couple of minutes. PURE.
enum SRSun {
    struct Place: Equatable {
        let latitude: Double
        let longitude: Double

        /// The middle of England: for a phone that has never said where it is.
        static let middle = Place(latitude: 52.6, longitude: -1.5)
    }

    enum Day: Equatable {
        case rises(Date, sets: Date)
        /// Above the horizon all day, and below it: far enough north or south.
        case alwaysUp
        case neverUp
    }

    /// The day whose noon is nearest to `date`, at `place`: the one `date`
    /// falls in, by the sun rather than by any clock. `days` moves along from it.
    static func day(at date: Date, _ place: Place, plus days: Double = 0) -> Day {
        // Days since noon on 1 January 2000, where the usual equation starts.
        let epoch = 946_728_000.0
        let cycle = ((date.timeIntervalSince1970 - epoch) / 86_400 + place.longitude / 360).rounded() + days
        let noon = cycle - place.longitude / 360
        let anomaly = rad(357.5291 + 0.98560028 * noon)
        let centre = 1.9148 * sin(anomaly) + 0.0200 * sin(2 * anomaly) + 0.0003 * sin(3 * anomaly)
        let along = rad((357.5291 + 0.98560028 * noon) + centre + 180 + 102.9372)
        let transit = noon + 0.0053 * sin(anomaly) - 0.0069 * sin(2 * along)
        let tilt = asin(sin(along) * sin(rad(23.4397)))
        let north = rad(place.latitude)
        // The sun's top edge at the horizon, with the air bending it up.
        let turn = (sin(rad(-0.833)) - sin(north) * sin(tilt)) / (cos(north) * cos(tilt))
        guard turn < 1 else { return .neverUp }
        guard turn > -1 else { return .alwaysUp }
        let half = acos(turn) / (2 * .pi)
        func when(_ value: Double) -> Date { Date(timeIntervalSince1970: epoch + value * 86_400) }
        return .rises(when(transit - half), sets: when(transit + half))
    }

    private static func rad(_ degrees: Double) -> Double { degrees * .pi / 180 }
}

extension SRDayPhase {
    /// The part of the day it is at `date`, at `place`. PURE.
    ///
    /// Morning runs from first light to three hours after sunrise, dusk from
    /// an hour and a half before sunset to an hour and a half after it; a
    /// short winter day gives each less, so midday is never squeezed out.
    static func at(_ date: Date, _ place: SRSun.Place = .middle) -> SRDayPhase {
        // Where the sun sets late enough, yesterday's dusk is still going.
        if case .rises(_, sets: let set) = SRSun.day(at: date, place, plus: -1), date < set + afterglow, date >= set { return .dusk }
        switch SRSun.day(at: date, place) {
        case .alwaysUp: return .midday
        case .neverUp: return .night
        case .rises(let rise, sets: let set):
            let long = set.timeIntervalSince(rise)
            if date < rise - firstLight || date >= set + afterglow { return .night }
            if date < rise + min(3 * 3_600, long * 0.4) { return .morning }
            return date < set - min(1.5 * 3_600, long * 0.2) ? .midday : .dusk
        }
    }

    private static let firstLight: TimeInterval = 45 * 60
    private static let afterglow: TimeInterval = 90 * 60
}
