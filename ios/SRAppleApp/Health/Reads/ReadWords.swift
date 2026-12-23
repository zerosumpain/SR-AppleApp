import Foundation

// How a value is written on the health pages, and which day it was. The site
// words everything it can (`reads/words.ts`); these are for what is worked out
// here: the value under a finger, a chart's gridlines, its dates. They write
// what that writes, which is what `HomeBriefing` writes. PURE, Foundation only.
enum ReadWords {
    /// A value with its unit: "53%", "7h 24m", "22:35", "8,240", "5:31 /km".
    static func figure(_ value: Double, _ format: ReadFormat) -> String {
        guard value.isFinite else { return "—" }
        switch format {
        case .percent: return "\(whole(value))%"
        case .ms: return "\(whole(value)) ms"
        case .bpm: return "\(whole(value)) bpm"
        case .hours: return value < 0 ? "−" + HomeBriefing.hours(-value) : HomeBriefing.hours(value)
        case .minutes: return figure(value / 60, .hours)
        case .clock: return clock(value)
        case .steps, .count: return HomeBriefing.grouped(Int(value.rounded()))
        case .strain, .breaths, .vo2: return String(format: "%.1f", value)
        case .km: return value >= 100 ? "\(HomeBriefing.grouped(Int(value.rounded()))) km" : String(format: "%.1f km", value)
        case .pace: return "\(duration(value)) /km"
        case .speed: return String(format: "%.1f km/h", value)
        case .duration: return duration(value)
        case .degrees: return "\(whole(value))°"
        case .metres: return "\(HomeBriefing.grouped(Int(value.rounded()))) m"
        case .number: return value == value.rounded() ? HomeBriefing.grouped(Int(value)) : String(format: "%.1f", value)
        }
    }

    /// The same beside a gridline, where the page has said what it is: "50",
    /// "6h", "10k", "22:30".
    static func tick(_ value: Double, _ format: ReadFormat) -> String {
        switch format {
        case .percent, .degrees: return figure(value, format)
        case .ms, .bpm: return whole(value)
        case .hours, .minutes, .clock, .duration: return figure(value, format)
        case .pace: return duration(value)
        case .steps, .count, .metres, .km, .speed, .number:
            if abs(value) >= 1000 {
                // 8,250 is neither 8.2k nor 8.3k.
                guard (value / 100).rounded() * 100 == value else { return HomeBriefing.grouped(Int(value.rounded())) }
                let thousands = value / 1000
                return (thousands == thousands.rounded() ? "\(Int(thousands))" : String(format: "%.1f", thousands)) + "k"
            }
            return value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value)
        case .strain, .breaths, .vo2: return value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value)
        }
    }

    /// Seconds as a watch reads them: "42:10", "1:04:31".
    static func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded())), h = total / 3600
        return h > 0 ? String(format: "%d:%02d:%02d", h, total % 3600 / 60, total % 60) : String(format: "%d:%02d", total / 60, total % 60)
    }

    /// Hours from a midnight, as the clock had it: −1.4 is "22:36".
    static func clock(_ value: Double) -> String {
        let minutes = ((Int((value * 60).rounded()) % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    /// "The last seven days, 53%. Level with the month before"
    static func spoken(_ title: String, _ figure: String?, _ detail: String?) -> String {
        let lead = [title, figure].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        guard let detail, !detail.isEmpty else { return lead }
        return "\(lead). \(detail)"
    }

    private static func whole(_ value: Double) -> String {
        let n = Int(value.rounded())
        return n < 0 ? "−\(-n)" : "\(n)"
    }

    // MARK: - Days

    /// A date and nothing else: no zone, so no day it can slip into.
    struct Day: Equatable, Comparable {
        let year: Int
        /// 1 to 12.
        let month: Int
        let day: Int

        init(year: Int, month: Int, day: Int) {
            self.year = year
            self.month = month
            self.day = day
        }

        /// "2026-12-23", or anything that starts with one.
        init?(_ iso: String) {
            let parts = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
            self.init(year: parts[0], month: parts[1], day: parts[2])
        }

        /// Days since 1 January 1970, a Thursday. (Howard Hinnant's sum.)
        var number: Int {
            let y = month <= 2 ? year - 1 : year
            let era = (y >= 0 ? y : y - 399) / 400
            let ofEra = y - era * 400
            let ofYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
            return era * 146_097 + ofEra * 365 + ofEra / 4 - ofEra / 100 + ofYear - 719_468
        }

        init(number: Int) {
            let z = number + 719_468
            let era = (z >= 0 ? z : z - 146_096) / 146_097
            let ofEra = z - era * 146_097
            let y = (ofEra - ofEra / 1460 + ofEra / 36_524 - ofEra / 146_096) / 365
            let ofYear = ofEra - (365 * y + y / 4 - y / 100)
            let m = (5 * ofYear + 2) / 153
            let month = m < 10 ? m + 3 : m - 9
            self.init(year: y + era * 400 + (month <= 2 ? 1 : 0), month: month, day: ofYear - (153 * m + 2) / 5 + 1)
        }

        /// 0 is Monday.
        var weekday: Int { (((number + 3) % 7) + 7) % 7 }

        static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    }

    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
                         "November", "December"]
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// "Tue 15 Dec"
    static func short(_ day: Day) -> String { "\(weekdays[day.weekday].prefix(3)) \(dayMonth(day))" }

    /// The day it is, here.
    static func day(_ date: Date, calendar: Calendar = .current) -> Day {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return Day(year: parts.year ?? 2026, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// "Tue 22 Dec at 22:14", for an answer worked out on another day: its "this
    /// morning" is not this morning. Nil for today's, for one that does not say,
    /// and for a few hours either side of midnight, which is all one evening.
    static func asOf(_ iso: String, now: Date = Date(), calendar: Calendar = .current) -> String? {
        let whole = ISO8601DateFormatter(), parts = ISO8601DateFormatter()
        parts.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let made = parts.date(from: iso) ?? whole.date(from: iso), now.timeIntervalSince(made) > 3 * 3600,
              !calendar.isDate(made, inSameDayAs: now) else { return nil }
        let at = calendar.dateComponents([.hour, .minute], from: made)
        return "\(short(day(made, calendar: calendar))) at \(clock(Double(at.hour ?? 0) + Double(at.minute ?? 0) / 60))"
    }

    /// "15 Dec"
    static func dayMonth(_ day: Day) -> String { "\(day.day) \(months[day.month - 1].prefix(3))" }

    /// "December 2026", from "2026-12".
    static func month(_ key: String) -> String {
        guard let day = Day(key + "-01") else { return key }
        return "\(months[day.month - 1]) \(day.year)"
    }

    /// "Dec"
    static func monthShort(_ key: String) -> String {
        Day(key + "-01").map { String(months[$0.month - 1].prefix(3)) } ?? key
    }
}
