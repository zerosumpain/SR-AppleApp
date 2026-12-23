import Foundation

/// The demo's answers for the health pages behind the front one: a made-up
/// year, put through SR-Health's own code and kept beside this file as
/// `health-reads-demo.json` (made there by `reads/phone-demo.test.ts`).
///
/// It is shown on whatever day somebody opens it, so its dates are kept as how
/// far they are from today, "{{dm:-11}}", and filled in here.
enum ReadDemo {
    private static let answers: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "health-reads-demo", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return all(data)
    }()

    static func all(_ data: Data) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    /// The answer to `api/native/health/<path>`, or nil for one there is none to.
    static func answer(_ path: String, now: Date) -> String? {
        let home = "api/native/health/"
        guard path.hasPrefix(home), let answer = answers[String(path.dropFirst(home.count))] else { return nil }
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return text(answer, today: .init(year: parts.year ?? 2026, month: parts.month ?? 1, day: parts.day ?? 1))
    }

    static func text(_ answer: Any, today: ReadWords.Day) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: answer) else { return nil }
        return filled(String(decoding: data, as: UTF8.self), today: today)
    }

    /// Every "{{kind:days}}" in it, written for today. PURE.
    static func filled(_ text: String, today: ReadWords.Day) -> String {
        var out = "", rest = Substring(text)
        while let open = rest.range(of: "{{"), let close = rest[open.upperBound...].range(of: "}}") {
            out += rest[..<open.lowerBound]
            let parts = rest[open.upperBound..<close.lowerBound].split(separator: ":")
            out += parts.count == 2 ? Int(parts[1]).map { written(String(parts[0]), $0, today) } ?? "" : ""
            rest = rest[close.upperBound...]
        }
        return out + rest
    }

    private static func written(_ kind: String, _ by: Int, _ today: ReadWords.Day) -> String {
        let day = ReadWords.Day(number: today.number + by)
        let months = today.year * 12 + today.month - 1 + by
        switch kind {
        case "iso": return String(format: "%04d-%02d-%02d", day.year, day.month, day.day)
        case "ym": return String(format: "%04d-%02d", months / 12, months % 12 + 1)
        case "mn": return ReadWords.months[months % 12]
        case "dm": return "\(day.day) \(ReadWords.months[day.month - 1])"
        case "wd": return ReadWords.weekdays[day.weekday]
        case "now": return String(format: "%04d-%02d-%02dT08:00:00.000Z", day.year, day.month, day.day)
        default: return ""
        }
    }
}
