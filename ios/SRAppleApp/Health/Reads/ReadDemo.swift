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

    // MARK: - What the demo's own lists are drawn from

    /// An outing from before the nine on the demo's list.
    struct Outing {
        let id: String
        let name: String
        let type: String
        let daysAgo: Int
        let hour: Double
        let km: Double
        let seconds: Double
        let climb: Double?
        let bpm: Double?
    }

    /// Every go there has been at one segment, newest first.
    struct Goes {
        struct Go {
            let outing: String
            let name: String
            let daysAgo: Int
            let hour: Double
            let seconds: Double
            let bpm: Double?
        }

        let direction: String
        let deltaPct: Double?
        let daysSincePb: Int?
        let spark: [Double]
        let goes: [Go]
    }

    static let outings: [Outing] = outings(in: answers)

    static func outings(in answers: [String: Any]) -> [Outing] {
        ((answers["demo/outings"] as? [[Any]]) ?? []).compactMap { row in
            guard row.count == 9, let id = row[0] as? String, let name = row[1] as? String, let type = row[2] as? String,
                  let ago = row[3] as? Int, let km = row[5] as? Double, let seconds = row[6] as? Double else { return nil }
            return Outing(id: id, name: name, type: type, daysAgo: ago, hour: (row[4] as? Double) ?? 8, km: km, seconds: seconds,
                          climb: row[7] as? Double, bpm: row[8] as? Double)
        }
    }

    static func goes(_ segment: Int) -> Goes? { goes(segment, in: answers) }

    static func goes(_ segment: Int, in answers: [String: Any]) -> Goes? {
        guard let of = (answers["demo/goes"] as? [String: Any])?[String(segment)] as? [String: Any] else { return nil }
        let goes = ((of["goes"] as? [[Any]]) ?? []).compactMap { row -> Goes.Go? in
            guard row.count == 6, let outing = row[0] as? String, let name = row[1] as? String, let ago = row[2] as? Int, let seconds = row[4] as? Double else { return nil }
            return .init(outing: outing, name: name, daysAgo: ago, hour: (row[3] as? Double) ?? 8, seconds: seconds, bpm: row[5] as? Double)
        }
        return Goes(direction: (of["direction"] as? String) ?? "unknown", deltaPct: of["deltaPct"] as? Double, daysSincePb: of["daysSincePb"] as? Int,
                    spark: (of["spark"] as? [Double]) ?? [], goes: goes)
    }

    // MARK: - The phone's own steps

    /// Steps a day, oldest first and ending yesterday: the year the demo's page
    /// about steps is drawn from, so the two agree.
    static let steps: [Double] = steps(in: answers)

    static func steps(in answers: [String: Any]) -> [Double] {
        let days = ((answers["measures/steps"] as? [String: Any])?["days"] as? [String: Any])?["values"] as? [Any]
        return (days ?? []).map { (($0 as? Double) ?? ($0 as? Int).map(Double.init) ?? 0).rounded() }
    }

    /// A day's steps over its hours, as a made-up day goes: out, lunch, home and
    /// a walk after tea, no two alike. `until`: as much of it as there has been.
    static func hours(_ total: Double, seed: Int, until: Double = 24) -> [Double] {
        let usual: [Double] = [0, 0, 0, 0, 0, 0, 1, 4, 9, 6, 4, 4, 8, 7, 5, 5, 6, 9, 8, 5, 3, 2, 1, 0]
        let each = usual.enumerated().map { hour, share -> Double in
            let mixed = UInt64(truncatingIfNeeded: seed &* 97 &+ hour &* 31 &+ 1) &* 0x9E37_79B9_7F4A_7C15
            return share * (0.35 + 1.3 * Double((mixed >> 40) & 0xFF) / 255) * min(1, max(0, until - Double(hour)))
        }
        let sum = each.reduce(0, +)
        // Before anybody is up: what there is, over the hours there have been.
        guard sum > 0 else { return usual.indices.map { Double($0) < max(1, until) ? total / max(1, until.rounded(.up)) : 0 } }
        return each.map { $0 / sum * total }
    }

    // MARK: - An answer

    static func all(_ data: Data) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
    }

    /// The answer to `api/native/health/<path>`, or nil for one there is none to.
    static func answer(_ path: String, now: Date) -> String? {
        let home = "api/native/health/"
        guard path.hasPrefix(home), let answer = answers[String(path.dropFirst(home.count))] else { return nil }
        return text(answer, today: day(now))
    }

    static func day(_ now: Date) -> ReadWords.Day {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return .init(year: parts.year ?? 2026, month: parts.month ?? 1, day: parts.day ?? 1)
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
        case "my": return "\(ReadWords.months[months % 12]) \(months / 12)"
        case "y": return String(today.year + by)
        case "dm": return "\(day.day) \(ReadWords.months[day.month - 1])"
        case "dmy": return "\(day.day) \(ReadWords.months[day.month - 1]) \(day.year)"
        case "wd": return ReadWords.weekdays[day.weekday]
        case "now": return String(format: "%04d-%02d-%02dT08:00:00.000Z", day.year, day.month, day.day)
        default: return ""
        }
    }
}
