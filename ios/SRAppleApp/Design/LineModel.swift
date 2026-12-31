import Foundation

// The app's one shape, in plain values (John, 2026-12-22, of Home's line: "I
// want the same design system approach to flow through"): a page opens on a
// sentence, and one line runs down through its stops.
//
// What each page says is decided in its own pure file (`HomeLine`, `HomeBody`,
// `ChatLine`, `HealthLine`, `FamilyLine`, `GamesLine`, `MoreLine`);
// `SRLine.swift` draws all of them the same way. This is what the two share.
// Foundation only, so the Linux harness runs its tests (`scripts/home-check.sh`).

/// The top of a page, in words: "Good afternoon, Alex. You're primed at 72
/// after 7h 24m asleep, with 8,412 steps so far."
struct LineSentence: Equatable {
    enum Weight: Equatable { case plain, strong, good, bad }

    struct Run: Equatable {
        let text: String
        let weight: Weight

        init(_ text: String, _ weight: Weight = .plain) {
            self.text = text
            self.weight = weight
        }
    }

    let runs: [Run]
    var spoken: String { runs.map(\.text).joined() }

    /// Words written elsewhere, as a page's sentence. The first thing they say
    /// is the one to catch: up to the first pause, if that is a clause and not
    /// a word or the whole of it. PURE.
    static func opened(_ words: String) -> LineSentence {
        let pauses = [", ", "; ", ". ", ": "].compactMap { words.range(of: $0)?.lowerBound }
        guard let cut = pauses.min(), words.distance(from: words.startIndex, to: cut) >= 18 else {
            return LineSentence(runs: [.init(words, .strong)])
        }
        return LineSentence(runs: [.init(String(words[..<cut]), .strong), .init(String(words[cut...]))])
    }
}

extension String {
    /// The same words, with a figure never parted from its unit at the end of a
    /// line: "28.6 km/h" was ending one on "28.6", and "km/h" on its slash. Nor
    /// are hours from their minutes, or a day from its month. Only for drawing:
    /// what is spoken, tested or looked for stays as written.
    /// PURE.
    var heldTogether: String {
        guard contains(where: \.isNumber) else { return self }
        let words = split(separator: " ", omittingEmptySubsequences: false)
        var out = ""
        for (index, word) in words.enumerated() {
            let unit = word.trimmingCharacters(in: .punctuationCharacters.subtracting(CharacterSet(charactersIn: "/")))
            let held = index > 0 && Self.oneThing(words[index - 1], unit)
            if index > 0 { out += held ? "\u{00A0}" : " " }
            // A slash is somewhere to break a line, unless it is told not to be.
            out += held ? word.replacingOccurrences(of: "/", with: "\u{2060}/\u{2060}") : String(word)
        }
        return out
    }

    private static let units: Set<String> = ["km", "m", "km/h", "/km", "/min", "bpm", "ms", "kcal", "kg", "breaths/min"]
    private static let months: Set<String> = Set(["January", "February", "March", "April", "May", "June", "July", "August", "September",
                                                  "October", "November", "December"].flatMap { [$0, String($0.prefix(3))] })

    /// "28.6" and "km/h"; "7h" and "30m"; "28" and "September".
    private static func oneThing(_ before: Substring, _ word: String) -> Bool {
        if units.contains(word) { return before.last?.isNumber == true }
        if months.contains(word) { return before.count <= 2 && before.allSatisfy(\.isNumber) }
        guard word.last == "m", word.count > 1, word.dropLast().allSatisfy(\.isNumber) else { return false }
        return before.last == "h" && before.dropLast().last?.isNumber == true
    }
}

/// The tiny picture beside a stop's figure.
enum LineTrend: Equatable {
    /// A reading a day, oldest first: a line, with a dot on the last.
    case days([Double])
    /// A total a day, oldest first: bars, the last one lit.
    case bars([Double])
    /// How far to each goal, 1 being there: one short track each.
    case goals([Double])

    /// Whether there is a picture to draw at all: one day is not a trend, and
    /// a week of nothing is an empty box.
    var drawable: Bool {
        switch self {
        case .days(let values): return values.count > 1
        case .bars(let values): return values.count > 1 && values.contains { $0 > 0 }
        case .goals(let values): return !values.isEmpty
        }
    }

    /// Where each day of a line goes, inside `size`, clear of its edges by
    /// `inset` so the dot on the last is not cut. A flat run sits in the
    /// middle rather than dividing by its own span. PURE.
    static func points(_ values: [Double], in size: CGSize, inset: CGFloat) -> [CGPoint] {
        guard values.count > 1, let low = values.min(), let high = values.max() else { return [] }
        let wide = max(0, size.width - inset * 2), tall = max(0, size.height - inset * 2)
        return values.enumerated().map { index, value in
            let up = high > low ? CGFloat((value - low) / (high - low)) : 0.5
            return CGPoint(x: inset + wide * CGFloat(index) / CGFloat(values.count - 1), y: inset + tall * (1 - up))
        }
    }

    /// The bars, inside `size`, from zero: a day with nothing on it is a stub,
    /// so seven days always read as seven. PURE.
    static func bars(_ values: [Double], in size: CGSize, gap: CGFloat = 2.5, stub: CGFloat = 2) -> [CGRect] {
        guard !values.isEmpty else { return [] }
        let top = max(values.max() ?? 0, 0)
        let wide = max(1, (size.width - gap * CGFloat(values.count - 1)) / CGFloat(values.count))
        return values.enumerated().map { index, value in
            let tall = top > 0 ? max(stub, size.height * CGFloat(max(0, value) / top)) : stub
            return CGRect(x: CGFloat(index) * (wide + gap), y: size.height - tall, width: wide, height: tall)
        }
    }
}

/// One row's own length of the line, for a page whose rows come and go as it
/// scrolls (a list, a transcript). Home measures where every mark landed and
/// draws one path; a row that is not there yet has nowhere to have landed, so
/// here each draws its own part and they meet edge to edge.
struct LineSpan: Equatable {
    enum Length: Equatable { case none, solid, dotted }

    /// From the row's top to its mark.
    var above: Length = .solid
    /// From its mark to the row's foot.
    var below: Length = .solid
    /// Its place among the rows, so the colour runs down all of them.
    var index = 0
    var count = 1

    /// A run of rows, top to bottom: the first starts at its own mark, the
    /// last ends at its, and a row that is `later` is reached dotted. PURE.
    static func run(later: [Bool]) -> [LineSpan] {
        later.indices.map { i in
            LineSpan(above: i == 0 ? .none : later[i] ? .dotted : .solid,
                     below: i == later.count - 1 ? .none : later[i + 1] ? .dotted : .solid,
                     index: i, count: later.count)
        }
    }
}

/// A page's line, cut into lengths to be drawn. One drawing the height of a
/// long page is more than a phone will hold, and nearly all of it is empty:
/// once it is over at the edge, the line is a strip.
enum LineCut {
    /// The curve from where it starts to the first stop, then the strip down
    /// the rest of them, no length over `tall`. Each laps the one above by a
    /// point, so there is no hairline between two. PURE.
    static func pieces(from start: CGPoint?, stops: [CGPoint], margin: CGFloat = 8, tall: CGFloat = 1_200) -> [CGRect] {
        guard let first = stops.first, let last = stops.last else { return [] }
        let left = ((stops.map(\.x).min() ?? first.x) - margin).rounded(.down)
        let right = ((stops.map(\.x).max() ?? first.x) + margin).rounded(.up)
        let foot = (max(last.y, first.y) + margin).rounded(.up)
        var pieces: [CGRect] = []
        var y = (first.y - margin).rounded(.down)
        if let start {
            let top = (min(start.y, first.y) - margin).rounded(.down), turn = max(top + 1, first.y.rounded(.down))
            let a = min(left, (start.x - margin).rounded(.down)), b = max(right, (start.x + margin).rounded(.up))
            pieces.append(CGRect(x: a, y: top, width: b - a, height: turn - top))
            y = turn
        }
        while y < foot {
            let next = min(foot, y + tall), lap: CGFloat = pieces.isEmpty ? 0 : 1
            pieces.append(CGRect(x: left, y: y - lap, width: right - left, height: next - y + lap))
            y = next
        }
        return pieces
    }
}
