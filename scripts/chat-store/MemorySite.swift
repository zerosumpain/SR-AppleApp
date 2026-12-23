import Foundation
@testable import SRAppleApp

/// The site in memory, as far as one thread on it goes, for `RandomThreads`.
///
/// It says what SR-Jkai-Core says. Nothing is saved of a turn that fails or is
/// replaced. The channel tells of every turn that starts and ends. A question
/// is open until it has been answered, by anybody. And unlike `StandInSite` it
/// sends each frame as it comes, and can be as slow or as absent as it is told.
@MainActor
final class MemorySite: PretendSite {
    final class Turn {
        let job: String
        var frames: [[String: Any]] = []
        var status = "running"
        var answered: Set<String> = []
        var listeners: [UUID: AsyncThrowingStream<SiteClient.StreamFrame, Error>.Continuation] = [:]
        init(_ job: String) { self.job = job }
        var live: Bool { status == "running" }
        var words: String { frames.compactMap { $0["type"] as? String == "token" ? $0["delta"] as? String : nil }.joined() }
        var waiting: [(seq: Int, frame: [String: Any])] {
            guard live else { return [] }
            return frames.enumerated().compactMap { seq, frame in
                guard let card = GateHold.card(frame), !answered.contains(card) else { return nil }
                return (seq, frame)
            }
        }
    }

    let thread = "thread-\(UUID().uuidString)"
    var turns: [Turn] = []
    var rows: [[String: Any]] = []
    /// Back in range, the channel says what was missed, as it does by its seqs.
    var offline = false { didSet { if oldValue && !offline && !frozen { catchUp() } } }
    var refuses: String?
    /// How long a reply takes to come back, once the site has made it.
    var takes = 0.0, probeTakes = 0.005, loadTakes = 0.005
    var presence = false
    /// The turn channel (durable turns).
    var events = false
    var eventTakes = 0.003
    var channel: ((JkaiEvent) -> Void)?
    var asked = 0
    /// The app is behind another: nothing reaches it, and what it held is lost
    /// as it comes back. The channel says then what it missed.
    private(set) var frozen = false
    private var missed: [JkaiEvent] = []
    private var telling: Task<Void, Never>?
    func freeze() { frozen = true }
    func thaw() {
        frozen = false
        drop()
        if !offline { catchUp() }
    }
    private func catchUp() {
        let events = missed
        missed = []
        Task { [probeTakes] in
            try? await Task.sleep(for: .seconds(probeTakes * 2))
            for event in events { self.channel?(event) }
        }
    }
    private(set) var receipts: [String: String] = [:]
    /// The last message the phone tried to send, whether it got here or not.
    private(set) var lastSend: (id: String, words: String)?
    /// The next message gets there, and then the line goes: nothing comes back.
    var deaf = false
    /// How long the thread's page takes to be asked for: it is made late, not
    /// sent late.
    var loadLate: [Double] = []
    /// Sends are answered "still being accepted"; what they said, once.
    var pending = false
    var held: [(id: String, words: String)] = []
    var loads = 0
    /// The site gets round to a send it was holding.
    func accept() {
        pending = false
        for send in held { receipts[send.id] = post(send.words).job }
        held = []
    }

    // MARK: What happens there

    private func tell(_ event: JkaiEvent) {
        guard events else { return }
        if frozen || offline { return missed.append(event) }
        // In order, as the channel's seqs are.
        let before = telling
        let due = Date().addingTimeInterval(eventTakes)
        telling = Task {
            await before?.value
            let wait = due.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if self.frozen || self.offline { self.missed.append(event) } else { self.channel?(event) }
        }
    }

    @discardableResult func post(_ question: String) -> Turn {
        if let last = turns.last, last.live { end(last, "cancelled", "Superseded by new request") }
        rows.append(row("user", question))
        let turn = Turn("job-\(turns.count + 1)-\(thread)")
        turns.append(turn)
        tell(.turn(conversationId: thread, jobId: turn.job, status: "running"))
        return turn
    }

    private func end(_ turn: Turn, _ status: String, _ why: String) {
        turn.status = status
        push(["type": "error", "message": why], to: turn)
        tell(.turn(conversationId: thread, jobId: turn.job, status: status))
    }

    func push(_ frame: [String: Any], to turn: Turn? = nil) {
        guard let turn = turn ?? turns.last else { return }
        turn.frames.append(frame)
        let over = ["done", "error"].contains(frame["type"] as? String ?? "")
        if frozen { return }
        for listener in turn.listeners.values {
            listener.yield(Self.sent(turn.frames.count - 1, frame))
            if over { listener.finish() }
        }
        if over { turn.listeners = [:] }
    }

    func say(_ words: String) { push(["type": "token", "delta": words]) }

    func confirm(_ card: String) {
        push(["type": "confirm", "confirmId": card, "prompt": "Add it?", "card": ["title": "Add this?"]])
        tell(.gate(conversationId: thread, jobId: turns.last!.job, gate: "confirm", open: true))
    }

    @discardableResult func answer(_ card: String, of turn: Turn? = nil) -> Bool {
        guard let turn = turn ?? turns.last, turn.waiting.contains(where: { GateHold.card($0.frame) == card }) else { return false }
        turn.answered.insert(card)
        push(["type": "confirm_ack", "confirmId": card, "decision": "rejected"], to: turn)
        tell(.gate(conversationId: thread, jobId: turn.job, gate: "confirm", open: false))
        return true
    }

    func done(_ reply: String) {
        guard let turn = turns.last, turn.live else { return }
        rows.append(row("assistant", reply))
        turn.status = "done"
        push(["type": "done", "result": ["message": reply]], to: turn)
        tell(.turn(conversationId: thread, jobId: turn.job, status: "done"))
    }

    func fail(_ why: String) {
        guard let turn = turns.last, turn.live else { return }
        end(turn, "error", why)
    }

    /// Every connection is lost.
    func drop() {
        for turn in turns {
            let lost = turn.listeners.values
            turn.listeners = [:]
            for listener in lost { listener.finish(throwing: URLError(.networkConnectionLost)) }
        }
    }

    // MARK: What it says

    func stream(_ job: String, after: Int?) -> AsyncThrowingStream<SiteClient.StreamFrame, Error> {
        AsyncThrowingStream { out in
            if offline { return out.finish(throwing: URLError(.notConnectedToInternet)) }
            out.yield(Self.sent(nil, ["type": "connected"]))
            guard let turn = turns.first(where: { $0.job == job }) else {
                out.yield(Self.sent(nil, ["type": "error", "message": "job not found"]))
                return out.finish()
            }
            for (seq, frame) in turn.frames.enumerated() where seq > (after ?? -1) { out.yield(Self.sent(seq, frame)) }
            guard turn.live else { return out.finish() }
            let id = UUID()
            turn.listeners[id] = out
            out.onTermination = { _ in Task { @MainActor in turn.listeners[id] = nil } }
        }
    }

    func reply(_ path: String, _ method: String, _ body: Data?) async throws -> (Int, Data) {
        let sent = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if path.hasPrefix("api/workflows/orchestrator/chat"), !path.hasSuffix("/presence"), method == "POST" { lastSend = (sent["requestId"] as? String ?? "", sent["message"] as? String ?? "") }
        if offline { throw URLError(.notConnectedToInternet) }
        let made: (Int, [String: Any])
        var wait = 0.0
        if path.hasSuffix("/messages?limit=60") {
            loads += 1
            if !loadLate.isEmpty { try await Task.sleep(for: .seconds(loadLate.removeFirst())) }
        }
        if path.hasPrefix("api/workflows/orchestrator/chat/active") {
            asked += 1
            made = (200, active)
            wait = probeTakes
        } else if path.hasSuffix("/chat/presence") {
            made = (200, ["ok": true])
        } else if path.hasPrefix("api/native/chat/conversations/\(thread)/messages") {
            made = (200, ["conversation": ["id": thread, "title": "Calendar"], "hasOlder": false, "messages": rows])
            wait = loadTakes
        } else if path.hasPrefix("api/workflows/orchestrator/chat"), method == "POST" {
            wait = takes
            let request = sent["requestId"] as? String ?? ""
            if let refuses {
                made = (429, ["error": refuses])
            } else if pending {
                let words = sent["message"] as? String ?? ""
                if !held.contains(where: { $0.id == request }) { held.append((request, words)) }
                made = (409, ["error": "This send is still being accepted.", "pending": true])
            } else if let job = receipts[request] {
                made = (200, ["jobId": job])
            } else {
                let turn = post(sent["message"] as? String ?? "")
                receipts[request] = turn.job
                made = (200, ["jobId": turn.job])
                if deaf {
                    deaf = false
                    offline = true
                    throw URLError(.networkConnectionLost)
                }
            }
        } else if path.hasPrefix("api/workflows/orchestrator/chat?jobId="), method == "PATCH" {
            let turn = turns.first { path.hasSuffix($0.job) }
            made = turn.map { answer(sent["confirmId"] as? String ?? "", of: $0) } == true ? (200, ["ok": true]) : (404, ["error": "no waiter"])
        } else if path.hasPrefix("api/workflows/orchestrator/chat?jobId="), method == "DELETE" {
            let job = String(path.dropFirst("api/workflows/orchestrator/chat?jobId=".count))
            if let turn = turns.first(where: { $0.job == job }), turn.live {
                if !turn.words.isEmpty { rows.append(row("assistant", turn.words)) }
                end(turn, "cancelled", "Cancelled by user")
            }
            made = (200, ["ok": true])
        } else {
            made = (404, ["error": "no such page: \(method) \(path)"])
        }
        let data = try JSONSerialization.data(withJSONObject: made.1)
        if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
        if offline { throw URLError(.networkConnectionLost) }
        return (made.0, data)
    }

    private var active: [String: Any] {
        let features: [String: Any] = ["presence": presence, "events": events, "durable": events]
        guard let turn = turns.last else { return ["jobId": NSNull(), "turn": NSNull(), "openGate": NSNull(), "features": features] }
        let waiting = turn.waiting
        func gate(_ one: (seq: Int, frame: [String: Any])) -> [String: Any] {
            ["kind": one.frame["type"] ?? "", "id": "confirm:\(GateHold.card(one.frame) ?? "")", "payload": one.frame, "seq": one.seq]
        }
        var out: [String: Any] = [
            "jobId": turn.live ? turn.job : NSNull(),
            "turn": ["jobId": turn.job, "status": turn.live ? (waiting.isEmpty ? "running" : "gated") : turn.status, "phase": "tool_running",
                     "lastSeq": turn.frames.count - 1, "partialText": turn.words, "held": turn.live] as [String: Any],
            "openGate": waiting.last.map { gate($0) as Any } ?? NSNull(),
            "features": features,
        ]
        if turn.live { out["openGates"] = waiting.map(gate) }
        return out
    }

    private func row(_ role: String, _ content: String) -> [String: Any] {
        ["id": "row-\(rows.count + 1)", "role": role, "content": content, "createdAt": Self.stamp(Date()),
         "toolSteps": [Any](), "attachments": [Any]()]
    }
    /// As the site writes them, to the millisecond.
    static func stamp(_ date: Date) -> String {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return format.string(from: date)
    }

    private static func sent(_ seq: Int?, _ frame: [String: Any]) -> SiteClient.StreamFrame {
        SiteClient.StreamFrame(id: seq, json: frame, data: (try? JSONSerialization.data(withJSONObject: frame)) ?? Data())
    }
}
