import Foundation

// Things made, the audio edition and Studio: their words and the little they
// work out. The site's words (SR-Main `components/research/studio`).
// Foundation only, so `research-check.sh` compiles and tests it.

/// Something that can be asked for.
struct ResearchMakeKind: Identifiable, Equatable {
    let id: String
    let label: String
    let what: String
    /// The question asked about it, when it needs one.
    var needs: String? = nil
    var spends = false

    static let all: [ResearchMakeKind] = [
        .init(id: "report-docx", label: "Report (Word)", what: "The answer, findings and sources as a Word file."),
        .init(id: "report-md", label: "Report (text)", what: "The same report as plain text."),
        .init(id: "microsite", label: "Page", what: "One web page you can share by link."),
        .init(id: "audio", label: "To listen to", what: "Chapters this iPhone reads aloud."),
        .init(id: "chart", label: "Chart", what: "The figures in the findings, side by side."),
        .init(id: "timeline", label: "Timeline", what: "The dated findings in order."),
        .init(id: "network", label: "Network", what: "The names found and how they connect."),
        .init(id: "drawing", label: "Drawing", what: "Casebook draws an explanation of it.", needs: "What should the drawing explain?"),
        .init(id: "casebook", label: "Casebook pack", what: "A checked pack for a decision. Costs money.", needs: "The decision it is for",
              spends: true),
    ]

    static let shapes: [(id: String, label: String)] = [
        ("long-read", "A long read"), ("dossier", "A dossier, grouped by how sure"), ("timeline", "A timeline"),
    ]

    /// The most the site lets one Casebook pack spend.
    static let maxCapUsd = 25.0

    /// The cap as typed, or nil when it is not one. Never assumed: it is money.
    static func cap(_ typed: String) -> Double? {
        let trimmed = typed.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(trimmed), value > 0, value <= maxCapUsd else { return nil }
        return value
    }

    func ready(capTyped: String) -> Bool { !spends || ResearchMakeKind.cap(capTyped) != nil }
}

enum ResearchMadeWords {
    static func pending(_ status: String) -> Bool { status == "queued" || status == "working" }

    /// How long to wait before reading made things again, or nil when nothing
    /// is being made. One that is waiting for the owner changes slowly.
    static func pollSeconds(_ things: [ResearchThing]) -> Double? {
        let making = things.filter { pending($0.status) }
        if making.isEmpty { return nil }
        return making.allSatisfy { !($0.error ?? "").isEmpty } ? 30 : 5
    }

    /// About ten minutes of reading every five seconds, then pull to refresh.
    static let maxReads = 120

    /// The name the share sheet gives the file.
    static func filename(_ thing: ResearchThing) -> String {
        let kept = thing.title.unicodeScalars.map { s -> Character in
            CharacterSet.alphanumerics.contains(s) || s == " " || s == "-" ? Character(s) : " "
        }
        let words = String(kept).split(separator: " ").joined(separator: " ").prefix(60).trimmingCharacters(in: .whitespaces)
        return (words.isEmpty ? "Research" : words) + "." + fileExtension(thing)
    }

    private static func fileExtension(_ thing: ResearchThing) -> String {
        switch thing.kind {
        case "report-docx": return "docx"
        case "report-md", "draft": return "md"
        default: return thing.preview?.type == "svg" ? "svg" : "html"
        }
    }

    /// Whether there is a file to hand to the share sheet. Chapters are shared
    /// as words, and a Casebook pack lives on the site.
    static func hasFile(_ content: ResearchContent?) -> Bool {
        content?.type == "page" || content?.type == "markdown"
    }

    static func chapterWords(_ chapters: [ResearchContent.Chapter]) -> String {
        chapters.map { [$0.title, $0.text].filter { !$0.isEmpty }.joined(separator: "\n") }.joined(separator: "\n\n")
    }
}

/// A made page or drawing, sealed before a web view holds it: no scripts, no
/// network. The site already sends it so; the phone does not rely on that.
enum ResearchSeal {
    static let policy = "default-src 'none'; style-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'"
    static let meta = "<meta http-equiv=\"Content-Security-Policy\" content=\"\(policy)\">"

    /// The policy ahead of everything in the document, so nothing comes before it.
    static func sealed(_ html: String) -> String {
        var rest = Substring(html)
        var doctype = ""
        if let start = rest.range(of: "<!doctype", options: [.caseInsensitive, .anchored]),
           let end = rest.range(of: ">", range: start.upperBound..<rest.endIndex) {
            doctype = String(rest[..<end.upperBound])
            rest = rest[end.upperBound...]
        }
        return doctype + meta + String(rest)
    }
}

/// Which chapter of an audio edition is being read.
struct ResearchListen: Equatable {
    let count: Int
    private(set) var index = 0

    init(count: Int) { self.count = max(0, count) }

    var hasNext: Bool { index + 1 < count }
    var hasPrevious: Bool { index > 0 }

    mutating func go(to chapter: Int) { index = min(max(0, chapter), max(0, count - 1)) }

    /// On to the next one; false (and back to the start) after the last.
    mutating func advance() -> Bool {
        guard hasNext else { index = 0; return false }
        index += 1
        return true
    }

    var words: String { count == 0 ? "" : "Chapter \(index + 1) of \(count)" }
}

/// A draft or report taken apart: the writing, the numbered list of sources
/// under it, and the closing note.
struct ResearchDraftRead: Equatable {
    var body = ""
    var refs: [ResearchCitationRef] = []
    var note = ""

    static func read(_ markdown: String) -> ResearchDraftRead {
        guard let at = markdown.range(of: "\n## Sources\n", options: .backwards) else { return ResearchDraftRead(body: markdown) }
        var out = ResearchDraftRead(body: String(markdown[..<at.lowerBound]))
        var notes: [String] = []
        for raw in markdown[at.upperBound...].components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let digits = line.prefix { $0.isNumber }
            guard !digits.isEmpty, let number = Int(digits), line.dropFirst(digits.count).hasPrefix(". ") else {
                notes.append(line)
                continue
            }
            var title = String(line.dropFirst(digits.count + 2))
            // A date in brackets at the end is not part of the name.
            if let date = title.range(of: #"\s+\([^()]*\)$"#, options: .regularExpression) {
                title.removeSubrange(date)
            }
            var url: String? = nil
            if title.hasPrefix("["), title.hasSuffix(")"), let mid = title.range(of: "](", options: .backwards) {
                url = String(title[mid.upperBound..<title.index(before: title.endIndex)])
                title = String(title[title.index(after: title.startIndex)..<mid.lowerBound])
            }
            out.refs.append(ResearchCitationRef(number: number, sourceId: "", title: title, publisher: nil, url: url))
        }
        out.note = notes.joined(separator: " ")
        return out
    }
}

/// What Studio needs before it can be asked for a draft, in the site's words;
/// nil when it may be asked.
enum ResearchStudioRules {
    static func missing(need: String, form: String, audience: String, picked: Int, runId: String) -> String? {
        if picked == 0 && runId.isEmpty { return "Tick some findings, or choose one piece of research." }
        if need.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Say what the draft is for." }
        if form == "summary" && audience.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Say who the summary is for." }
        return nil
    }
}
