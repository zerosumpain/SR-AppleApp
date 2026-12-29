import Foundation

// The news desk as one line (John, 2026-12-28: "take an interpretation of the
// Apple app design theme and apply it to the news desk in a way that makes
// sense"): what is going on as the sentence, what to look at first as the first
// stops, then the headlines, what is being said, and a picture of what is moving.
//
// The site writes the words and works out the figures (SR-Main `$lib/news`).
// This decides how they are said and set on a phone. Foundation only and pure,
// so every rule is a unit test the Linux harness runs (`scripts/home-check.sh`).
enum NewsLine {
    // MARK: The sentence

    /// The summary, or what can be said without one. PURE.
    static func sentence(_ brief: NewsBrief?, stories: Int, new: Int, trouble: String? = nil) -> LineSentence {
        if let lede = brief?.lede, !lede.isEmpty { return opened(lede) }
        if let trouble { return LineSentence(runs: [.init("The news didn\u{2019}t come.", .bad), .init(" \(trouble)")]) }
        guard stories > 0 else { return LineSentence(runs: [.init("Nothing on the wires"), .init(" just now.")]) }
        var runs: [LineSentence.Run] = [.init("\(stories) \(stories == 1 ? "story" : "stories")", .strong), .init(" on the wires")]
        if new > 0 { runs += [.init(", "), .init("\(new) new", .strong), .init(" since you last looked")] }
        return LineSentence(runs: runs + [.init(".")])
    }

    /// The first thing it says is the one to catch: up to its first pause, if
    /// that is a clause and not a word or the whole of it. PURE.
    static func opened(_ lede: String) -> LineSentence {
        let pauses = [", ", "; ", ". ", ": "].compactMap { lede.range(of: $0)?.lowerBound }
        guard let cut = pauses.min(), lede.distance(from: lede.startIndex, to: cut) >= 18 else { return LineSentence(runs: [.init(lede, .strong)]) }
        return LineSentence(runs: [.init(String(lede[..<cut]), .strong), .init(String(lede[cut...]))])
    }

    /// "Written at 17:15". PURE.
    static func written(_ brief: NewsBrief?, zone: TimeZone = .current) -> String? {
        guard let at = brief?.at.flatMap(isoDate) else { return nil }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_GB_POSIX")
        clock.timeZone = zone
        clock.dateFormat = "HH:mm"
        return "Written at \(clock.string(from: at))"
    }

    // MARK: The stops

    struct Stop: Equatable, Identifiable {
        let story: NewsStory
        let title: String
        let detail: String
        var figure: String? = nil
        var line: [Double] = []
        var id: String { story.key }
    }

    /// The stories to open first, each with why. PURE.
    static func firsts(_ brief: NewsBrief?) -> [Stop] {
        let by = named(brief)
        return (brief?.first ?? []).compactMap { first in
            by[first.key].map { Stop(story: $0, title: $0.title, detail: "\(first.why) \($0.sourceLabel).") }
        }
    }

    /// The headlines, with how each is moving. PURE.
    static func headlines(_ brief: NewsBrief?) -> [Stop] {
        let by = named(brief)
        return (brief?.headlines ?? []).compactMap { headline in
            guard let story = by[headline.key] else { return nil }
            let words = [story.sourceLabel, trendSaid(story.pulse)].compactMap { $0 }.joined(separator: ", ")
            return Stop(story: story, title: headline.line, detail: words, figure: perHour(story.pulse), line: story.pulse?.line ?? [])
        }
    }

    struct Talk: Equatable, Identifiable {
        let story: NewsStory
        let mood: String
        let icon: String
        let says: String
        let read: String
        var id: String { story.key }
        /// The story, then how much was read. A headline that asks keeps its own mark.
        var about: String { "\(story.title)\(story.title.last.map { "?!.".contains($0) } == true ? "" : ".") \(read)." }
    }

    /// What is being said, a stop for each thread that was read. PURE.
    static func talk(_ brief: NewsBrief?) -> [Talk] {
        let by = named(brief)
        return (brief?.threads ?? []).compactMap { thread in
            guard let story = by[thread.key], let mood = moods[thread.mood] else { return nil }
            return Talk(story: story, mood: mood.words, icon: mood.icon, says: thread.says, read: "Top \(thread.read) of \(thread.of) comments read")
        }
    }

    private static let moods: [String: (words: String, icon: String)] = [
        "agree": ("Mostly with it", "hand.thumbsup.fill"),
        "split": ("Arguing", "arrow.left.arrow.right"),
        "against": ("Mostly against", "hand.thumbsdown.fill"),
        "aside": ("On something else", "arrow.turn.up.right"),
    ]

    private static func named(_ brief: NewsBrief?) -> [String: NewsStory] {
        Dictionary((brief?.stories ?? []).map { ($0.key, $0.story) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: Figures in words

    /// "+42/h". Nil for a source that counts nothing, and for one gaining nothing. PURE.
    static func perHour(_ pulse: NewsPulse?) -> String? {
        guard let rate = pulse?.perHour?.rounded(), rate >= 1 else { return nil }
        return "+\(Int(rate))/h"
    }

    /// PURE.
    static func trendSaid(_ pulse: NewsPulse?) -> String? {
        switch pulse?.trend {
        case "rising": return "speeding up"
        case "cooling": return "slowing down"
        default: return nil
        }
    }

    /// A row's three bars, 0 to 1 each; nil is not counted, and has no bar. PURE.
    struct Meters: Equatable {
        var popular: Double?
        var speed: Double?
        var you: Double?
        var isEmpty: Bool { popular == nil && speed == nil && you == nil }

        /// How VoiceOver has them.
        var spoken: String {
            [said("Popularity", popular), said("speed", speed), said("about you", you)].compactMap { $0 }.joined(separator: ", ")
        }
        private func said(_ name: String, _ share: Double?) -> String? { share.map { "\(name) \(Int(($0 * 100).rounded())) of 100" } }
    }

    /// "Hacker News, 2h, 412 points, 138 comments". PURE.
    static func provenance(_ story: NewsStory, ago: String) -> String {
        func count(_ n: Int, _ one: String) -> String? { n > 0 ? "\(n) \(one)\(n == 1 ? "" : "s")" : nil }
        return [story.sourceLabel, ago.isEmpty ? nil : ago, count(story.score, "point"), count(story.commentCount, "comment")]
            .compactMap { $0 }.joined(separator: ", ")
    }

    static func meters(_ story: NewsStory) -> Meters {
        // Next to nothing is nothing: a stub of a bar on every row says no more than none.
        Meters(popular: story.pulse?.popularity, speed: story.pulse?.velocity, you: story.relevance.flatMap { $0 >= 0.1 ? $0 : nil })
    }

    // MARK: What is moving

    /// From here a story is lit. As the site has it (SR-Main `$lib/news/field`).
    static let lit = 0.5
    /// A phone has room for fewer than the web page.
    static let dots = 36

    struct Dot: Equatable, Identifiable {
        let story: NewsStory
        /// 0 to 1, left to right and bottom to top.
        var x: Double
        var y: Double
        let lit: Bool
        /// Its place in "Look here first", from 1.
        let place: Int?
        var id: String { story.key }
    }

    /// Every story with somewhere to go: up for popular, right for quick. The
    /// numbered and the lit keep their places, and the rest go round them.
    /// `gap`: the least room between two, as a share of the width and height. PURE.
    static func field(_ stories: [NewsStory], brief: NewsBrief?, gap: (x: Double, y: Double)) -> [Dot] {
        let first = (brief?.first ?? []).map(\.key)
        var seen = Set<String>()
        let all = (stories + (brief?.stories ?? []).map(\.story)).filter { seen.insert($0.key).inserted && $0.pulse?.popularity != nil }
        let dots = all.map { story in
            Dot(story: story, x: story.pulse?.velocity ?? 0, y: story.pulse?.popularity ?? 0, lit: (story.relevance ?? 0) >= lit,
                place: first.firstIndex(of: story.key).map { $0 + 1 })
        }
        func weight(_ dot: Dot) -> Double { (dot.place != nil ? 9 : 0) + (dot.lit ? 3 + (dot.story.relevance ?? 0) : 0) + dot.x + dot.y }
        let ranked = dots.sorted { weight($0) == weight($1) ? $0.id < $1.id : weight($0) > weight($1) }.prefix(Self.dots)
        return ranked.reduce(into: []) { set, dot in set.append(apart(dot, from: set, gap: gap)) }
    }

    /// The nearest free spot to where it belongs, a ring further out at a time.
    private static func apart(_ dot: Dot, from set: [Dot], gap: (x: Double, y: Double)) -> Dot {
        func free(_ x: Double, _ y: Double) -> Bool {
            set.allSatisfy { other in
                let dx = (other.x - x) / gap.x, dy = (other.y - y) / gap.y
                return dx * dx + dy * dy >= 1
            }
        }
        if free(dot.x, dot.y) { return dot }
        for ring in 1...24 {
            let turns = 8 + ring * 6, far = 0.5 + Double(ring) * 0.5
            for turn in 0..<turns {
                let angle = Double(turn) / Double(turns) * 2 * Double.pi
                let x = min(1, max(0, dot.x + cos(angle) * gap.x * far)), y = min(1, max(0, dot.y + sin(angle) * gap.y * far))
                if free(x, y) {
                    var moved = dot
                    moved.x = x
                    moved.y = y
                    return moved
                }
            }
        }
        return dot
    }

    // MARK: Topics

    /// PURE.
    static func markSaid(_ vote: Int) -> String {
        vote == 1 ? "More like this, from the next look." : vote == -1 ? "Less like this, from the next look." : "Mark taken off."
    }

    /// The end of the picture, and the way to change what is on it. PURE.
    static func topicsSaid(_ leftOut: [NewsLeftOut]?) -> String {
        guard let out = leftOut, !out.isEmpty else { return "Follow a topic, or leave one out" }
        let hidden = out.reduce(0) { $0 + $1.stories }
        return "\(hidden) \(hidden == 1 ? "story" : "stories") left out for \(out.map(\.word).joined(separator: ", "))"
    }
}
