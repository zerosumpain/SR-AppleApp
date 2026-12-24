import Foundation

// Which day an outing belongs to, and the seven that make the week.
//
// The pages pushed from the Health tab are drawn as the tab is: a sentence, a
// picture the page's line leaves from, and that line down through the stops
// (`Reads/ReadViews.swift`). Colour is whose a thing is, and says so wherever it
// turns up: a run is a run's colour on every page, sleep is sleep's. The accent
// is what there is to do next, once a page. Green is the right way and red is
// wrong, and neither is ever only decoration.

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
