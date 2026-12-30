import Foundation

// Research from the share sheet: what the extension reads of the board, and the
// two requests it sends. Compiled into the share extension too, so it names
// nothing else of the app's. Foundation only.

struct ResearchShareBoard: Decodable, Equatable {
    struct Way: Decodable, Equatable, Identifiable {
        let id: String
        let label: String?
        let gets: String?
    }
    struct Run: Decodable, Equatable, Identifiable {
        let id: String
        let topic: String?
        let canAdd: Bool?
    }
    struct Can: Decodable, Equatable { let add: Bool? }

    let ways: [Way]?
    let runs: [Run]?
    let can: Can?
}

enum ResearchShare {
    static let boardPath = "api/native/research"
    static func addPath(_ runId: String) -> String? {
        // As one component: a slash in an id must never reach another route.
        guard runId.range(of: #"^[A-Za-z0-9_-]{1,64}$"#, options: .regularExpression) != nil else { return nil }
        return "api/native/research/\(runId)/add"
    }

    /// The site keeps this much of a question.
    static let maxQuestion = 600
    static let recent = 8

    static func ways(_ board: ResearchShareBoard) -> [ResearchShareBoard.Way] { board.ways ?? [] }

    /// The recent runs this can be added to: none for somebody who cannot add.
    static func targets(_ board: ResearchShareBoard) -> [ResearchShareBoard.Run] {
        guard board.can?.add == true else { return [] }
        return Array((board.runs ?? []).filter { $0.canAdd == true }.prefix(recent))
    }

    static func label(_ run: ResearchShareBoard.Run) -> String {
        let topic = (run.topic ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if topic.isEmpty { return "A recent run" }
        return topic.count > 60 ? topic.prefix(59).trimmingCharacters(in: .whitespaces) + "…" : topic
    }

    /// What the question box starts with: shared words are the question; a
    /// link alone needs one typed.
    static func question(url: URL?, text: String?) -> String {
        guard url == nil, let text else { return "" }
        return String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxQuestion))
    }

    /// `POST /research`.
    struct Start: Encodable, Equatable {
        let question: String
        let way: String
        let links: [String]?
        let everyHours: Int?
    }

    static func start(question: String, way: String, url: URL?) -> Start? {
        let asked = String(question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxQuestion))
        guard !asked.isEmpty else { return nil }
        return Start(question: asked, way: way, links: url.map { [$0.absoluteString] }, everyHours: way == "standing" ? 24 : nil)
    }

    /// `POST /research/{id}/add`: a link is read; words are asked next round.
    struct Add: Encodable, Equatable {
        var urls: [String]? = nil
        var text: String? = nil
    }

    static func add(url: URL?, question: String) -> Add? {
        if let url { return Add(urls: [url.absoluteString]) }
        let words = String(question.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxQuestion))
        return words.isEmpty ? nil : Add(text: words)
    }
}
