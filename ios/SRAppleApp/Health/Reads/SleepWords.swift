import Foundation

// How the hub's night is said on the phone. PURE, Foundation only.
enum SleepWords {
    /// "7h24m", as the site's hub writes it, is "7h 24m" everywhere else.
    static func spaced(_ raw: String) -> String {
        guard let h = raw.firstIndex(of: "h"), raw.index(after: h) < raw.endIndex, raw[raw.index(after: h)].isNumber else { return raw }
        let minutes = raw[raw.index(after: h)...]
        return "\(raw[...h]) \(minutes.hasPrefix("0") && minutes.dropFirst().first?.isNumber == true ? String(minutes.dropFirst()) : String(minutes))"
    }

    /// 7.08 is "7h 5m"; nothing is a dash, never a nought.
    static func hours(_ value: Double?) -> String {
        guard let value, value > 0, value.isFinite else { return "—" }
        return HomeBriefing.hours(value)
    }

    /// "Wed 23 Dec"
    static func day(_ iso: String) -> String { ReadWords.Day(iso).map(ReadWords.short) ?? iso }

    /// "Wed 23 Dec. Scored 78%. The Watch had 5h 27m"
    static func night(_ date: String, score: Double?, watch: String?) -> String {
        [day(date), score.map { "Scored \(Int($0.rounded()))%" }, watch.map { "The Watch had \($0)" } ?? "Nothing from the Watch"].compactMap { $0 }.joined(separator: ". ")
    }

    /// One of the seven, read aloud: "Wed 23 Dec. Strap 7h 24m, Watch 7h 15m, scored 86%"
    static func row(_ date: String, strap: Double?, watch: Double?, score: Double?) -> String {
        "\(day(date)). \(had(strap: strap, watch: watch, score: score))"
    }

    static func had(strap: Double?, watch: Double?, score: Double?) -> String {
        let had = { (value: Double?) in hours(value) == "—" ? "nothing" : hours(value) }
        return "Strap \(had(strap)), Watch \(had(watch))" + (score.map { ", scored \(Int($0.rounded()))%" } ?? "")
    }

    /// "Last night", or which it was where nothing has synced since: the words
    /// the site has for it beside the measure (SR-Health, `latestWord`).
    static func title(_ date: String, today: ReadWords.Day) -> String {
        let ago = ReadWords.Day(date).map { today.number - $0.number } ?? 0
        return ago < 1 ? "Last night" : ago == 1 ? "Yesterday morning" : "\(ago) days ago"
    }

    /// The page's sentence where the measure's own did not come.
    static func lastNight(_ asleep: String?, on date: String?, score: Double?, today: ReadWords.Day) -> LineSentence {
        guard let asleep else { return LineSentence(runs: [.init("No night yet. One appears here once the strap or the Watch has synced it.")]) }
        let which = date.flatMap { title($0, today: today) == "Last night" ? nil : day($0) }
        var runs: [LineSentence.Run] = [.init("You slept "), .init(spaced(asleep), .strong), .init(which.map { " on the night to \($0)" } ?? " last night")]
        if let score { runs.append(.init(", scored \(Int(score.rounded()))%")) }
        return LineSentence(runs: runs + [.init(".")])
    }

    /// One of the overnight pairs, read aloud.
    static func vital(_ label: String, strap: String?, watch: String?, words: String?) -> String {
        [label, "Strap, \(strap ?? "no reading")", "Watch, \(watch ?? "no reading")", words].compactMap { $0 }.joined(separator: ". ")
    }
}
