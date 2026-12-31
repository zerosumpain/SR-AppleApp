import Foundation

// Research, on the app's line: what each page opens on saying, and its stops
// (`Design/LineModel.swift`). The front page is what has been found and what is
// still being looked into. A piece of research is its answer, how sure that is,
// what was found, and then, dotted, what is not settled yet.
//
// The site decides every fact (SR-Main `$lib/research`); this decides how they
// are said and set on a phone. Foundation only and pure, so every rule is a
// test `scripts/research-check.sh` runs.
enum ResearchLine {
    // MARK: Words out of an answer

    /// Markdown as plain words, for a sentence or one line of a stop: no marks,
    /// no citations. PURE.
    static func plain(_ markdown: String, known: Set<Int> = []) -> String {
        let lines = ResearchCitations.blocks(markdown).filter { $0.kind != .heading && $0.kind != .code }.map(\.text)
        var out = lines.map { line in
            ResearchCitations.pieces(line, known: known).map { piece -> String in
                if case .words(let words) = piece { return words }
                return ""
            }.joined()
        }.joined(separator: " ")
        // A row in a list comes without its sources, and its marks still go.
        out = out.replacingOccurrences(of: #"(?<![A-Za-z0-9_\]])\[[0-9]{1,4}(?:[,;] ?[0-9]{1,4})*\](?!\()"#, with: "", options: .regularExpression)
        // A link is its own words, and its address is not read out.
        out = out.replacingOccurrences(of: #"\[([^\]\[]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        for mark in ["**", "__", "`"] { out = out.replacingOccurrences(of: mark, with: "") }
        out = out.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        // What a citation stood between: "weekdays ." and "weekdays ,".
        out = out.replacingOccurrences(of: #" +([.,;:!?])"#, with: "$1", options: .regularExpression)
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// The first sentence, whole, or cut at a word where it runs on. PURE.
    static func first(_ words: String, most: Int = 200) -> String {
        var from = words.startIndex, end = words.endIndex
        while let stop = words.range(of: #"[.!?] +(?=[A-Z0-9“"£$])"#, options: .regularExpression, range: from..<words.endIndex) {
            // "Dr. Smith", "e.g. This": too soon to have said anything.
            if words.distance(from: words.startIndex, to: stop.lowerBound) >= 24 {
                end = words.index(after: stop.lowerBound)
                break
            }
            from = stop.upperBound
        }
        let sentence = String(words[..<end]).trimmingCharacters(in: .whitespaces)
        guard sentence.count > most else { return sentence }
        let cut = sentence.prefix(most)
        let kept = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
        return kept.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:")) + "\u{2026}"
    }

    // MARK: The front page

    /// What the page is opened for: the newest thing found, or what is being
    /// looked into, or what there is to look back on. PURE.
    static func board(_ board: ResearchBoard) -> LineSentence {
        if let lead = board.lead, lead.run.newCount > 0, !lead.headline.isEmpty { return .opened(ended(lead.headline)) }
        let working = board.live.filter { !waits($0.status) }.count
        if working > 0 {
            return LineSentence(runs: [.init("Looking into \(working == 1 ? "one question" : "\(working) questions")", .strong), .init(" for you now.")])
        }
        guard board.total > 0 else {
            return LineSentence(runs: [.init("Ask about anything.", .strong), .init(" It reads widely, checks what it finds, and shows you where each answer came from.")])
        }
        return LineSentence(runs: [.init("Nothing new", .strong), .init(" since you last looked. You have \(ResearchWords.count(board.total, "piece")) of research to go back to.")])
    }

    /// Under the sentence, when it is something found: what it is about, and when. PURE.
    static func about(_ board: ResearchBoard, now: Date = Date()) -> String? {
        guard let lead = board.lead, lead.run.newCount > 0, !lead.headline.isEmpty else { return nil }
        // Under one another: a question ends in its own mark.
        return [lead.run.topic, ResearchWords.ago(lead.at, now: now)].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    struct Stop: Equatable, Identifiable {
        enum Mark: Equatable { case new, working, waiting, done, stopped }
        let id: String
        let title: String
        let detail: String
        var figure: String? = nil
        let mark: Mark
        /// It has not happened yet: the line runs to it dotted.
        var later: Bool { mark == .waiting }
    }

    /// Something in it since it was last opened, but for the one the page has
    /// already opened on. PURE.
    static func news(_ board: ResearchBoard) -> [Stop] {
        let said = about(board) == nil ? nil : board.lead?.run.id
        return ordered(board).filter { $0.newCount > 0 && $0.id != said }.map { stop($0) }
    }

    /// Being looked into, and then those between looks. One with something new
    /// is said there instead. PURE.
    static func working(_ board: ResearchBoard) -> [Stop] {
        let rows = board.live.filter { $0.newCount == 0 }
        return (rows.filter { !waits($0.status) } + rows.filter { waits($0.status) }).map { stop($0) }
    }

    /// The last few that are done with. PURE.
    static func finished(_ board: ResearchBoard, most: Int = 5) -> [Stop] {
        let said = Set(working(board).map(\.id))
        return ordered(board).filter { $0.newCount == 0 && !said.contains($0.id) }.prefix(most).map { stop($0) }
    }

    /// Every row the board holds, each once.
    private static func ordered(_ board: ResearchBoard) -> [ResearchRow] {
        var seen = Set<String>()
        return ((board.lead.map { [$0.run] } ?? []) + board.live + board.recent + board.runs).filter { seen.insert($0.id).inserted }
    }

    /// PURE.
    static func stop(_ row: ResearchRow, now: Date = Date()) -> Stop {
        let when = ResearchWords.ago(row.completedAt ?? row.createdAt, now: now)
        if row.newCount > 0 {
            return Stop(id: row.id, title: row.topic, detail: gist(row), figure: "\(row.newCount) new", mark: .new)
        }
        if row.live {
            return Stop(id: row.id, title: row.topic, detail: row.sentence.isEmpty ? ResearchWords.statusWords(row.status) : row.sentence,
                        mark: waits(row.status) ? .waiting : .working)
        }
        let went = row.status == "failed" || row.status == "cancelled"
        let words = went ? ResearchWords.statusWords(row.status) : gist(row)
        return Stop(id: row.id, title: row.topic, detail: [words, when].filter { !$0.isEmpty }.joined(separator: "\n"), mark: went ? .stopped : .done)
    }

    private static func gist(_ row: ResearchRow) -> String {
        let said = first(plain(row.summary), most: 160)
        return said.isEmpty ? row.sentence : said
    }

    static func waits(_ status: String) -> Bool { status == "resting" || status == "paused" }

    /// What a made thing is, where it has got to if it is not done, and when. PURE.
    static func made(_ kind: String, _ status: String, _ words: String, _ when: String = "") -> String {
        [kind, status == "ready" ? "" : words, when].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    // MARK: Asking

    /// The one filled button, and why it is not ready yet. PURE.
    static func missing(question: String, links: String) -> String? {
        if question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Type a question first." }
        return ResearchWords.badLink(links).map { "\($0) is not a web address." }
    }

    // MARK: One piece of research

    /// The answer in a sentence, or where it has got to. PURE.
    static func run(_ run: ResearchRun) -> LineSentence {
        if let said = headline(run) { return .opened(said) }
        if run.live {
            if run.status == "paused" { return LineSentence(runs: [.init("Paused", .strong), .init(" before it had an answer.")]) }
            let read = run.counts?.sources ?? 0
            return LineSentence(runs: [.init("Still looking.", .strong),
                                       .init(read > 0 ? " \(ResearchWords.count(read, "source")) found so far." : " The answer comes when it has read enough.")])
        }
        switch run.status {
        case "failed": return LineSentence(runs: [.init("It did not finish.", .bad), .init(tail(run.error))])
        case "cancelled": return LineSentence(runs: [.init("Stopped", .strong), .init(" before it had an answer.")])
        // It read its pages and they did not say: that is no fault.
        default: return LineSentence(runs: [.init("No answer was found.", .strong), .init(tail(run.error))])
        }
    }

    static func headline(_ run: ResearchRun) -> String? {
        guard let report = run.report else { return nil }
        let known = Set(run.refs.map(\.number))
        let said = [report.summary, report.answer].map { first(plain($0, known: known)) }.first { !$0.isEmpty }
        return said.map(ended)
    }

    /// The answer in full, unless the sentence has already said all of it. PURE.
    static func answer(_ run: ResearchRun) -> String? {
        guard let report = run.report else { return nil }
        let words = report.answer.isEmpty ? report.summary : report.answer
        guard !words.isEmpty else { return nil }
        return ended(plain(words, known: Set(run.refs.map(\.number)))) == headline(run) ? nil : words
    }

    /// Why, unless the site's own words are none.
    private static func tail(_ error: String?) -> String {
        guard let error, !error.isEmpty else { return "" }
        return " " + ended(error)
    }

    static func ended(_ words: String) -> String {
        guard let last = words.last, !".!?\u{2026}".contains(last) else { return words }
        return words + "."
    }

    /// What it is doing, under the sentence: a stop while it is still going. PURE.
    static func now(_ run: ResearchRun) -> (title: String, detail: String)? {
        guard run.live, !waits(run.status) else { return nil }
        let doing = (run.now ?? "").isEmpty ? ResearchWords.statusWords(run.status) : run.now ?? ""
        return (doing, run.sentence)
    }

    /// The end of the line: when it looks again. PURE.
    static func next(_ run: ResearchRun, now: Date = Date()) -> (title: String, detail: String?)? {
        guard run.status == "resting", let at = run.nextRoundAt else { return nil }
        let ends = ResearchWords.day(run.endsAt)
        return ("Looks again \(onDay(ResearchWords.dayName(at, now: now)))", ends.isEmpty ? nil : "Until \(ends)")
    }

    /// A day's name in the middle of a sentence: "today", "on Tuesday". PURE.
    static func onDay(_ day: String) -> String {
        ["Today", "Yesterday", "Tomorrow"].contains(day) ? day.lowercased() : "on \(day)"
    }

    struct Part: Equatable, Identifiable {
        let id: Int
        let title: String
        let detail: String
        let reading: ResearchReading
    }

    /// Each part of the write-up as a stop: its name, how it opens, and the
    /// whole of it to read on a page of its own. PURE.
    static func parts(_ run: ResearchRun) -> [Part] {
        guard let report = run.report else { return [] }
        let known = Set(run.refs.map(\.number))
        let written = report.sections.filter { !$0.markdown.isEmpty }.map { section in
            (section.title, first(plain(section.markdown, known: known), most: 140),
             ResearchReading(runId: run.id, title: section.title, markdown: section.markdown, table: nil, refs: run.refs))
        }
        let tables = report.tables.filter { !$0.rows.isEmpty }.map { table in
            (table.title, "\(ResearchWords.count(table.rows.count, "row")), side by side",
             ResearchReading(runId: run.id, title: table.title, markdown: "", table: table, refs: run.refs))
        }
        return (written + tables).enumerated().map { Part(id: $0.offset, title: $0.element.0, detail: $0.element.1, reading: $0.element.2) }
    }

    // MARK: Claims

    /// Which way a check came out: its mark on the line. PURE.
    enum Verdict: Equatable { case checking, holds, against, unclear, failed }

    static func verdict(_ check: ResearchCheck) -> Verdict {
        if ResearchWords.checking(check.status) { return .checking }
        if let error = check.error, !error.isEmpty { return .failed }
        switch check.verdict {
        case "supported": return .holds
        case "contradicted": return .against
        // "disputed", "not-found", and any the site adds.
        default: return .unclear
        }
    }

    // MARK: Lists

    /// Rows that come and go as the list scrolls each draw their own length. PURE.
    static func spans(_ count: Int) -> [LineSpan] { LineSpan.run(later: Array(repeating: false, count: count)) }
}

/// A part of the write-up, opened to be read.
struct ResearchReading: Hashable {
    let runId: String
    let title: String
    let markdown: String
    let table: ResearchReport.Table?
    let refs: [ResearchCitationRef]
}
