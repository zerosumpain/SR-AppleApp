import Foundation

// What research says on the phone, and the little it works out: the sentence at
// the top, dates, what is new, when to read a running run again. The same words
// as the site. Foundation only.

/// A piece of what the reader typed in an "add" box.
struct ResearchInput: Equatable {
    var urls: [String] = []
    var question = ""
}

enum ResearchWords {
    static let needsUpdate = "This needs the site to be updated first."

    /// What went wrong, in words a person can act on. A list or board that is
    /// not there (404) is a site without these routes yet.
    static func trouble(status: Int?, message: String, one: Bool = false) -> String {
        switch status {
        case 401: return "This iPhone needs pairing again."
        case 404: return one ? "That is not there any more." : needsUpdate
        default: return message
        }
    }

    static func count(_ n: Int, _ one: String, _ many: String? = nil) -> String {
        "\(n) \(n == 1 ? one : many ?? one + "s")"
    }

    /// The top of the board.
    static func sentence(working: Int, new: Int, total: Int) -> LineSentence {
        guard total > 0 || working > 0 else {
            return LineSentence(runs: [.init("Nothing researched yet.", .strong), .init(" Ask something below.")])
        }
        var runs: [LineSentence.Run] = []
        if working > 0 {
            runs = [.init("\(count(working, "piece")) of research", .strong), .init(" \(working == 1 ? "is" : "are") working")]
        }
        if new > 0 {
            runs += [.init(runs.isEmpty ? "" : ", and "), .init("\(new) \(new == 1 ? "has" : "have") something new", .strong)]
        }
        if runs.isEmpty { runs = [.init("\(count(total, "run"))", .strong), .init(" to look back on")] }
        return LineSentence(runs: runs + [.init(".")])
    }

    /// The one line for Home, or nil when nothing is new.
    static func homeLine(_ new: ResearchNew?) -> (title: String, detail: String, runId: String?)? {
        guard let new, new.runs > 0 else { return nil }
        let title = new.runs == 1 ? "Something new in your research" : "New in \(new.runs) pieces of research"
        let detail = new.latest.map { [$0.topic, $0.line].filter { !$0.isEmpty }.joined(separator: ": ") } ?? ""
        return (title, detail, new.runs == 1 ? new.latest?.id : nil)
    }

    static func statusWords(_ status: String) -> String {
        switch status {
        case "draft": return "Starting"
        case "working": return "Working"
        case "resting": return "Resting until its next look"
        case "paused": return "Paused"
        case "complete": return "Finished"
        case "partial": return "Finished, in part"
        case "failed": return "Did not finish"
        case "cancelled": return "Stopped"
        default: return status.prefix(1).uppercased() + status.dropFirst()
        }
    }

    /// The library's filters, as `GET /research?status=` reads them.
    static let filters: [(id: String, label: String)] = [("", "All"), ("live", "Working"), ("done", "Finished"), ("stopped", "Stopped")]

    static func standing(_ id: String) -> String? {
        switch id {
        case "agreed": return "Several sources agree"
        case "single": return "One source"
        case "disputed": return "Disputed"
        case "contradicted": return "Contradicted"
        default: return nil
        }
    }

    static func stance(_ stance: String) -> String { stance == "contradicts" ? "Says otherwise" : "Supports it" }

    static func readState(_ state: String) -> String {
        switch state {
        case "found": return "Found, not read yet"
        case "read": return "Read"
        case "used": return "Used"
        case "unreadable": return "Could not be read"
        default: return ""
        }
    }

    /// How often to read a run again while its screen shows, or nil when nothing
    /// will change. The site's own rates.
    static func pollSeconds(status: String, live: Bool) -> Double? {
        guard live else { return nil }
        return status == "working" || status == "draft" ? 5 : 15
    }

    /// Marking a run seen and reading it again would take the "new" marks away
    /// seconds after they appeared, so what was new on this visit stays marked.
    static func keepNew(_ updates: [ResearchUpdate], seen: inout Set<String>) -> [ResearchUpdate] {
        for u in updates where u.isNew { seen.insert(u.id) }
        return updates.map { u in
            var u = u
            u.isNew = seen.contains(u.id)
            return u
        }
    }

    /// A claim check still to be answered.
    static func checking(_ status: String) -> Bool { status == "queued" || status == "working" }
    static let checkSeconds: Double = 5

    // MARK: - Dates

    static let zone = TimeZone(identifier: "Europe/London") ?? .current

    static func date(_ iso: String?) -> Date? {
        guard let iso else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }

    private static func said(_ d: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = zone
        f.dateFormat = format
        return f.string(from: d)
    }

    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    /// "Today", "Yesterday", "Tuesday", "12 November", with the year once it is
    /// not this one.
    static func dayName(_ iso: String?, now: Date = Date()) -> String {
        guard let at = date(iso) else { return "" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: at), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        if abs(days) < 6 { return said(at, "EEEE") }
        return said(at, calendar.component(.year, from: at) == calendar.component(.year, from: now) ? "d MMMM" : "d MMMM yyyy")
    }

    /// "just now", "2 hours ago", then the day.
    static func ago(_ iso: String?, now: Date = Date()) -> String {
        guard let at = date(iso) else { return "" }
        let gone = now.timeIntervalSince(at)
        if gone >= 0 && gone < 60 { return "just now" }
        if gone >= 0 && gone < 3600 { return "\(count(Int(gone / 60), "minute")) ago" }
        if gone >= 0 && gone < 86_400 { return "\(count(Int(gone / 3600), "hour")) ago" }
        return dayName(iso, now: now)
    }

    static func day(_ iso: String?) -> String {
        guard let at = date(iso), !(iso ?? "").hasPrefix("1970-01-01") else { return "" }
        return said(at, "d MMMM yyyy")
    }

    static func duration(ms: Double) -> String {
        let s = Int((max(0, ms) / 1000).rounded())
        if s < 60 { return count(s, "second") }
        if s < 3600 { return "\(s / 60) min \(s % 60) s" }
        if s < 2 * 86_400 { return "\(s / 3600) h \((s % 3600) / 60) min" }
        return "\(s / 86_400) days"
    }

    struct Day: Equatable, Identifiable {
        let id: String
        let items: [ResearchUpdate]
    }

    /// The feed under each day's name, in the order it came.
    static func byDay(_ updates: [ResearchUpdate], now: Date = Date()) -> [Day] {
        var out: [(String, [ResearchUpdate])] = []
        for u in updates {
            let day = dayName(u.at, now: now)
            if out.last?.0 == day { out[out.count - 1].1.append(u) } else { out.append((day, [u])) }
        }
        return out.map { Day(id: $0.0, items: $0.1) }
    }

    // MARK: - What is typed

    /// All web addresses: links to read. Anything else: a question. The site
    /// reads its own box the same way.
    static func readInput(_ text: String) -> ResearchInput {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        let urls = words.compactMap(address)
        if !words.isEmpty && urls.count == words.count { return ResearchInput(urls: urls) }
        return ResearchInput(question: trimmed)
    }

    /// A web address, with "www." given its https; nil for anything else.
    static func address(_ word: String) -> String? {
        let full = word.lowercased().hasPrefix("www.") ? "https://" + word : word
        guard let url = URL(string: full), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              url.host?.contains(".") == true else { return nil }
        return full
    }

    /// The first line of the links box that is not a web address.
    static func badLink(_ text: String) -> String? {
        links(text).first { address($0) == nil }
    }

    static func links(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
