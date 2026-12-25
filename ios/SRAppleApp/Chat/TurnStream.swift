import Foundation

// MARK: - A chat turn that survives the network
//
// The rules a chat turn's send and stream follow, kept apart from `ChatStore`
// so they can be tested rather than eyeballed. Foundation only: the Linux
// harness (`scripts/chat-check.sh`) compiles and tests this file.
//
// What the server gives the phone to work with (SR-Jkai-Core):
//
// - `POST /api/workflows/orchestrator/chat` with a `requestId` is idempotent
//   (`onceChatRequest`): the same id and the same body return the first
//   answer, so a send retried after a lost reply is ONE turn, not two. A 409
//   with `pending: true` means the first attempt is still being accepted.
// - The stream tags every frame with `id: <seq>` and honours `Last-Event-ID`,
//   replaying only what came after it.
// - A job the server no longer holds streams `connected` and then
//   `{type:'error', message:'job not found'}` (owner), or 404s (member).
// - A running job sends a `heartbeat` frame every five seconds.
// - The job itself ends at ten minutes (`HARD_TIMEOUT_MS`), longer only while
//   a tool or a delegation runs. Reconnecting does not extend that: a turn the
//   server has ended is over, and the thread is reloaded to show what it saved.

/// Where a turn came from — SR-Jkai-Core's `TurnEnvelope`
/// (`site-tools/invoke-contract.ts`). The server picks jkai's length and
/// format from `surface` and labels the rows with it; the phone's clock lets
/// "tonight" mean where John is. Additive: a server that predates it ignores
/// it. `deviceId` is never sent — the server takes it from the credential.
struct TurnEnvelope: Encodable, Equatable {
    struct Client: Encodable, Equatable {
        let app: String
        let build: String?
    }

    let surface: String
    let locale: String?
    let tz: String?
    let client: Client?
    /// What the turn is about, by id — a capture, a daydream note, a trip
    /// day or a health day handed over with "Ask jkai". Nil when none.
    let refs: [TurnRef]?
    /// Client tools the phone can run now: none (the device protocol is deferred).
    let capabilities: [String]

    /// The iPhone app's envelope, read once per send.
    static func phone(
        surface: String = "ios",
        refs: [TurnRef] = [],
        info: [String: Any]? = Bundle.main.infoDictionary,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> TurnEnvelope {
        let build = (info?["CFBundleVersion"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return TurnEnvelope(
            surface: surface,
            locale: bcp47(locale.identifier),
            tz: timeZone.identifier.isEmpty ? nil : timeZone.identifier,
            client: Client(app: "SRAppleApp", build: build),
            refs: TurnRef.sendable(refs),
            capabilities: []
        )
    }

    /// `en_GB@calendar=gregorian` → `en-GB`; nil for an identifier the server
    /// would drop anyway.
    static func bcp47(_ identifier: String) -> String? {
        let base = identifier.split(separator: "@").first.map(String.init) ?? ""
        let tag = base.replacingOccurrences(of: "_", with: "-")
        return tag.range(of: #"^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8}){0,3}$"#, options: .regularExpression) != nil ? tag : nil
    }
}

/// A thing handed over by id (`TurnEnvelope.refs`). The kinds and the id
/// shape are SR-Jkai-Core's `TURN_REF_KINDS` and `ID_PATTERN`; the server
/// drops anything else, so the phone does too rather than send it.
struct TurnRef: Encodable, Equatable {
    let kind: String
    let id: String

    static let kinds: Set<String> = ["daydream_note", "trip", "capture", "build", "entity", "health_day"]
    /// Core reads at most five per turn.
    static let maxPerTurn = 5

    static func daydreamNote(_ id: String) -> TurnRef { TurnRef(kind: "daydream_note", id: id) }
    static func capture(_ id: String) -> TurnRef { TurnRef(kind: "capture", id: id) }
    /// One day of a trip: Core reads `<tripId>:<YYYY-MM-DD>` with `trip_get`.
    static func tripDay(trip: String, date: String) -> TurnRef { TurnRef(kind: "trip", id: "\(trip):\(date)") }
    static func healthDay(_ date: String) -> TurnRef { TurnRef(kind: "health_day", id: date) }

    /// The phone's local date, `YYYY-MM-DD`, for a `health_day` ref.
    static func localDay(_ date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    var isSendable: Bool {
        Self.kinds.contains(kind) && id.range(of: #"^[A-Za-z0-9_.:-]{1,128}$"#, options: .regularExpression) != nil
    }

    /// The refs a send carries: valid ones, deduped, at most five; nil for none.
    static func sendable(_ refs: [TurnRef]) -> [TurnRef]? {
        var out: [TurnRef] = []
        for ref in refs where ref.isSendable && !out.contains(ref) {
            out.append(ref)
            if out.count == maxPerTurn { break }
        }
        return out.isEmpty ? nil : out
    }
}

/// One send, as the POST body — built ONCE and kept, so every retry of it is
/// byte-for-byte the same request. The server fingerprints the whole body: a
/// retry that differed in anything (a re-ordered key, an attachment dropped)
/// would be refused as "a different message" rather than answered as the same.
/// The envelope is part of that body, so it too is read once, at send.
struct TurnRequest: Equatable {
    let requestId: String
    let message: String
    let conversationId: String
    let attachmentIds: [String]?
    let envelope: TurnEnvelope?
    /// A tile or a next move he pressed: go ahead, rather than a question.
    let pressed: Bool

    private struct Wire: Encodable {
        let message: String
        let conversationId: String
        let attachmentIds: [String]?
        let requestId: String
        let envelope: TurnEnvelope?
        /// Left out unless it is one.
        let pressed: Bool?
    }

    init(
        message: String,
        conversationId: String,
        attachmentIds: [String]?,
        envelope: TurnEnvelope? = nil,
        pressed: Bool = false,
        requestId: String = TurnStart.newRequestId()
    ) {
        self.requestId = requestId
        self.message = message
        self.conversationId = conversationId
        self.attachmentIds = attachmentIds
        self.envelope = envelope
        self.pressed = pressed
    }

    /// The same message, attachments and envelope under a NEW `requestId` —
    /// a different send to the server. Only `PendingSend` may ask for one,
    /// after the thread showed the first never arrived.
    func withFreshRequestId() -> TurnRequest {
        TurnRequest(message: message, conversationId: conversationId, attachmentIds: attachmentIds,
                    envelope: envelope, pressed: pressed, requestId: TurnStart.newRequestId())
    }

    func body() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(Wire(message: message, conversationId: conversationId, attachmentIds: attachmentIds, requestId: requestId, envelope: envelope, pressed: pressed ? true : nil))
    }
}

/// How a send's POST came back.
enum TurnStart: Equatable {
    case started(jobId: String)
    /// The same `requestId` is still being accepted. Ask again after the wait.
    case pending(retryAfter: TimeInterval)
    /// The site is between releases or overloaded. Safe to retry: the id makes
    /// a second attempt the same send.
    case unavailable(String)
    /// A refusal that a retry will not change.
    case refused(String)

    private struct Body: Decodable {
        let jobId: String?
        let error: String?
        let pending: Bool?
    }

    static func classify(status: Int, body: Data, retryAfter: String?) -> TurnStart {
        let decoded = try? JSONDecoder().decode(Body.self, from: body)
        switch status {
        case 200..<300:
            if let job = decoded?.jobId, !job.isEmpty { return .started(jobId: job) }
            return .refused(decoded?.error ?? "The server did not start that turn.")
        case 409 where decoded?.pending == true:
            let wait = retryAfter.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? 3
            return .pending(retryAfter: min(max(wait, 1), 10))
        case 502, 503, 504:
            return .unavailable(decoded?.error ?? "The site is not answering just now.")
        default:
            return .refused(decoded?.error ?? "\(status) from the server.")
        }
    }

    /// A send's id: a lowercase UUID, which is what the route's pattern and
    /// the receipts table's `uuid` column accept.
    static func newRequestId() -> String { UUID().uuidString.lowercased() }

    /// Waits before each automatic re-POST of the same send after a network
    /// failure or a 5xx. Short: the reader is watching the spinner, and the
    /// manual "Try again" (same id) covers anything longer.
    static let retryDelays: [TimeInterval] = [1, 3]
    /// How many times a `pending` answer is asked again before the thread is
    /// re-read instead.
    static let pendingTries = 3
}

/// "Try again" on a send the server keeps answering `pending` (409).
///
/// Core's receipt is claimed BEFORE a turn starts, and a claim whose process
/// died stays `pending` for good — so re-sending the same `requestId`, which
/// is what "Try again" does for every other failure, loops forever. The
/// receipts are not exposed and saved messages carry no request id, so the
/// thread is the evidence: re-read it, and if no user row with this message
/// was saved since the first attempt, the turn never started and ONE re-send
/// under a fresh id is safe. If one was saved, the message arrived; nothing is
/// re-sent. After the cap, a plain error and no more "Try again".
enum PendingSend {
    /// Fresh-id re-sends allowed for one message.
    static let freshRetryCap = 1
    /// Clock skew allowed between the phone's first attempt and the server's row.
    static let skew: TimeInterval = 120

    /// A saved message, as much of it as the decision needs.
    struct Row: Equatable {
        let role: String
        let content: String
        let createdAt: String?
    }

    enum Decision: Equatable {
        /// The message is in the thread: it arrived, so do not send it again.
        case arrived
        /// Not in the thread: send it once more as a new request.
        case resend(TurnRequest)
        /// Re-sent already and still stuck: say so plainly and stop.
        case giveUp(String)
    }

    static let giveUpMessage = "That message could not be sent. Copy it and send it again as a new message."

    static func decide(request: TurnRequest, firstTriedAt: Date, freshRetriesUsed: Int, thread: [Row]) -> Decision {
        let wanted = request.message.trimmingCharacters(in: .whitespacesAndNewlines)
        let since = firstTriedAt.addingTimeInterval(-skew)
        let saved = thread.contains { row in
            guard row.role == "user",
                  row.content.trimmingCharacters(in: .whitespacesAndNewlines) == wanted else { return false }
            // A row we cannot date is not taken as proof of anything older,
            // but an identical message with no date still counts as arrived:
            // a duplicate turn is worse than one "check the thread".
            guard let stamp = row.createdAt, let date = parseDate(stamp) else { return true }
            return date >= since
        }
        if saved { return .arrived }
        guard freshRetriesUsed < freshRetryCap else { return .giveUp(giveUpMessage) }
        return .resend(request.withFreshRequestId())
    }

    private static func parseDate(_ text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: text) { return date }
        return ISO8601DateFormatter().date(from: text)
    }
}

/// Why a stream stopped, as far as what to do next is concerned.
enum TurnStreamFailure: Equatable {
    /// The connection dropped, timed out or could not be made.
    case network
    /// It closed without a `done` or `error` frame — a proxy hung up.
    case closedEarly
    /// The server answered (`connected`) and then said nothing for
    /// `TurnStreamResume.silence` seconds. A running job heartbeats every five,
    /// so a job that does this is not running: it finished after its replay
    /// buffer was dropped (a minute after the end), and the stream has nothing
    /// left to send it.
    case silent
    /// The server's answer to the stream request itself.
    case status(Int)
    /// The server no longer holds this job.
    case jobGone
    /// The pairing is gone.
    case expired
    case other(String)
}

/// The resume state of one turn's stream: where it got to, and how many times
/// in a row it has had to reconnect. A value type, owned by `ChatStore`.
struct TurnStreamResume: Equatable {
    /// The waits before each reconnect in a row. Sixty seconds in all —
    /// enough for a tunnel, a lift or twenty seconds of airplane mode.
    static let backoff: [TimeInterval] = [1, 2, 4, 8, 15, 30]
    /// The chat stream session's idle timeout: four missed heartbeats. See
    /// `TurnStreamFailure.silent`.
    static let silence: TimeInterval = 20
    /// Silent connections in a row before the job is taken to be over.
    static let silentLimit = 2

    /// The highest sequence number handled. Sent as `Last-Event-ID`.
    private(set) var lastEventId: Int?
    /// Reconnects in a row with nothing new arriving between them.
    private(set) var attempts = 0
    /// Of those, the ones where the server answered and then said nothing.
    private(set) var silentInARow = 0

    init(lastEventId: Int? = nil) {
        self.lastEventId = lastEventId
    }

    /// Whether a frame is new. A frame without an id (`connected`, the
    /// server's "job not found") is always new; one at or below the resume
    /// point is a replay and is dropped — the second guard, after the server's
    /// own `Last-Event-ID` replay, against an appended token being appended twice.
    ///
    /// Anything new resets the reconnect count: a link that keeps coming back
    /// is not a link that has failed six times.
    mutating func accept(_ id: Int?) -> Bool {
        guard let id else { return true }
        if let last = lastEventId, id <= last { return false }
        lastEventId = id
        attempts = 0
        silentInARow = 0
        return true
    }

    /// Put a frame back, to come again on the next connection.
    mutating func putBack(_ id: Int?) {
        guard let id, id == lastEventId else { return }
        lastEventId = id > 0 ? id - 1 : nil
    }

    enum Next: Equatable {
        case reconnect(after: TimeInterval)
        /// The job is gone: re-read the thread, which holds what was saved.
        case reload
        case expired
        case fail(String)
        /// Out of reconnects. The turn may well still be running; wait for
        /// the app to come back to the foreground (or the screen to reappear)
        /// and try again from the same point.
        case wait
    }

    mutating func next(after failure: TurnStreamFailure) -> Next {
        switch failure {
        case .jobGone, .status(404):
            return .reload
        case .expired, .status(401):
            return .expired
        case .status(let code) where (400..<500).contains(code) && code != 408 && code != 429:
            return .fail("\(code) from the server.")
        case .other(let message):
            return .fail(message)
        case .silent where silentInARow + 1 >= Self.silentLimit:
            silentInARow = 0
            return .reload
        case .network, .closedEarly, .silent, .status:
            if failure == .silent { silentInARow += 1 } else { silentInARow = 0 }
            guard attempts < Self.backoff.count else { return .wait }
            let wait = Self.backoff[attempts]
            attempts += 1
            return .reconnect(after: wait)
        }
    }

    /// A reconnect asked for from outside — the app back in the foreground,
    /// the screen back on top — starts the count again.
    mutating func restart() {
        attempts = 0
        silentInARow = 0
    }

    /// The server's "this job is gone" frame.
    static func isJobGone(type: String, message: String?) -> Bool {
        type == "error" && message?.lowercased() == "job not found"
    }

    /// Frames that say nothing about where the turn has got to. A silent
    /// stream is one with none of anything else.
    static func isKeepalive(_ type: String) -> Bool {
        type == "connected"
    }

    /// The URL loading errors that mean "the network", as opposed to a bug.
    static func isNetwork(domain: String, code: Int) -> Bool {
        guard domain == NSURLErrorDomain else { return false }
        return networkCodes.contains(code)
    }

    private static let networkCodes: Set<Int> = [
        NSURLErrorTimedOut,
        NSURLErrorCannotFindHost,
        NSURLErrorCannotConnectToHost,
        NSURLErrorNetworkConnectionLost,
        NSURLErrorDNSLookupFailed,
        NSURLErrorNotConnectedToInternet,
        NSURLErrorInternationalRoamingOff,
        NSURLErrorCallIsActive,
        NSURLErrorDataNotAllowed,
        NSURLErrorSecureConnectionFailed,
        NSURLErrorCannotLoadFromNetwork,
        NSURLErrorBackgroundSessionWasDisconnected,
    ]
}

/// Questions that may be old ones.
///
/// A phone that was away catches up from the stream: the whole turn after a
/// relaunch, or what it missed from another tab or a pocket. If the turn
/// stopped at a plan or a question and was answered at the desk, that carries
/// the gate AND everything after it — and acting on the gate the moment it
/// arrives would park the turn on a card nobody needs. So a gate is HELD;
/// anything that shows the turn moved on drops it; the ones still held once
/// the stream has gone quiet are the real ones.
///
/// Ones, because a turn's tools run side by side: it can stop at three
/// approvals at once, with another tool's results still arriving behind them.
enum GateHold {
    static let gates: Set<String> = ["plan", "confirm", "clarify", "secret_request", "approval"]
    /// How long a whole turn's replay must be quiet before a held gate is
    /// believed.
    static let settle: TimeInterval = 1.2
    /// The same, for a turn the phone was following: too short to notice on a
    /// question asked just now, and longer than an answer takes to follow the
    /// question it is for when both are old.
    static let pause: TimeInterval = 0.3

    /// The questions met and not seen answered, oldest first, after one more
    /// frame. PURE.
    static func waiting(_ held: [ActiveTurnProbe.OpenGate], after frame: [String: Any], question: ActiveTurnProbe.OpenGate? = nil) -> [ActiveTurnProbe.OpenGate] {
        guard let question else { return held.filter { !isPast(frame, card: $0.card) } }
        // Said twice for one card, it is one question.
        return held.filter { $0.card == nil || $0.card != question.card } + [question]
    }

    /// jkai writing again: every tool it asked for has come back, so whatever
    /// was being asked has been answered.
    private static let onward: Set<String> = ["token", "thinking", "replace_bubble", "done", "error"]
    /// An answer going by, and what in it says which card it was for.
    private static let answers = ["plan_ack": "planId", "confirm_ack": "confirmId", "clarify_ack": "clarifyId", "secret_ack": "requestId"]
    /// The same, in the question itself.
    private static let cards = ["plan": "planId", "confirm": "confirmId", "clarify": "clarifyId", "secret_request": "requestId"]

    /// Which card a question's frame puts up, as its answer names it. PURE.
    static func card(_ frame: [String: Any]) -> String? {
        (frame["type"] as? String).flatMap { cards[$0] }.flatMap { frame[$0] as? String }
    }

    /// Whether a frame shows the turn is past the card on screen. Tools run
    /// side by side, so a good deal can arrive beside a card that still waits:
    /// a tile, another tool's result, the answer to a different question. PURE.
    static func isPast(_ frame: [String: Any], card: String?) -> Bool {
        guard let type = frame["type"] as? String else { return false }
        if onward.contains(type) { return true }
        guard let key = answers[type] else { return false }
        return card == nil || frame[key] as? String == card
    }
}

// MARK: - The turn in flight, across a relaunch

/// The phone's own turns that were still running, by thread.
///
/// Written when a turn starts, cleared when it ends. If the app is killed in
/// between, the thread finds the job id here on its next open and picks the
/// turn up again — or, if the server has let it go, simply re-reads the
/// thread. A read that finds nothing, or a value that is not what this wrote,
/// is an empty map: losing this costs a reload, never a crash.
struct ActiveTurns {
    struct Entry: Codable, Equatable {
        let jobId: String
        let startedAt: Date
    }

    static let key = "chat-active-turns"
    /// Past this the server has certainly ended the job (its longest cap is
    /// the 45-minute delegation limit).
    static let maxAge: TimeInterval = 50 * 60

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func entry(for conversationId: String, now: Date = Date()) -> Entry? {
        guard let entry = all()[conversationId] else { return nil }
        guard now.timeIntervalSince(entry.startedAt) < Self.maxAge else {
            clear(conversationId)
            return nil
        }
        return entry
    }

    func record(_ jobId: String, for conversationId: String, at now: Date = Date()) {
        var map = all().filter { now.timeIntervalSince($0.value.startedAt) < Self.maxAge }
        map[conversationId] = Entry(jobId: jobId, startedAt: now)
        save(map)
    }

    /// `jobId`: only if it is still that job — a newer turn in the same
    /// thread must not be forgotten because an older one finished.
    func clear(_ conversationId: String, jobId: String? = nil) {
        var map = all()
        guard let current = map[conversationId] else { return }
        if let jobId, current.jobId != jobId { return }
        map[conversationId] = nil
        save(map)
    }

    private func all() -> [String: Entry] {
        guard let data = defaults.data(forKey: Self.key),
              let map = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return map
    }

    private func save(_ map: [String: Entry]) {
        if map.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

// MARK: - A turn running anywhere

/// What the server says it can do for the phone (`features` on `/chat/active`).
/// A server that predates them sends none, which is all three off: the app
/// then behaves exactly as it did before them.
struct JkaiFeatures: Equatable, Codable {
    /// `POST /chat/presence` is read: an open phone suppresses the WhatsApp
    /// nudge at a gate, so the stream may stay open there.
    var presence = false
    /// `GET /api/jkai/events?scope=me` exists.
    var events = false
    /// Turns are recorded durably: a restart reports `interrupted`, not nothing.
    var durable = false

    static let off = JkaiFeatures()

    init(presence: Bool = false, events: Bool = false, durable: Bool = false) {
        self.presence = presence
        self.events = events
        self.durable = durable
    }

    /// From a decoded JSON object; anything but `true` is off.
    init(_ json: Any?) {
        let object = json as? [String: Any] ?? [:]
        presence = object["presence"] as? Bool ?? false
        events = object["events"] as? Bool ?? false
        durable = object["durable"] as? Bool ?? false
    }
}

/// `GET /api/workflows/orchestrator/chat/active?conversationId=<id>`: the
/// thread's turn as the server holds it, wherever it was started.
///
/// Read with `JSONSerialization`, not `Decodable`, for the same reason the desk
/// decodes tolerantly: an older server sends only `{ jobId }`, and the gate's
/// payload is the gate's own stream frame, whatever shape that has.
struct ActiveTurnProbe: Equatable {
    struct Turn: Equatable {
        let jobId: String
        /// `running`, `gated`, `done`, `error`, `interrupted` or `cancelled`.
        let status: String
        let phase: String?
        let lastSeq: Int?
        let partialText: String
        let error: String?
        let surface: String?
        /// Whether the slot that answered holds the job and so can stream it.
        /// `false` is a turn on the other slot: running, but not this
        /// answer's to attach to. Nil on an older server, which offered
        /// `jobId` only for a job it could stream anyway.
        var held: Bool? = nil

        var isLive: Bool { status == "running" || status == "gated" }

        /// Where a stream picks up: `lastSeq` is the id of the last frame
        /// already sent, and the route reads `Last-Event-ID: n` as "from
        /// n + 1", so it is sent as it is. `-1` (nothing sent yet) is nil:
        /// a full replay, with no header.
        var resumePoint: Int? {
            guard let lastSeq, lastSeq >= 0 else { return nil }
            return lastSeq
        }
    }

    struct OpenGate: Equatable {
        /// `plan`, `clarify`, `confirm`, `secret_request` or `approval`.
        let kind: String
        let id: String
        /// The gate's original stream frame, as JSON bytes, with its `type`.
        let payload: Data
        /// Its place in the stream. Nil from an older server.
        var seq: Int? = nil

        /// Which card it puts up, as its answer names it.
        var card: String? { GateHold.card(frame) }

        /// The frame as the stream would have sent it. A payload missing its
        /// `type` gets the gate's kind, so it lands on the right card.
        var frame: [String: Any] {
            var json = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] ?? [:]
            if json["type"] as? String == nil { json["type"] = kind }
            return json
        }
    }

    /// Set only while a turn is running or waiting on a gate AND the slot
    /// that answered holds it: an invitation to stream it.
    let jobId: String?
    /// The latest turn on the thread, finished or not. Nil on an older server.
    let turn: Turn?
    /// The latest question the turn is stopped at. Nil for a member, and on
    /// an older server.
    let openGate: OpenGate?
    /// Every one of them, oldest first: a turn's tools run side by side, so
    /// "add these three to my calendar" stops at three.
    var openGates: [OpenGate] = []
    /// Whether `openGates` is all of them. An older server names the latest.
    var listsAll = false
    let features: JkaiFeatures

    static func read(_ data: Data) -> ActiveTurnProbe? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        let jobId = (json["jobId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        var turn: Turn?
        if let t = json["turn"] as? [String: Any], let job = t["jobId"] as? String, let status = t["status"] as? String {
            turn = Turn(
                jobId: job,
                status: status,
                phase: t["phase"] as? String,
                lastSeq: (t["lastSeq"] as? NSNumber)?.intValue,
                partialText: t["partialText"] as? String ?? "",
                error: t["error"] as? String,
                surface: t["surface"] as? String,
                held: t["held"] as? Bool
            )
        }
        let latest = (json["openGate"] as? [String: Any]).flatMap(Self.gate)
        let all = (json["openGates"] as? [[String: Any]])?.compactMap(Self.gate)
        return ActiveTurnProbe(jobId: jobId, turn: turn, openGate: latest, openGates: all ?? [latest].compactMap { $0 },
                               listsAll: all != nil, features: JkaiFeatures(json["features"]))
    }

    private static func gate(_ g: [String: Any]) -> OpenGate? {
        guard let kind = g["kind"] as? String, GateHold.gates.contains(kind) else { return nil }
        let payload = (g["payload"] as? [String: Any]).flatMap {
            JSONSerialization.isValidJSONObject($0) ? try? JSONSerialization.data(withJSONObject: $0) : nil
        } ?? Data("{}".utf8)
        return OpenGate(kind: kind, id: g["id"] as? String ?? "", payload: payload, seq: (g["seq"] as? NSNumber)?.intValue)
    }

    /// The job to attach to, if one is running. An older server's bare
    /// `{ jobId }` counts; a `turn` that says it has ended does not, even if
    /// the two disagree for a moment while it ends.
    var liveJob: String? {
        guard let jobId else { return nil }
        if let turn, turn.jobId == jobId, !turn.isLive { return nil }
        return jobId
    }

    /// A turn that is running, but on a slot that did not answer: no `jobId`
    /// to stream, `turn.held == false`. The thread shows it running and asks
    /// again until it ends or a slot that holds it answers.
    var runningElsewhere: Turn? {
        guard liveJob == nil, let turn, turn.isLive, turn.held == false else { return nil }
        return turn
    }

    /// Whether the thread has a turn running anywhere: its row's dot.
    var isRunning: Bool { liveJob != nil || runningElsewhere != nil }
}

/// A turn running in another session, as an open thread shows it.
struct ElsewhereTurn: Equatable {
    /// `running` or `gated`.
    let status: String
    let partialText: String

    /// The thread's quiet status line, as the web words it.
    var line: String {
        status == "gated"
            ? "Waiting on you in another session — the reply lands here when it finishes."
            : "Still working in another session — the reply lands here when it finishes."
    }
}

/// How often an open thread re-asks `/chat/active` about a turn running in
/// another session (`ActiveTurnProbe.runningElsewhere`), which it cannot
/// stream. A few seconds at first, as the web does, then less often for a long
/// turn. Only while the thread is on screen in the foreground.
struct ElsewherePoll: Equatable {
    static let delays: [TimeInterval] = [3, 4, 6, 10, 15]
    private(set) var asked = 0

    /// The wait before the next ask; the last delay repeats.
    mutating func next() -> TimeInterval {
        let wait = Self.delays[min(asked, Self.delays.count - 1)]
        asked += 1
        return wait
    }
}

/// `GET /api/workflows/orchestrator/chat/active` with no thread: every turn
/// this person has running, for the thread list's dots.
struct ActiveTurnList: Equatable {
    /// conversationId → status.
    let running: [String: String]
    let features: JkaiFeatures

    static func read(_ data: Data) -> ActiveTurnList? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var running: [String: String] = [:]
        for job in json["jobs"] as? [[String: Any]] ?? [] {
            guard let conversation = job["conversationId"] as? String, !conversation.isEmpty else { continue }
            let status = job["status"] as? String ?? "running"
            if status == "running" || status == "gated" { running[conversation] = status }
        }
        return ActiveTurnList(running: running, features: JkaiFeatures(json["features"]))
    }
}

/// What an open thread does with the server's answer about its turn.
///
/// The server's answer wins over the phone's own `ActiveTurns` hint: the hint
/// knows only turns THIS phone started, and only that they were running when
/// the app went away.
enum TurnRejoin: Equatable {
    case nothing
    /// A turn is running (from the web, from another phone, from this one
    /// before a relaunch): a fresh live bubble and a full replay from the
    /// first frame, with `gate` shown at once if the server has one open.
    case attach(jobId: String, gate: String?, partialText: String)
    /// A turn is running in another session (the other slot holds it): show
    /// that it is, with what it has said so far, and ask again later. Never
    /// streamed from here — that slot's stream would 404 this one.
    case elsewhere(status: String, partialText: String)
    /// The phone is showing a gate card for this job, and the server says it
    /// is no longer waiting on it (answered at the desk): carry on streaming
    /// from where the phone stopped.
    case carryOn(jobId: String)
    /// Nothing is running, but the phone thought something was (a hint, a
    /// card still up, or a turn shown running elsewhere): re-read the thread, which holds what the turn saved.
    /// An interrupted turn's partial reply is a row in it — never an error.
    case reload

    /// What the phone itself has going on.
    struct Local: Equatable {
        /// A send or a stream in flight. Nothing is decided over one.
        var busy = false
        /// The job the store is holding (streaming, waiting, or at a gate).
        var jobId: String?
        /// A plan, question or desk card is on screen.
        var gateShown = false
        /// `ActiveTurns`' job for this thread, if any.
        var hint: String?
        /// The thread is showing a turn running in another session.
        var elsewhere = false
    }

    static func decide(_ probe: ActiveTurnProbe, local: Local) -> TurnRejoin {
        guard !local.busy else { return .nothing }
        if let job = probe.liveJob {
            if local.jobId == job && local.gateShown {
                let stillWaiting = probe.openGate != nil || probe.turn?.status == "gated"
                return stillWaiting ? .nothing : .carryOn(jobId: job)
            }
            let partial = probe.turn?.jobId == job ? probe.turn?.partialText ?? "" : ""
            return .attach(jobId: job, gate: probe.openGate?.kind, partialText: partial)
        }
        if let turn = probe.runningElsewhere {
            return .elsewhere(status: turn.status, partialText: turn.partialText)
        }
        if local.gateShown || local.hint != nil || local.elsewhere { return .reload }
        return .nothing
    }

    // MARK: A turn stopped at several questions

    /// Which of them goes first: the one whose notification was pressed, then
    /// the oldest that this phone can answer. One only the desk can answer
    /// never stands in front of those. PURE.
    static func first(_ open: [ActiveTurnProbe.OpenGate], pressed: String?) -> ActiveTurnProbe.OpenGate? {
        let mine = open.filter { $0.card != nil }
        return mine.first { $0.card == pressed } ?? mine.first ?? open.first
    }

    /// The questions still to be asked that the stream has gone by, and will
    /// not say again. `behind` is what the phone knows of; the server's list,
    /// if it gave one, also knows what has been answered elsewhere. One asked
    /// since is left to the stream, which brings what jkai wrote before it as
    /// well. PURE.
    static func unasked(_ behind: [ActiveTurnProbe.OpenGate], _ probe: ActiveTurnProbe?, jobId: String, place: Int?,
                        answered: (String) -> Bool) -> [ActiveTurnProbe.OpenGate] {
        var open = behind
        if let probe {
            // Over, or not this answer's to say.
            guard probe.liveJob == jobId else { return [] }
            if probe.listsAll { open = probe.openGates.filter { ($0.seq ?? .max) <= (place ?? -1) } }
        }
        return open.filter { gate in !(gate.card.map(answered) ?? false) }
    }

    /// Whether the card on screen has been answered somewhere: this turn is
    /// still running, and the server's list of what it waits on is without
    /// it. An older server cannot say. PURE.
    static func isStale(_ card: String, _ probe: ActiveTurnProbe, jobId: String) -> Bool {
        probe.liveJob == jobId && probe.listsAll && !probe.openGates.contains { $0.card == card }
    }
}
