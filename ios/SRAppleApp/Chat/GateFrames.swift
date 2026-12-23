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
    struct Question: Hashable, Identifiable {
        let id: String
        let text: String
        let choices: [String]
    }
    let clarifyId: String
    let questions: [Question]

    init?(_ json: [String: Any]) {
        guard let clarifyId = json["clarifyId"] as? String else { return nil }
        self.clarifyId = clarifyId
        questions = (json["questions"] as? [[String: Any]] ?? []).compactMap { raw in
            guard let id = raw["id"] as? String, let text = raw["text"] as? String else { return nil }
            let choices = (raw["kind"] as? String) == "choice" ? (raw["choices"] as? [String] ?? []) : []
            return Question(id: id, text: text, choices: choices)
        }
        if questions.isEmpty { return nil }
    }
}
