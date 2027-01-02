import Foundation

// The family's own coach: what is kept, which is only on this phone, and what is
// sent to be answered. PURE, Foundation only.
//
// The site works the advice out and forgets it (SR-Main `family/coach`), so the
// check-ins have to be remembered somewhere, and that is here.

/// What the site says of the coach: whose is on, and no more about a grown-up's.
struct FamilyCoachState: Decodable, Equatable {
    struct Child: Decodable, Equatable {
        let name: String
        let light: FamilyCoachLight?
    }

    /// "full", "light", or "own" for the owner, whose coach is under Health.
    let kind: String
    let on: Bool
    let children: [Child]
    let others: [String]
}

/// A child's: encouragement, and nothing to fall short of.
struct FamilyCoachLight: Decodable, Equatable {
    struct Note: Decodable, Equatable { let title: String; let line: String }
    let day: String
    let word: String
    let line: String
    let notes: [Note]
}

struct FamilyCoachAnswer: Decodable {
    let kind: String
    let light: FamilyCoachLight?
    let read: CoachRead?
}

/// One check-in with its day, in the site's own shape.
struct FamilyCoachLog: Codable, Equatable {
    var day: String
    var log: CoachLog

    private enum Key: String, CodingKey { case day }

    init(day: String, log: CoachLog) { (self.day, self.log) = (day, log) }

    init(from decoder: Decoder) throws {
        day = try decoder.container(keyedBy: Key.self).decode(String.self, forKey: .day)
        log = try CoachLog(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        try log.encode(to: encoder)
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(day, forKey: .day)
    }
}

/// What they have told it. Merged as the site merges the owner's (`saveLog` in
/// SR-Health): said again the same day it changes what was answered and leaves
/// the rest, and a red flag can be raised and never lowered.
struct FamilyCoachKept: Codable, Equatable {
    var logs: [FamilyCoachLog] = []
    var profile: CoachProfile?

    mutating func say(_ log: CoachLog, day: String) {
        if log.flag == true { profile?.cleared = nil }
        guard let i = logs.firstIndex(where: { $0.day == day && $0.log.kind == log.kind && $0.log.activityId == log.activityId }) else {
            logs.append(FamilyCoachLog(day: day, log: log))
            return
        }
        var was = logs[i].log
        if log.pain != nil { was.limp = log.limp }
        was.energy = log.energy ?? was.energy
        was.legs = log.legs ?? was.legs
        was.pain = log.pain ?? was.pain
        was.place = log.place ?? was.place
        was.ill = log.ill ?? was.ill
        was.effort = log.effort ?? was.effort
        was.minutes = log.minutes ?? was.minutes
        was.lifts = log.lifts ?? was.lifts
        if log.flag == true { was.flag = true }
        logs[i].log = was
    }
}

/// An outing, as the site's coach reads one.
struct FamilyCoachOuting: Encodable, Equatable {
    let id: String
    let name: String
    let type: String
    let indoor: Bool
    let day: String
    let minutes: Double
    let km: Double?
    let climbM: Double?
    let bpm: Double?
    let kcal: Double?
}

/// Each column ends today, a day to an entry and nil for a day without.
struct FamilyCoachSent: Encodable {
    var today: String
    /// A child's is never sent.
    var age: Int?
    var sex: String?
    var columns: [String: [Double?]]
    var outings: [FamilyCoachOuting] = []
    var logs: [FamilyCoachLog] = []
    var profile: CoachProfile?
}

enum FamilyCoachSums {
    /// Hours asleep each night, filed under the morning it ended on. A phone and a
    /// Watch write the same night twice, so what overlaps is counted once.
    static func nights(_ asleep: [(start: Date, end: Date)], days: Int, now: Date, calendar: Calendar = .current) -> [Double?] {
        var out = [Double?](repeating: nil, count: days)
        let today = calendar.startOfDay(for: now)
        var covered = Date.distantPast
        for one in asleep.sorted(by: { $0.start < $1.start }) where one.end > covered {
            let from = max(one.start, covered)
            covered = one.end
            // From six in the evening it belongs to the next morning.
            let morning = calendar.startOfDay(for: one.start.addingTimeInterval(6 * 3600))
            guard let ago = calendar.dateComponents([.day], from: morning, to: today).day, ago >= 0, ago < days else { continue }
            out[days - 1 - ago, default: 0] += one.end.timeIntervalSince(from) / 3600
        }
        return out.map { $0.map { min(24, ($0 * 100).rounded() / 100) } }
    }

    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year ?? 2027, p.month ?? 1, p.day ?? 1)
    }
}

private extension Array where Element == Double? {
    subscript(i: Int, default or: Double) -> Double {
        get { self[i] ?? or }
        set { self[i] = newValue }
    }
}

// MARK: - Against last year

/// This month against the same month a year ago, and the year so far against
/// last year by the same day. Off this phone's own Apple Health.
struct StepsYear: Equatable {
    static let usual = 5
    static let range = 0...50

    /// "January"
    let month: String
    /// The same month last year, a day.
    let before: Double
    /// That and the share on top, to the nearest ten.
    let target: Int
    /// This month so far, a day, before today. Nil on its first.
    let now: Double?
    /// Every step of the year so far less last year's by the same day. Nil where
    /// either year hasn't enough days in it.
    let ahead: Double?

    /// `days` oldest first and ending yesterday; nil where there were none.
    /// Nil for somebody whose phone wasn't counting last year.
    init?(_ days: [Double?], today: ReadWords.Day, percent: Int) {
        func value(_ number: Int) -> Double? {
            let i = days.count - (today.number - number)
            return days.indices.contains(i) ? days[i] : nil
        }
        func all(_ from: ReadWords.Day, _ to: Int) -> [Double] { from.number <= to ? (from.number...to).compactMap(value) : [] }
        let year = today.year - 1
        let first = ReadWords.Day(year: year, month: today.month, day: 1)
        let next = today.month == 12 ? ReadWords.Day(year: year + 1, month: 1, day: 1) : ReadWords.Day(year: year, month: today.month + 1, day: 1)
        let then = all(first, next.number - 1)
        // Half of it, or it's only a few days that happened to be counted.
        guard then.count >= 15 else { return nil }
        month = ReadWords.months[today.month - 1]
        before = then.reduce(0, +) / Double(then.count)
        target = Int((before * (1 + Double(percent) / 100) / 10).rounded()) * 10
        let here = all(ReadWords.Day(year: today.year, month: today.month, day: 1), today.number - 1)
        now = here.isEmpty ? nil : here.reduce(0, +) / Double(here.count)

        // Day for day, and only the days both years have.
        let start = ReadWords.Day(year: today.year, month: 1, day: 1).number, was = ReadWords.Day(year: year, month: 1, day: 1).number
        let pairs = (0..<max(0, today.number - start)).compactMap { i in value(start + i).flatMap { a in value(was + i).map { a - $0 } } }
        ahead = !pairs.isEmpty && Double(pairs.count) >= Double(today.number - start) * 0.7 ? pairs.reduce(0, +) : nil
    }

    /// "3,120 to go", against what the phone has counted so far.
    func today(_ count: Int) -> ReadStop {
        let left = target - count
        return ReadStop(key: "target", title: "Today\u{2019}s target", detail: left > 0 ? "\(FamilySteps.figure(left)) to go" : "Done, with \(FamilySteps.figure(-left)) over",
                        figure: FamilySteps.figure(target), tone: left > 0 ? .plain : .good)
    }

    var soFar: ReadStop? {
        now.map { now in
            let by = Int(((now / before - 1) * 100).rounded())
            return ReadStop(key: "month", title: "\(month) so far", detail: by == 0 ? "Level with last \(month)" : "\(abs(by))% \(by > 0 ? "up" : "down") on last \(month), when you averaged \(FamilySteps.figure(Int(before.rounded())))",
                            figure: FamilySteps.figure(Int(now.rounded())), tone: Int(now) >= target ? .good : .plain)
        }
    }

    var year: ReadStop? {
        ahead.map { by in
            ReadStop(key: "year", title: "The year so far", detail: abs(by) < 1 ? "Level with last year by now" : "\(by > 0 ? "Ahead of" : "Behind") last year by now", figure: FamilySteps.figure(Int(abs(by).rounded())), tone: by > 0 ? .good : .plain)
        }
    }

    /// Where the target comes from.
    func why(_ percent: Int) -> String {
        let was = "Last \(month) you averaged \(FamilySteps.figure(Int(before.rounded()))) a day."
        return percent == 0 ? was + " You\u{2019}re aiming to match it." : was + " You\u{2019}re aiming for \(percent)% more."
    }
}
