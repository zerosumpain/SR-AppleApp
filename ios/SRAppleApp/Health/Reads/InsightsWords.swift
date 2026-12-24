import Foundation

// How Insights says what the site's hub sends. The figures and the sentences
// are the site's (`hub-digest.ts` there); its titles and counters are written
// for the web page, which sets them in capitals and mono, and would shout here.
// PURE, Foundation only, so the words have tests (`InsightsWordsTests`).
enum InsightsWords {
    // MARK: - Capitals

    /// What stays as it is written, whatever is around it.
    private static let kept: [String: String] = [
        "HRV": "HRV", "ACWR": "ACWR", "EWMA": "EWMA", "SRI": "SRI", "PB": "PB", "PBS": "PBs", "WHOOP": "WHOOP", "RHR": "RHR", "HR": "HR",
        "VO₂MAX": "VO₂max", "VO2MAX": "VO₂max", "SPO₂": "SpO₂", "SPO2": "SpO₂", "KM": "km", "BPM": "bpm", "SCS": "SCS", "I": "I",
    ]

    /// "FIXED LIGHTS-OUT WINDOW" as somebody would write it. Anything with a
    /// small letter in it was written on purpose and is left alone.
    static func eased(_ text: String) -> String {
        let plain = text.replacingOccurrences(of: " · ", with: ", ")
        guard text == text.uppercased(), text.contains(where: \.isLetter) else { return plain }
        var starts = true
        return plain.split(separator: " ", omittingEmptySubsequences: false).map { word -> String in
            let core = word.trimmingCharacters(in: .punctuationCharacters)
            var out: String
            if let known = kept[core] {
                out = word.replacingOccurrences(of: core, with: known)
            } else {
                out = word.lowercased()
                if starts { out = out.uppercasedFirst }
            }
            starts = word.hasSuffix(".") || (starts && core.isEmpty)
            return out
        }.joined(separator: " ")
    }

    // MARK: - Moves

    struct Leverage: Equatable {
        /// 4 of 5: how much it would move for what it costs.
        let bars: Int
        let of: Int
        /// "Moves 2 instruments", "After moves 1 and 2".
        let detail: String

        var figure: String { "\(bars)/\(of)" }
        var spoken: String { "Leverage \(bars) of \(of). \(detail)" }
    }

    /// From "4/5 · 2 INSTRUMENTS"; nil for a shape this does not know.
    static func leverage(_ raw: String) -> Leverage? {
        let parts = raw.components(separatedBy: " · ")
        let bars = parts[0].split(separator: "/").compactMap { Int($0) }
        guard bars.count == 2, bars[1] > 0, (0...bars[1]).contains(bars[0]) else { return nil }
        let label = parts.dropFirst().joined(separator: ", ")
        let detail: String
        if let gated = after(label, "GATED ON ", each: { Int($0).map(String.init) }) {
            detail = "After move\(gated.count == 1 ? "" : "s") \(list(gated))"
        } else if let count = label.split(separator: " ").first.flatMap({ Int($0) }), label.uppercased().contains("INSTRUMENT") {
            detail = "Moves \(count == 1 ? "one instrument" : "\(count) instruments")"
        } else {
            detail = eased(label)
        }
        return Leverage(bars: bars[0], of: bars[1], detail: detail)
    }

    // MARK: - Experiments

    struct Counter: Equatable {
        /// "Day 21 of 21", "After the first two".
        let words: String
        /// How far through, 0 to 1; nil for one that has not begun.
        let share: Double?
    }

    /// From "DAY 21 OF 21", "WEEK 2 OF 6" or "GATED ON E1+E2".
    static func counter(_ raw: String?) -> Counter? {
        guard let raw, !raw.isEmpty else { return nil }
        if let gated = after(raw, "GATED ON ", each: { Int($0.drop { !$0.isNumber }).map(String.init) }) {
            return Counter(words: "After experiment\(gated.count == 1 ? "" : "s") \(list(gated))", share: nil)
        }
        let words = raw.split(separator: " ")
        guard words.count == 4, words[2].uppercased() == "OF", let at = Double(words[1]), let of = Double(words[3]), of > 0 else {
            return Counter(words: eased(raw), share: nil)
        }
        return Counter(words: "\(words[0].lowercased().uppercasedFirst) \(words[1]) of \(words[3])", share: min(1, max(0, at / of)))
    }

    // MARK: - Tripwires

    /// "< −30 min/night" is where it goes: "Trips below −30 min a night".
    static func trigger(_ raw: String) -> String {
        var text = raw
            .replacingOccurrences(of: "/night", with: " a night")
            .replacingOccurrences(of: "/mo", with: " a month")
            .replacingOccurrences(of: " & ", with: " and ")
            .replacingOccurrences(of: " + ", with: " and ")
        text = text.replacingOccurrences(of: "< ", with: "below ").replacingOccurrences(of: "> ", with: "over ")
        // "gap < 3%" reads as the gap being under it.
        text = text.replacingOccurrences(of: "gap below", with: "with a gap under")
        // "+4 bpm, 3 days" is how far over and for how long.
        if text.hasPrefix("+") { text = "\(text.dropFirst())".replacingOccurrences(of: ", ", with: " over for ") }
        else if text.hasPrefix("below "), text.hasSuffix(" days") { text = "after \(text.dropFirst("below ".count)) below" }
        else if text.hasSuffix(" in a row") || text.hasSuffix(" apart") || text.hasPrefix("temperature") { text = "on \(text)" }
        return "Trips \(text)"
    }

    /// The page about what a tripwire watches.
    enum Watches: Equatable { case measure(String), activities, segments }

    static func watches(_ key: String) -> Watches? {
        switch key {
        case "sleep-balance": return .measure("sleep")
        case "illness-watch", "device-agreement": return .measure("sleep")
        case "hrv-crossing": return .measure("hrv")
        case "resting-hr": return .measure("rhr")
        case "recovery-reds": return .measure("recovery")
        case "strain-balance": return .measure("strain")
        case "vo2-slope": return .measure("vo2max")
        case "weekly-volume", "acwr": return .activities
        case "segment-pb": return .segments
        default: return nil
        }
    }

    /// The one that is good news when it goes.
    static func welcome(_ key: String) -> Bool { key == "segment-pb" }

    /// What readiness is made of, and the page about each.
    static func factor(_ key: String) -> String? {
        switch key {
        case "recovery": return "recovery"
        case "hrvTrend": return "hrv"
        case "sleepQuality": return "sleep"
        case "loadBalance": return "strain"
        default: return nil
        }
    }

    // MARK: - Instruments

    /// The page about what an instrument is read from.
    static func reads(_ key: String) -> Watches? {
        switch key {
        case "acwr", "monotony": return .measure("strain")
        case "polarised", "efficiency": return .activities
        case "sri", "circadian", "balance": return .measure("sleep")
        case "autonomic": return .measure("hrv")
        default: return nil
        }
    }

    /// "0.57 · undertraining" is the figure again and the word for it: only the
    /// word, "Undertraining".
    static func verdict(_ reading: String) -> String? {
        let parts = reading.components(separatedBy: " · ")
        guard parts.count > 1 else { return nil }
        return parts.dropFirst().joined(separator: ", ").uppercasedFirst
    }

    /// "−43 min", "88%", "+1.0 h": a figure with as much of its unit as it needs.
    static func figure(_ display: String, _ unit: String?) -> String {
        guard let unit, !unit.isEmpty, display != "—" else { return display }
        if unit.hasPrefix("%") { return display + "%" }
        return "\(display) \(unit.split(separator: "/").first.map(String.init) ?? unit)"
    }

    /// "Undertraining, over 28 days. Acute load against chronic …"; or what it
    /// is waiting for.
    static func instrument(_ reading: String, _ raw: String, _ meaning: String) -> String {
        let over = window(raw), first: String
        if reading.hasPrefix("Needs ") { first = "Needs \(over)." }
        else if let said = verdict(reading) { first = "\(said), over \(over)." }
        else { first = "Over \(over)." }
        return SleepWords.spaced(meaning.isEmpty ? first : "\(first) \(meaning)")
    }

    /// "ACWR · EWMA" is the ratio and how it is worked out: only the name.
    static func name(_ label: String) -> String { label.components(separatedBy: " · ").first ?? label }

    /// "28d" and "7 nights", as somebody would say them.
    static func window(_ raw: String) -> String {
        guard raw.hasSuffix("d"), let days = Int(raw.dropLast()) else { return raw }
        return "\(days) days"
    }

    // MARK: - The page's sentence

    /// What goes with what, in the site's words, or how today reads where that
    /// did not come; and then what has crossed its line, in red.
    static func lead(_ read: [ReadRun], lede: String?, tripped: Int) -> LineSentence {
        var runs = LineSentence(read).runs
        if runs.isEmpty { runs = [.init(lede.flatMap { $0.isEmpty ? nil : $0 } ?? "How your body has been, and what goes with what.")] }
        if tripped > 0 { runs += [.init(" "), .init(tripped == 1 ? "One tripwire has tripped." : "\(number(tripped)) tripwires have tripped.", .bad)] }
        return LineSentence(runs: runs)
    }

    /// "Two", "Three", up to nine; "12" past it.
    static func number(_ n: Int) -> String {
        let words = ["None", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }

    /// "Three of the eight are worth watching. Two are where they should be."
    static func instruments(watch: Int, good: Int, of total: Int) -> LineSentence {
        guard total > 0 else { return LineSentence(runs: [.init("No instruments yet. They need a few weeks of days.")]) }
        if watch == 0 {
            return LineSentence(runs: [.init("Nothing is worth watching", .good), .init(good == total ? ". All \(number(total).lowercased()) are where they should be."
                                                                                       : ", of the \(number(total).lowercased()) instruments.")])
        }
        var runs: [LineSentence.Run] = [.init("\(number(watch)) of \(number(total).lowercased())", .strong), .init(watch == 1 ? " is worth watching." : " are worth watching.")]
        if good > 0 { runs.append(.init(" \(number(good)) \(good == 1 ? "is" : "are") where \(good == 1 ? "it" : "they") should be.")) }
        return LineSentence(runs: runs)
    }

    /// "Two have tripped and three are close." One with nothing to read is not
    /// one that is clear, and is not counted as one.
    static func tripwires(tripped: Int, close: Int, clear: Int, unread: Int) -> LineSentence {
        let total = tripped + close + clear + unread
        guard total > 0 else { return LineSentence(runs: [.init("No tripwires yet.")]) }
        guard unread < total else { return LineSentence(runs: [.init("None of the \(number(total).lowercased()) has a reading yet.")]) }
        let near = close == 1 ? "one is close" : "\(number(close).lowercased()) are close"
        let rest: [LineSentence.Run] = unread == 0 ? [] : [.init(" \(blind(unread)).")]
        switch (tripped, close) {
        case (0, 0) where unread == 0: return LineSentence(runs: [.init("All \(total) are clear.", .good), .init(" Nothing has crossed its line.")])
        case (0, 0): return LineSentence(runs: [.init("Nothing has crossed its line.", .good)] + rest)
        case (0, _): return LineSentence(runs: [.init("Nothing has tripped, and "), .init(near, .strong), .init(".")] + rest)
        default:
            return LineSentence(runs: [.init("\(number(tripped)) \(tripped == 1 ? "has" : "have") tripped", .bad)]
                                + (close > 0 ? [.init(" and "), .init(near, .strong), .init(".")] : [.init(".")]) + rest)
        }
    }

    /// "Two have no reading yet"
    private static func blind(_ n: Int) -> String { "\(number(n)) \(n == 1 ? "has" : "have") no reading yet" }

    /// The way in to all of them, under the ones on the page already.
    static func wires(live: Int, clear: Int, unread: Int) -> (title: String, detail: String) {
        let rest = unread == 0 ? nil : blind(unread)
        if clear == 0 { return ("Every tripwire", rest ?? "Every line, and where each stands") }
        if live > 0 { return ("\(clear) more \(clear == 1 ? "is" : "are") clear", rest ?? "Every line, and where each stands") }
        return ("\(rest == nil ? "All " : "")\(clear) tripwire\(clear == 1 ? " is" : "s are") clear", rest ?? "Nothing has crossed its line")
    }

    /// "Fixed lights-out window comes first. It would buy you the most …"
    static func moves(_ first: String?) -> LineSentence {
        guard let first else { return LineSentence(runs: [.init("Nothing to change yet.")]) }
        return LineSentence(runs: [.init(eased(first), .strong), .init(" comes first. It would buy you the most for what it costs.")])
    }

    /// "One is running, day 21 of 21. Two are waiting for it."
    static func experiments(live: String?, queued: Int) -> LineSentence {
        let waiting = queued == 0 ? "" : " \(number(queued)) \(queued == 1 ? "is" : "are") waiting."
        guard let live else { return LineSentence(runs: [.init("Nothing is running."), .init(waiting)]) }
        return LineSentence(runs: [.init("One is running", .strong), .init(live.isEmpty ? "." : ", \(live.lowercasedFirst)."), .init(waiting)])
    }

    // MARK: - The web

    /// "Sleep: 27m more than your normal …" without its "Sleep: ", for a row
    /// whose title has said it.
    static func detail(_ edge: String) -> String {
        guard let colon = edge.range(of: ": ") else { return edge }
        return String(edge[colon.upperBound...]).uppercasedFirst
    }

    /// The links to show under the web: the strongest few until something is
    /// picked, and that one's own then. The site sends them strongest first.
    static func shown(_ links: [MeasuresRead.Edge], picked: String?, few: Int = 5) -> [MeasuresRead.Edge] {
        guard let picked else { return Array(links.prefix(few)) }
        return links.filter { $0.from == picked || $0.to == picked }
    }

    /// "Bedtime and sleep".
    static func title(_ edge: MeasuresRead.Edge, _ nodes: [MeasuresRead.Node]) -> String {
        func name(_ key: String) -> String { nodes.first { $0.key == key }?.label ?? key }
        return "\(name(edge.from)) and \(name(edge.to).lowercasedFirst)"
    }

    /// "What goes with sleep", or an invitation to pick one.
    static func heading(_ picked: MeasuresRead.Node?, of total: Int) -> String {
        guard let picked else { return total > 5 ? "The five strongest. Touch one above for its own" : "What goes with what" }
        return "What goes with \(picked.label.lowercasedFirst)"
    }

    /// What a node says when it is read aloud: how many it goes with, and which.
    static func spoken(_ node: MeasuresRead.Node, _ links: [MeasuresRead.Edge], _ nodes: [MeasuresRead.Node]) -> String {
        let others = shown(links, picked: node.key).map { edge -> String in
            let key = edge.from == node.key ? edge.to : edge.from
            let name = nodes.first { $0.key == key }?.label ?? key
            return edge.rises ? name : "\(name), the other way"
        }
        return others.isEmpty ? "Goes with nothing yet" : "Goes with \(list(others, "; "))"
    }

    // MARK: - The parts

    /// "1 and 2", "1, 2 and 3".
    static func list(_ words: [String], _ between: String = ", ") -> String {
        words.count < 3 ? words.joined(separator: between == ", " ? " and " : between)
            : words.dropLast().joined(separator: between) + (between == ", " ? " and " : between) + words[words.count - 1]
    }

    private static func after(_ text: String, _ prefix: String, each: (Substring) -> String?) -> [String]? {
        guard text.uppercased().hasPrefix(prefix) else { return nil }
        let parts = text.dropFirst(prefix.count).split(separator: "+").compactMap(each)
        return parts.isEmpty ? nil : parts
    }
}
