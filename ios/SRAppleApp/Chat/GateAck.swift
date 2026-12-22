import Foundation

/// An answer to a turn that has stopped, as the site reads it (`plan_ack`,
/// `clarify_ack`, `confirm_ack`). One shape for the thread it stopped in and
/// for Waiting on you, so neither can drift from the other.
///
/// Foundation only: the Linux harness compiles and tests it.
enum GateAck: Encodable, Equatable {
    /// `decision`: "approved", "rejected", or "adjusted" with what to change.
    case plan(id: String, decision: String, adjustment: String?)
    case clarify(id: String, answers: [String: String])
    /// `presence` beside a yes only: the signature Face ID opened.
    case confirm(id: String, approved: Bool, presence: PresenceProof?)

    /// `PATCH` here.
    static func path(jobId: String) -> String {
        "api/workflows/orchestrator/chat?jobId=\(jobId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? jobId)"
    }

    /// Whether a refusal is the site not believing a yes.
    var isConfirm: Bool { if case .confirm = self { return true } else { return false } }

    private enum Key: String, CodingKey { case type, planId, clarifyId, confirmId, decision, adjustment, answers, presence }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .plan(let id, let decision, let adjustment):
            try c.encode("plan_ack", forKey: .type)
            try c.encode(id, forKey: .planId)
            try c.encode(decision, forKey: .decision)
            try c.encodeIfPresent(adjustment, forKey: .adjustment)
        case .clarify(let id, let answers):
            try c.encode("clarify_ack", forKey: .type)
            try c.encode(id, forKey: .clarifyId)
            try c.encode(answers, forKey: .answers)
        case .confirm(let id, let approved, let presence):
            try c.encode("confirm_ack", forKey: .type)
            try c.encode(id, forKey: .confirmId)
            try c.encode(approved ? "approved" : "rejected", forKey: .decision)
            try c.encodeIfPresent(presence, forKey: .presence)
        }
    }
}
