import Foundation

// The addresses and request bodies of `/api/native/research` (SR-Main). Pure, so
// what is asked for is a unit test.

/// `POST /research`. Only `question` is required.
struct ResearchAsk: Encodable, Equatable {
    var question: String
    var way = "brief"
    var kind: String? = nil
    var links: [String]? = nil
    /// Standing only.
    var everyHours: Int? = nil
    var until: String? = nil
    /// Quick answer only.
    var grounding: String? = nil
    var fromRunId: String? = nil

    /// The question as it is sent: only what belongs to the way chosen.
    static func made(question: String, way: ResearchWay, kind: String, links: String, everyHours: Int, until: Date?,
                     grounding: String) -> ResearchAsk {
        var ask = ResearchAsk(question: question.trimmingCharacters(in: .whitespacesAndNewlines), way: way.id)
        let found = ResearchWords.links(links).compactMap(ResearchWords.address)
        if !found.isEmpty { ask.links = found }
        if way.long { ask.kind = kind }
        if way.id == "standing" {
            ask.everyHours = everyHours
            if let until {
                let f = ISO8601DateFormatter()
                ask.until = f.string(from: until)
            }
        }
        if way.id == "instant" { ask.grounding = grounding }
        return ask
    }
}

enum ResearchPaths {
    static let root = "api/native/research"

    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    static func escape(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }

    private static func query(_ path: String, _ items: [(String, String?)]) -> String {
        let said = items.compactMap { name, value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return "\(name)=\(escape(value))"
        }
        return said.isEmpty ? path : path + "?" + said.joined(separator: "&")
    }

    static func library(q: String, status: String, cursor: String?) -> String {
        query(root, [("q", q.trimmingCharacters(in: .whitespacesAndNewlines)), ("status", status), ("cursor", cursor)])
    }

    static func run(_ id: String, since: String? = nil) -> String {
        query("\(root)/\(escape(id))", [("since", since)])
    }

    /// `seen`, `control`, `add`, `follow-up`, `connections`, `things`.
    static func under(_ id: String, _ part: String) -> String { "\(root)/\(escape(id))/\(part)" }

    static func findings(_ id: String, offset: Int = 0, standing: String? = nil, dismissed: Bool = false) -> String {
        query(under(id, "findings"), [("offset", offset > 0 ? String(offset) : nil), ("standing", standing), ("dismissed", dismissed ? "1" : nil)])
    }

    /// One finding, whatever its standing.
    static func oneFinding(_ id: String, _ factId: String) -> String { query(under(id, "findings"), [("id", factId)]) }

    static func finding(_ id: String, _ factId: String) -> String { under(id, "findings") + "/" + escape(factId) }

    static func sources(_ id: String, offset: Int = 0, q: String = "") -> String {
        query(under(id, "sources"), [("offset", offset > 0 ? String(offset) : nil), ("q", q.trimmingCharacters(in: .whitespacesAndNewlines))])
    }

    static func source(_ id: String, _ sourceId: String, text: Bool = false) -> String {
        query(under(id, "sources") + "/" + escape(sourceId), [("text", text ? "1" : nil)])
    }

    static func updates(_ id: String, offset: Int = 0) -> String {
        query(under(id, "updates"), [("offset", offset > 0 ? String(offset) : nil)])
    }

    static func graph(_ id: String, about: String? = nil) -> String { query(under(id, "graph"), [("about", about)]) }

    static let new = "\(root)/new"

    static func things(kind: String? = nil, offset: Int = 0) -> String {
        query("\(root)/things", [("kind", kind), ("offset", offset > 0 ? String(offset) : nil)])
    }

    static func thing(_ thingId: String) -> String { "\(root)/things/\(escape(thingId))" }
    static func thingFile(_ thingId: String) -> String { thing(thingId) + "/file?download=1" }
    static func thingShare(_ thingId: String) -> String { thing(thingId) + "/share" }

    static func studio(runs: [String] = [], q: String = "", standing: String? = nil, offset: Int = 0) -> String {
        let base = "\(root)/studio"
        var items: [(String, String?)] = runs.map { ("run", $0) }
        items += [("q", q), ("standing", standing), ("offset", offset > 0 ? String(offset) : nil)]
        return query(base, items)
    }

    static let drafts = "\(root)/studio/drafts"
    static func draft(_ thingId: String) -> String { drafts + "/" + escape(thingId) }

    static func checks(offset: Int = 0) -> String {
        query("\(root)/checks", [("offset", offset > 0 ? String(offset) : nil)])
    }

    static func check(_ checkId: String) -> String { "\(root)/checks/\(escape(checkId))" }
}
