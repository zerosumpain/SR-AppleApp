import SwiftUI

// MARK: - Colour, across Health
//
// Every screen pushed from the Health tab speaks the same two colours, and says
// the same thing with each. (The tab itself has no band: it is the line, like
// every tab — `HealthLineViews.swift`.)
//
// - BROWN — the ink band — is the screen's headline. One band, at the top, on
//   every screen: the week on Activities, form on Segments, your routes on
//   Routes, the read on Insights, the outing, the stretch or the route on a
//   detail. Everything under it is paper. A second band would be a second
//   headline, and a tall one reads as intensity.
// - ORANGE ON BROWN (`accentOnDark`) is the kicker and the ONE lit figure: the
//   number the screen is about. Distance for a week, best time for a segment,
//   how many are improving. If two figures are lit, neither is.
// - ORANGE ON PAPER (`accent`) is what you can act on, or what is yours to
//   celebrate: the glyph of a way in, the one primary button, a best effort, a
//   live flag, the selected filter. Never body copy, never decoration.
// - Olive stays "the right way" and red stays "tripped". Neither is orange's
//   job, and orange is neither of theirs.

// MARK: - Days

/// An activity's day as it was lived, `yyyy-MM-dd`.
///
/// `startDateLocal` is read, not parsed through a Date, for the reason
/// `TrailFormat.date` gives: an evening run abroad must not slide into the
/// next day. The ISO instant, in the phone's zone, is the fallback.
enum ActivityDay {
    static func key(_ row: ActivityRow) -> String? {
        if let local = row.startDateLocal?.trimmingCharacters(in: .whitespaces), local.count >= 10 {
            let day = String(local.prefix(10))
            if isDayKey(day) { return day }
        }
        guard let date = isoDate(row.startDate) else { return nil }
        return formatter.string(from: date)
    }

    static func key(_ date: Date) -> String { formatter.string(from: date) }

    /// "2026-09-30" or "2026-09" → "September 2026".
    static func month(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count >= 2, let year = Int(parts[0]), let month = Int(parts[1]), (1...12).contains(month) else {
            return "Earlier"
        }
        return "\(monthNames[month - 1]) \(year)"
    }

    private static func isDayKey(_ value: String) -> Bool {
        let c = Array(value)
        return c.count == 10 && c[4] == "-" && c[7] == "-"
            && Int(String(c[0..<4])) != nil && Int(String(c[5..<7])) != nil && Int(String(c[8..<10])) != nil
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let monthNames = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]
}

/// One day of the last seven, for the week's bars.
struct ActivityWeekDay: Identifiable, Hashable {
    let key: String
    /// "M", "T" — the weekday under its bar.
    let initial: String
    let km: Double
    let count: Int
    let today: Bool
    var id: String { key }

    /// The seven days ending today, oldest first, from whatever rows are
    /// loaded. The list's first page is thirty, which always reaches back a
    /// week; a day with nothing on it is a real zero.
    static func lastSeven(_ rows: [ActivityRow], now: Date = Date()) -> [ActivityWeekDay] {
        var km: [String: Double] = [:]
        var count: [String: Int] = [:]
        for row in rows {
            guard let key = ActivityDay.key(row) else { continue }
            km[key, default: 0] += (row.distanceM ?? 0) / 1000
            count[key, default: 0] += 1
        }
        let calendar = Calendar.current
        let symbols = calendar.veryShortWeekdaySymbols
        return (0..<7).reversed().compactMap { back in
            guard let date = calendar.date(byAdding: .day, value: -back, to: now) else { return nil }
            let key = ActivityDay.key(date)
            let weekday = calendar.component(.weekday, from: date)
            return ActivityWeekDay(
                key: key,
                initial: symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : "",
                km: km[key] ?? 0,
                count: count[key] ?? 0,
                today: back == 0
            )
        }
    }
}

// MARK: - Routes, on ink

/// The Routes screen's headline: what you have saved, what works with no
/// signal, and the one thing to do here — plan another. That button is the
/// screen's one orange action.
struct RoutesBand: View {
    let saved: [PlannedRouteSummary]
    let loaded: Bool
    let offline: Int
    let waiting: Int
    @EnvironmentObject private var router: Router

    var body: some View {
        SRInkBand(kicker: "Routes", meta: meta, inset: 0) {
            SRInkCellGrid(figures: figures)
            Button {
                SRHaptic.tap()
                router.health.append(HealthRoute.planRoute)
            } label: {
                Label("Plan a route", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(SR.Text.bodyMedium(16))
                    .frame(maxWidth: .infinity, minHeight: 30)
            }
            .srButton(.prominent)
            .accessibilityIdentifier("routes-plan")
        }
    }

    private var meta: String? {
        waiting > 0 ? (waiting == 1 ? "1 walk waiting to upload" : "\(waiting) walks waiting to upload") : nil
    }

    private var figures: [SRInkFigure] {
        let longest = saved.map(\.distanceM).max()
        return [
            SRInkFigure(label: "Saved", value: loaded ? "\(saved.count)" : "—", lit: true),
            SRInkFigure(label: "Offline", value: "\(offline)"),
            SRInkFigure(label: "Longest", value: longest.map { TrailFormat.km($0) } ?? "—", unit: longest == nil ? nil : "km"),
            SRInkFigure(label: "Published", value: "\(saved.filter { $0.source == "imported" }.count)"),
        ]
    }
}
