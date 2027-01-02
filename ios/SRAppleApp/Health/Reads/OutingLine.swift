import Foundation

// What the pages about outings and segments say from what this phone already
// has: the words that are there before the site's reading of them lands, and
// the only ones there are when it does not. PURE, Foundation only.
enum OutingLine {
    /// One outing, as far as it was measured. `sport` is `Sport.key`.
    struct Outing: Equatable {
        var sport = "run"
        var metres: Double? = nil
        var seconds: Double = 0
        /// Seconds to the kilometre.
        var pace: Double? = nil
        /// Read in minutes to the kilometre rather than kilometres an hour.
        var paced = true
        var climb: Double? = nil
        var bpm: Double? = nil
        /// "Tue 22 Dec"
        var day = ""
        /// "2nd best, heron.slate.ridge, 4:12"
        var note: String? = nil
    }

    /// One of them, as it goes in a sentence.
    static func noun(_ sport: String) -> String {
        switch sport {
        case "run": return "run"
        case "trail_run": return "trail run"
        case "ride": return "ride"
        case "mtb": return "mountain bike ride"
        case "hike": return "hike"
        case "walk": return "walk"
        case "swim": return "swim"
        default: return "outing"
        }
    }

    /// "7.42 km", or nothing for one that went nowhere.
    static func distance(_ outing: Outing) -> String? {
        guard let metres = outing.metres, metres > 0 else { return nil }
        let km = metres / 1000
        return String(format: km < 10 ? "%.2f km" : km < 100 ? "%.1f km" : "%.0f km", km)
    }

    /// "5:32 /km", or "27.5 km/h" for one read by speed.
    static func rate(_ outing: Outing) -> String? {
        guard let pace = outing.pace, pace > 0, pace.isFinite else { return nil }
        return outing.paced ? ReadWords.figure(pace, .pace) : ReadWords.figure(3600 / pace, .speed)
    }

    /// The page about one, before anything is known about the others like it.
    static func sentence(_ outing: Outing) -> LineSentence {
        var runs: [LineSentence.Run] = []
        let one = noun(outing.sport), time = ReadWords.duration(outing.seconds)
        if let far = distance(outing) {
            runs = [.init("A "), .init("\(far) \(one)", .strong), .init(" in \(time)")]
        } else {
            runs = [.init(article(one)), .init(one, .strong), .init(" of \(time)")]
        }
        if let rate = rate(outing) { runs.append(.init(", at \(rate)")) }
        runs.append(.init("."))
        if let note = outing.note, !note.isEmpty { runs.append(.init(" \(note).", .good)) }
        return LineSentence(runs: runs)
    }

    private static func article(_ noun: String) -> String { "aeiou".contains(noun.prefix(1)) ? "An " : "A " }

    /// Under its name in a list: "Tue 22 Dec. 41:10 at 5:32 /km".
    static func detail(_ outing: Outing) -> String {
        let how = [distance(outing) == nil ? nil : ReadWords.duration(outing.seconds), rate(outing)].compactMap { $0 }.joined(separator: " at ")
        return [outing.day, how, outing.note ?? ""].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    /// At the right of its row: how far, or how long for one that went nowhere.
    static func figure(_ outing: Outing) -> String { distance(outing) ?? ReadWords.duration(outing.seconds) }

    /// Activities, when the site's year has not come: the last seven days.
    static func week(outings: Int, km: Double, minutes: Int) -> LineSentence {
        guard outings > 0 else { return LineSentence(runs: [.init("Nothing recorded in the last seven days.")]) }
        var runs: [LineSentence.Run] = [.init("\(count(outings, "outing")) this week", .strong)]
        if km > 0 { runs.append(.init(", \(ReadWords.figure(km, .km))")) }
        if minutes > 0 { runs.append(.init(" in \(ReadWords.figure(Double(minutes), .minutes))")) }
        return LineSentence(runs: runs + [.init(".")])
    }

    /// Under its places among the others like it: what they are, and what a load
    /// is where one of them is that.
    static func against(_ others: String, load: Bool) -> String {
        "\(others). The darker stretch is the middle half of them." + (load ? " Load is the minutes, counting for more the harder your heart was working." : "")
    }

    /// Neither the year nor the week is known: that is not a week with nothing in it.
    static let noYear = LineSentence(runs: [.init("The year didn\u{2019}t come.", .bad), .init(" Here are your outings without it.")])

    /// A month of them, added up.
    struct Tally: Equatable {
        var outings = 0
        var km = 0.0
        /// The furthest of them.
        var furthest: Outing? = nil
        /// What the phone caught by itself. It is in the list and in no total,
        /// here as on the Activities page.
        var caught = 0
    }

    static func tally(_ rows: [(outing: Outing, caught: Bool)]) -> Tally {
        let kept = rows.filter { !$0.caught }.map(\.outing)
        return Tally(outings: kept.count, km: kept.compactMap(\.metres).reduce(0, +) / 1000,
                     furthest: kept.filter { ($0.metres ?? 0) > 0 }.max { ($0.metres ?? 0) < ($1.metres ?? 0) }, caught: rows.count - kept.count)
    }

    /// Over the whole log: the month it opens on, once all of it is there.
    static func log(month: String, tally: Tally, whole: Bool, sport: String? = nil) -> LineSentence {
        guard whole, tally.outings > 0 else { return LineSentence(runs: [.init("Every \(sport.map(noun) ?? "outing"), newest first.")]) }
        let far = tally.km > 0 ? ", \(ReadWords.figure(tally.km, .km))" : ""
        var runs: [LineSentence.Run] = [.init(count(tally.outings, sport.map(noun) ?? "outing").uppercasedFirst, .strong), .init(" in \(month)\(far).")]
        if tally.outings > 1, let furthest = tally.furthest, let distance = distance(furthest) {
            runs += [.init(" The furthest was \(sport == nil ? "\(article(noun(furthest.sport)).lowercased())\(noun(furthest.sport)) of " : "")"), .init(distance, .strong), .init(".")]
        }
        return LineSentence(runs: runs)
    }

    /// "December 2026, 12 outings, 84.2 km, and 3 the phone caught by itself"
    static func heading(_ month: String, _ tally: Tally) -> String {
        let caught = tally.caught == 0 ? nil : "\(HomeBriefing.grouped(tally.caught)) the phone caught by itself"
        guard tally.outings > 0 else { return [month, caught].compactMap { $0 }.joined(separator: ", ") }
        return [month, count(tally.outings, "outing").lowercasedFirst, tally.km > 0 ? ReadWords.figure(tally.km, .km) : nil, caught.map { "and \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
    }

    /// "Longest run", from the site's "Longest Run". "5K" keeps its K.
    static func record(_ label: String) -> String {
        label.split(separator: " ").enumerated().map { index, word in
            index > 0 && word.dropFirst().allSatisfy(\.isLowercase) && word.count > 1 ? word.lowercased() : String(word)
        }.joined(separator: " ")
    }

    /// "Nine runs", "12 runs".
    static func count(_ n: Int, _ one: String) -> String {
        let words = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
        return "\(words.indices.contains(n) ? words[n] : HomeBriefing.grouped(n)) \(n == 1 ? one : one + "s")"
    }

    /// "The same effort is worth 24:10 over 5 km and 50:21 over 10 km."
    static func worth(_ worth: [OutingRead.Worth]) -> String? {
        guard !worth.isEmpty else { return nil }
        let each = worth.map { "\($0.figure) over \($0.title.first?.isNumber == true ? "" : "a ")\($0.title.lowercasedFirst)" }
        return "The same effort is worth \(listed(each))."
    }

    // MARK: - Segments

    /// All of them, when the site's own reading has not come.
    static func segments(quicker: Int, slower: Int, of total: Int) -> LineSentence {
        guard total > 0 else { return LineSentence(runs: [.init("No segments yet. They are found where your outings cover the same ground twice.")]) }
        guard quicker + slower > 0 else { return LineSentence(runs: [.init("None of your last \(HomeBriefing.grouped(total)) segments is moving either way.")]) }
        return LineSentence(runs: [.init("Of your last \(HomeBriefing.grouped(total)) segments, "),
                                   .init("\(HomeBriefing.grouped(quicker)) \(quicker == 1 ? "is" : "are") getting quicker", quicker > 0 ? .good : .plain),
                                   .init(" and "), .init("\(HomeBriefing.grouped(slower)) slower", .strong), .init(".")])
    }

    /// One of them.
    static func segment(goes: Int, best: Double?) -> LineSentence {
        guard goes > 0 else { return LineSentence(runs: [.init("Nothing timed on this one yet.")]) }
        let often = goes == 1 ? "Covered once" : "Covered \(HomeBriefing.grouped(goes)) times"
        guard let best else { return LineSentence(runs: [.init(often + ".", .strong)]) }
        return LineSentence(runs: [.init(often, .strong), .init(goes == 1 ? ", in " : ", with a best of "), .init(ReadWords.duration(best), .strong), .init(".")])
    }

    /// Under every go, where some were on the other bike: a motor's time and a
    /// rider's are not two goes at one thing.
    static func otherBike(_ n: Int) -> String? {
        n < 1 ? nil : n == 1 ? "One more was on the other bike, and is left out here." : "\(n) more were on the other bike, and are left out here."
    }

    /// Under a best that could go: "Your best is 2:52. PB 36 days ago, 7 goes",
    /// from the site's "pb 36d · 7 efforts".
    static func reach(_ detail: String?, best: Double?) -> String? {
        let parts = (detail ?? "").components(separatedBy: " · ").compactMap { part -> String? in
            let words = part.split(separator: " ")
            if words.count == 2, words[0] == "pb", words[1].hasSuffix("d"), let days = Int(words[1].dropLast()) {
                return days == 0 ? "set today" : days == 1 ? "set yesterday" : "set \(days) days ago"
            }
            if words.count == 2, let goes = Int(words[0]), words[1].hasPrefix("effort") { return goes == 1 ? "1 go" : "\(goes) goes" }
            return part.isEmpty ? nil : part
        }
        let own = best.map { "Your best is \(ReadWords.duration($0))" }
        let all = [own].compactMap { $0 } + parts
        return all.isEmpty ? nil : all.joined(separator: ", ").uppercasedFirst
    }

    /// The middle of each year's goes, quicker upwards.
    static func years(_ years: [SegmentRead.Year]) -> ReadColumns {
        ReadColumns(years.enumerated().map { index, year in
            .init(id: year.year, label: years.count > 6 ? "\u{2019}" + year.year.suffix(2) : year.year,
                  name: "\(year.year), \(year.efforts == 1 ? "one go" : "\(year.efforts) goes")", value: -year.middle, lit: index == years.count - 1,
                  said: "\(ReadWords.duration(year.middle)) in the middle and \(ReadWords.duration(year.best)) at best", short: ReadWords.duration(year.middle))
        }, format: .duration, fromZero: false)
    }

    static func listed(_ words: [String]) -> String {
        guard let last = words.last, words.count > 1 else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }

    /// "3 August 2026", from "2026-08-03".
    static func day(_ iso: String) -> String? {
        ReadWords.Day(iso).map { "\($0.day) \(ReadWords.months[$0.month - 1]) \($0.year)" }
    }
}

/// Where the time in an outing went, by how hard the heart was going.
enum OutingZones {
    struct Part: Equatable, Identifiable {
        let zone: Int
        let seconds: Double
        /// Round the ring, 0 to 1, with the gap after it taken off.
        let from: Double
        let to: Double

        var id: Int { zone }
        var name: String { OutingZones.name(zone) }
        /// How strongly it is drawn: easy is pale and all out is solid.
        var strength: Double { [0.16, 0.26, 0.42, 0.6, 0.8, 1][min(5, max(0, zone))] }
    }

    /// Which of them a press on the ring is for: `x` and `y` from its middle, as
    /// shares of its width. Well in from it or off it is for none. PURE.
    static func part(atX x: Double, y: Double, of parts: [Part]) -> Part? {
        let out = (x * x + y * y).squareRoot()
        guard out > 0.3, out < 0.62 else { return nil }
        // From the top, clockwise, as it's drawn.
        let turn = atan2(x, -y) / (2 * .pi), at = turn < 0 ? turn + 1 : turn
        // A press in a gap, or on a sliver's edge, is for whichever is nearer.
        func away(_ p: Part) -> Double {
            if at >= p.from, at <= p.to { return 0 }
            return [p.from, p.to].map { min(abs(at - $0), 1 - abs(at - $0)) }.min()!
        }
        return parts.min { away($0) < away($1) }
    }

    /// "43% of the time"
    static func share(_ part: Part, of parts: [Part]) -> String {
        let share = part.seconds / max(1, parts.reduce(0) { $0 + $1.seconds }) * 100
        return share < 1 ? "Under 1% of it" : "\(Int(share.rounded()))% of the time"
    }

    /// What puts it there, as shares of the most your heart does.
    static func band(_ zone: Int) -> String {
        switch zone {
        case ..<1: return "Under half your top heart rate"
        case 5...: return "Over 90% of your top heart rate"
        default: return "\(40 + zone * 10) to \(50 + zone * 10)% of your top heart rate"
        }
    }

    static func name(_ zone: Int) -> String {
        switch zone {
        case ..<1: return "Hardly up"
        case 1: return "Very easy"
        case 2: return "Easy"
        case 3: return "Steady"
        case 4: return "Hard"
        default: return "All out"
        }
    }

    /// Easiest first, round from the top. Nothing for an outing with no time in
    /// any of them. PURE.
    static func parts(_ zones: [(zone: Int, seconds: Double)], gap: Double = 0.012) -> [Part] {
        let known = zones.filter { $0.seconds > 0 }.sorted { $0.zone < $1.zone }
        let total = known.reduce(0) { $0 + $1.seconds }
        guard total > 0 else { return [] }
        // A sliver would be narrower than the gap beside it: it still shows.
        let least = 0.02, gaps = known.count > 1 ? gap * Double(known.count) : 0
        let shares = known.map { max(least, $0.seconds / total) }, all = shares.reduce(0, +)
        var at = 0.0
        return known.enumerated().map { index, zone in
            let wide = shares[index] / all * (1 - gaps), from = at
            at += wide + (known.count > 1 ? gap : 0)
            return Part(zone: zone.zone, seconds: zone.seconds, from: from, to: from + wide)
        }
    }

    /// "Mostly steady, with 8m hard or harder"
    static func words(_ parts: [Part]) -> String? {
        guard let most = parts.max(by: { $0.seconds < $1.seconds }) else { return nil }
        let hard = parts.filter { $0.zone >= 4 }.reduce(0) { $0 + $1.seconds }
        guard most.zone < 4, hard >= 60 else { return "Mostly \(most.name.lowercased())" }
        return "Mostly \(most.name.lowercased()), with \(ReadWords.figure(hard / 60, .minutes)) hard or harder"
    }
}

/// Who else was on it.
enum OutingCompany {
    struct Person: Decodable, Hashable {
        let name: String
        /// Of the outing, 0 to 1.
        let share: Double
    }

    /// "A group walk"
    static func title(_ sport: String) -> String { "A group \(OutingLine.noun(sport))" }

    /// "With Sam and Alex". Somebody who came for part of it is said apart.
    static func words(_ people: [Person]) -> String? {
        let all = people.filter { $0.share >= 0.8 }.map(\.name), part = people.filter { $0.share < 0.8 }.map(\.name)
        guard !people.isEmpty else { return nil }
        if all.isEmpty { return "With \(OutingLine.listed(part)) for part of it" }
        return "With \(OutingLine.listed(all))" + (part.isEmpty ? "" : ", and \(OutingLine.listed(part)) for part of it")
    }
}

/// An outing a kilometre at a time, quicker upwards.
enum OutingSplits {
    struct Split: Equatable {
        let metres: Double
        /// Seconds to the kilometre.
        let pace: Double?
        let climb: Double?
    }

    /// The last is usually part of a kilometre: it is drawn only when there is
    /// enough of it to have a pace. PURE.
    static func columns(_ splits: [Split], paced: Bool) -> ReadColumns {
        let shown = splits.enumerated().filter { $0.element.metres >= 400 && ($0.element.pace ?? 0) > 0 }
        let quickest = shown.filter { $0.element.metres >= 900 }.compactMap(\.element.pace).min()
        // As many numbers under it as there is room for.
        let every = max(1, Int((Double(splits.count) / 9).rounded(.up)))
        return ReadColumns(shown.map { index, split in
            let pace = split.pace ?? 0, whole = split.metres >= 900
            return .init(id: "\(index + 1)", label: whole && (index + 1) % every == 0 ? "\(index + 1)" : "",
                         name: whole ? "Kilometre \(index + 1)" : "The last \(Int(split.metres.rounded())) m",
                         value: paced ? -pace : 3600 / pace, lit: whole && split.pace == quickest,
                         said: paced ? ReadWords.duration(pace) : ReadWords.figure(3600 / pace, .speed))
        }, format: paced ? .duration : .speed, fromZero: false)
    }

    /// "Quickest was the 5th, at 5:12"
    static func words(_ columns: ReadColumns) -> String? {
        guard let best = columns.columns.first(where: \.lit), let number = Int(best.id), let said = best.said else { return nil }
        return "Quickest was the \(ordinal(number)), at \(said)"
    }

    static func ordinal(_ n: Int) -> String {
        let tens = n % 100, ones = n % 10
        return "\(n)" + ((11...13).contains(tens) ? "th" : ones == 1 ? "st" : ones == 2 ? "nd" : ones == 3 ? "rd" : "th")
    }
}
