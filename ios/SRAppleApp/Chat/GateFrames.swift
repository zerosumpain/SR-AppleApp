import Foundation

// What a stopped turn sends when it wants a plan approved or a question
// answered. (`ApprovalGate`, for a yes to something it is about to do, is in
// `Approval.swift`.) The thread and Waiting on you read the same ones.
//
// Foundation only: the Linux harness compiles and tests them.

struct PlanGate: Hashable {
    struct Step: Hashable, Identifiable {
        let id: String
        let title: String
        let detail: String
    }
    let planId: String
    let summary: String?
    let steps: [Step]
    let files: [String]

    init?(_ json: [String: Any]) {
        guard let planId = json["planId"] as? String,
              let plan = json["plan"] as? [String: Any] else { return nil }
        self.planId = planId
        summary = plan["summary"] as? String
        steps = (plan["steps"] as? [[String: Any]] ?? []).enumerated().map { index, raw in
            Step(
                id: raw["id"] as? String ?? "\(index)",
                title: raw["title"] as? String ?? "Step \(index + 1)",
                detail: raw["detail"] as? String ?? ""
            )
        }
        files = (plan["filesToTouch"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let path = raw["path"] as? String else { return nil }
            return "\(raw["action"] as? String ?? "change") \(path)"
        }
    }
}

struct ClarifyGate: Hashable {
    struct Option: Hashable {
        let label: String
        var detail: String? = nil
        var recommended = false
    }
    struct Question: Hashable, Identifiable {
        let id: String
        let text: String
        /// Empty for one that is only typed.
        let options: [Option]
        /// More than one of them can be chosen.
        var multiple = false
    }
    let clarifyId: String
    let questions: [Question]

    init?(_ json: [String: Any]) {
        guard let clarifyId = json["clarifyId"] as? String else { return nil }
        self.clarifyId = clarifyId
        questions = (json["questions"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let id = raw["id"] as? String, let text = raw["text"] as? String else { return nil }
            // An older server sends the plain labels alone.
            let plain = (raw["kind"] as? String) == "choice" ? (raw["choices"] as? [String] ?? []) : []
            let options = (raw["options"] as? [[String: Any]] ?? []).compactMap { option -> Option? in
                guard let label = option["label"] as? String, !label.isEmpty else { return nil }
                return Option(label: label, detail: option["detail"] as? String, recommended: option["recommended"] as? Bool ?? false)
            }
            return Question(id: id, text: text, options: options.isEmpty ? plain.map { Option(label: $0) } : options,
                            multiple: raw["multiple"] as? Bool ?? false)
        }
        if questions.isEmpty { return nil }
    }
}

/// What somebody has chosen for one question: any of its options, and their
/// own words. Their own words stand instead of a single choice, and beside
/// several.
struct Picked: Hashable {
    var labels: [String] = []
    var own = ""

    var answer: String {
        (labels + [own.trimmingCharacters(in: .whitespacesAndNewlines)]).filter { !$0.isEmpty }.joined(separator: "; ")
    }

    mutating func press(_ label: String, multiple: Bool) {
        if !multiple {
            labels = [label]
            own = ""
        } else if let index = labels.firstIndex(of: label) {
            labels.remove(at: index)
        } else {
            labels.append(label)
        }
    }

    mutating func type(_ text: String, multiple: Bool) {
        own = text
        if !multiple, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { labels = [] }
    }
}

extension ClarifyGate {
    /// One question that takes one option: the press is the whole answer.
    var answersOnPress: Bool { questions.count == 1 && !questions[0].multiple && !questions[0].options.isEmpty }
}

/// How jkai is going about a turn: a line saying so, and the steps it ticks
/// off. Sent whole each time (`steps`), and saved with the answer.
struct TurnChecklist: Hashable, Decodable {
    enum Status: String { case todo, doing, done, skipped }
    struct Step: Hashable, Decodable {
        let title: String
        let status: Status

        private enum Key: String, CodingKey { case title, status }
        init(title: String, status: Status) { self.title = title; self.status = status }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            title = try c.decode(String.self, forKey: .title)
            // A state from a newer server is one not finished.
            status = ((try? c.decode(String.self, forKey: .status)) ?? nil).flatMap(Status.init) ?? .todo
        }
    }
    let approach: String?
    let steps: [Step]

    init(approach: String?, steps: [Step]) { self.approach = approach; self.steps = steps }

    init?(_ json: [String: Any]) {
        steps = (json["steps"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let title = raw["title"] as? String, !title.isEmpty else { return nil }
            return Step(title: title, status: (raw["status"] as? String).flatMap(Status.init) ?? .todo)
        }
        approach = json["approach"] as? String
        if steps.isEmpty { return nil }
    }

    /// "3 steps done", "2 of 3 steps done, 1 skipped": folded under an answer.
    var summary: String {
        let done = steps.filter { $0.status == .done }.count
        let skipped = steps.filter { $0.status == .skipped }.count
        let due = steps.count - skipped
        let count = done == due ? "\(done) \(done == 1 ? "step" : "steps") done" : "\(done) of \(due) steps done"
        return skipped > 0 ? "\(count), \(skipped) skipped" : count
    }
}
