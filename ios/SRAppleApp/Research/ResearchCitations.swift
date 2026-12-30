import Foundation

// An answer is Markdown with [n] after what each page says. This cuts it into
// blocks a phone can draw one `Text` each, and turns each citation into a link
// (`sr-cite://n`) the screen catches. The same reading of a citation as the site
// (SR-Main `$lib/research/marks`): `[3]` or `[7, 14]`, never inside code, never
// a range from 0, and one written hard against a word only when the run holds
// that page. Foundation only.

struct ResearchBlock: Equatable, Identifiable {
    enum Kind: Equatable {
        case heading, paragraph, code
        /// The mark in front: "•" or "3.".
        case item(String)
    }
    let id: Int
    let kind: Kind
    let text: String
}

enum ResearchCitations {
    static let scheme = "sr-cite"

    /// The source a tapped link names, or nil for any other link.
    static func number(from url: URL) -> Int? {
        url.scheme == scheme ? url.host.flatMap { Int($0) } : nil
    }

    /// Which links may leave the app from words the site wrote or quoted: web
    /// pages only, so no text can open one of the app's own `sr://` places.
    static func mayLeave(_ url: URL) -> Bool { url.scheme == "https" || url.scheme == "http" }

    // MARK: - Marks

    /// A stretch of one line: words, or a citation.
    enum Piece: Equatable {
        case words(String)
        case cite([Int], written: String)
    }

    /// `known`: the numbers the run holds a page for.
    static func pieces(_ line: String, known: Set<Int>) -> [Piece] {
        let chars = Array(line)
        var out: [Piece] = []
        var words = ""
        var i = 0
        var inCode = false
        /// Where an index such as `rows[1][2]` got to, so its next part is one too.
        var indexEnd = -1
        func flush() {
            if !words.isEmpty { out.append(.words(words)); words = "" }
        }
        while i < chars.count {
            let c = chars[i]
            if c == "`" { inCode.toggle() }
            guard c == "[", !inCode, let close = chars[(i + 1)...].firstIndex(of: "]"),
                  let numbers = list(String(chars[(i + 1)..<close])),
                  !(close + 1 < chars.count && chars[close + 1] == "(") else {
                words.append(c)
                i += 1
                continue
            }
            let joined = i > 0 && (chars[i - 1].isLetter || chars[i - 1].isNumber || chars[i - 1] == "_" || indexEnd == i)
            let held = numbers.filter { known.contains($0) }
            if held.isEmpty || (joined && held.count != numbers.count) {
                words += String(chars[i...close])
                if joined { indexEnd = close + 1 }
            } else {
                flush()
                out.append(.cite(numbers, written: String(chars[i...close])))
            }
            i = close + 1
        }
        flush()
        return out
    }

    private static func list(_ inner: String) -> [Int]? {
        let parts = inner.split(omittingEmptySubsequences: false) { $0 == "," || $0 == ";" }.map { $0.trimmingCharacters(in: .whitespaces) }
        var out: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 4, part.first != "0", part.allSatisfy(\.isNumber), let n = Int(part) else { return nil }
            if !out.contains(n) { out.append(n) }
        }
        return out.isEmpty ? nil : out
    }

    /// The line with each citation as a link: "[1]" becomes `[\[1\]](sr-cite://1)`.
    /// A page the run does not hold stays as written.
    static func linked(_ line: String, known: Set<Int>) -> String {
        pieces(line, known: known).map { piece -> String in
            switch piece {
            case .words(let words): return words
            case .cite(let numbers, _):
                return numbers.map { known.contains($0) ? "[\\[\($0)\\]](\(scheme)://\($0))" : "\\[\($0)\\]" }.joined(separator: " ")
            }
        }.joined()
    }

    /// The pages a block cites, each once, in the order met: what VoiceOver is
    /// offered to open.
    static func cited(_ text: String, known: Set<Int>) -> [Int] {
        var out: [Int] = []
        for case .cite(let numbers, _) in pieces(text, known: known) {
            for n in numbers where known.contains(n) && !out.contains(n) { out.append(n) }
        }
        return out
    }

    // MARK: - Blocks

    /// Paragraphs, headings, list items and code, in order. A table's rows
    /// become lines of their cells.
    static func blocks(_ markdown: String) -> [ResearchBlock] {
        var out: [ResearchBlock] = []
        var held: [String] = []
        var code: [String]? = nil
        func add(_ kind: ResearchBlock.Kind, _ text: String) {
            out.append(ResearchBlock(id: out.count, kind: kind, text: text))
        }
        func flush() {
            if !held.isEmpty { add(.paragraph, held.joined(separator: " ")); held = [] }
        }
        for raw in markdown.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if let inside = code { add(.code, inside.joined(separator: "\n")); code = nil } else { flush(); code = [] }
                continue
            }
            if code != nil { code?.append(raw); continue }
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("#") {
                let words = line.drop { $0 == "#" }
                if words.hasPrefix(" ") { flush(); add(.heading, words.trimmingCharacters(in: .whitespaces)); continue }
            }
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flush()
                add(.item("•"), String(line.dropFirst(2)))
                continue
            }
            let digits = line.prefix { $0.isNumber }
            if !digits.isEmpty, digits.count <= 3, line.dropFirst(digits.count).hasPrefix(". ") {
                flush()
                add(.item("\(digits)."), String(line.dropFirst(digits.count + 2)))
                continue
            }
            if line.hasPrefix("|") {
                flush()
                let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if !cells.allSatisfy({ $0.allSatisfy { $0 == "-" || $0 == ":" } }) { add(.paragraph, cells.joined(separator: " · ")) }
                continue
            }
            held.append(line.hasPrefix("> ") ? String(line.dropFirst(2)) : line)
        }
        if let inside = code { add(.code, inside.joined(separator: "\n")) }
        flush()
        return out
    }
}
