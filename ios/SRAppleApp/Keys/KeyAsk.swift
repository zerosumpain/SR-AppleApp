import Foundation

/// A private form: what a key or a password is wanted for, and the boxes to
/// type it into.
///
/// One shape for every place that asks: a jkai turn that stopped for a key, a
/// connection that dropped, and the Waiting on you list. The site writes all of
/// it (`KeyForm` in SR-Main's `key-form.ts`), and builds it again from its own
/// record before it stores anything, so an answer can fill boxes in and do
/// nothing else.
///
/// Nothing here can hold a stored key: `Field.value` only ever starts a box off
/// with an address jkai suggested.
///
/// Foundation only: the Linux harness compiles and tests it.
struct KeyAsk: Codable, Identifiable, Hashable {
    struct Field: Codable, Hashable {
        /// What the answer calls this box.
        let name: String
        let label: String
        /// Masked while it is typed.
        let secret: Bool
        /// Where to find it, or what to do.
        var hint: String? = nil
        /// Blank is allowed.
        var optional: Bool? = nil
        var value: String? = nil
    }

    let id: String
    let title: String
    /// Why it is wanted. On a jkai request this is jkai's own sentence, so it
    /// is shown as something jkai said and never as an instruction.
    var why: String? = nil
    /// The host or service the key is for.
    var `where`: String? = nil
    let fields: [Field]
    var note: String? = nil
    /// The page these values come from.
    var link: String? = nil
    /// The turn that is waiting, and which of its questions this is.
    var jobId: String? = nil
    var requestId: String? = nil
    /// Or the connection this repairs.
    var connection: String? = nil

    /// Whether jkai is waiting on this, and can be told no.
    var isRequest: Bool { connection == nil && jobId != nil && requestId != nil }

    /// Whether this only changes where a stored key may go: there is no box for
    /// a secret, and the key is neither shown nor replaced.
    var changesReach: Bool { !fields.contains { $0.secret } }

    /// What Face ID says yes to, beside `signedAs`. Nil for a form that names
    /// neither a turn nor a connection, which nothing could answer.
    var subject: String? {
        if let connection { return connection.isEmpty ? nil : connection }
        guard let jobId, let requestId, !jobId.isEmpty, !requestId.isEmpty else { return nil }
        return "\(jobId):\(requestId)"
    }

    /// The action in the signed statement (`PresenceStatement`).
    static let signedAs = "key"

    /// The page to open for "Where do I find this?".
    var page: URL? {
        guard let link, let url = URL(string: link), url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }

    /// What the boxes start with: a suggested address, and never a secret.
    var starting: [String: String] {
        fields.reduce(into: [:]) { boxes, field in
            if !field.secret, let value = field.value { boxes[field.name] = value }
        }
    }

    /// What is sent: the boxes this form has, trimmed, less the empty ones.
    func filled(_ typed: [String: String]) -> [String: String] {
        fields.reduce(into: [:]) { boxes, field in
            let value = (typed[field.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { boxes[field.name] = value }
        }
    }

    /// Whether every box that has to be filled in is. The site checks again.
    func isReady(_ typed: [String: String]) -> Bool {
        let given = filled(typed)
        return fields.allSatisfy { $0.optional == true || given[$0.name] != nil }
    }
}

extension KeyAsk {
    /// The form in a `secret_request` frame. Nil from a site that does not send
    /// one yet, or one this build cannot read or could not answer: the thread
    /// shows its "Needs the website" card for those.
    init?(frame json: [String: Any]) {
        guard let form = json["form"] as? [String: Any], JSONSerialization.isValidJSONObject(form),
              let data = try? JSONSerialization.data(withJSONObject: form),
              let ask = try? JSONDecoder().decode(KeyAsk.self, from: data),
              ask.isRequest, ask.subject != nil else { return nil }
        self = ask
    }
}

/// How the private form was left.
enum KeyOutcome: Equatable {
    /// Stored, with what the site said about it. The form has already shown it.
    case saved(String)
    /// jkai was told no, and carries on without.
    case refused
    /// Closed. Whatever was waiting still is.
    case cancelled

    /// How long the site's sentence stays up before the form closes itself:
    /// time to read it, and never so short that it only flashes.
    static func readingTime(_ said: String) -> TimeInterval {
        min(7, max(1.6, Double(said.count) * 0.065))
    }
}

/// What goes back to `POST /api/native/keys`: the boxes and the signature Face
/// ID opened, or a no with neither.
///
/// Made as it is sent and kept nowhere.
struct KeyAnswer: Encodable, Equatable {
    var jobId: String? = nil
    var requestId: String? = nil
    var connection: String? = nil
    var fields: [String: String]? = nil
    var refuse: Bool? = nil
    var presence: PresenceProof? = nil

    static func saving(_ ask: KeyAsk, _ typed: [String: String], _ proof: PresenceProof) -> KeyAnswer {
        var answer = named(ask)
        answer.fields = ask.filled(typed)
        answer.presence = proof
        return answer
    }

    /// Stopping something is always safe, so a no carries no signature.
    static func refusing(_ ask: KeyAsk) -> KeyAnswer {
        var answer = named(ask)
        answer.refuse = true
        return answer
    }

    private static func named(_ ask: KeyAsk) -> KeyAnswer {
        ask.connection.map { KeyAnswer(connection: $0) } ?? KeyAnswer(jobId: ask.jobId, requestId: ask.requestId)
    }
}

/// "jkai needs a key", tapped: its thread, and the form to open over it.
///
/// Nil on a phone that hides notification details, which is sent only the
/// thread. The card is there, and opens the same form.
struct KeyLink: Equatable {
    let requestId: String
    /// The turn that asked.
    let jobId: String?
    /// Nil for a turn with no thread.
    let conversationId: String?

    init?(userInfo: [AnyHashable: Any]) {
        guard userInfo["gate"] as? String == "secret",
              let request = userInfo["requestId"] as? String, !request.isEmpty else { return nil }
        requestId = request
        jobId = userInfo["jobId"] as? String
        conversationId = ChatLink.conversationId(userInfo: userInfo)
    }
}

/// How a dropped connection is really repaired, as the site worked it out
/// (`fixFor` in SR-Main): a new key typed in here, the one page that can do it,
/// or only a sentence, where there is nothing to press.
///
/// A form this build cannot read fails the whole of it, and the row falls back
/// to the page on the site, as it did before there were forms.
struct ConnectionRepair: Codable, Hashable {
    struct Page: Codable, Hashable {
        let url: String
        let label: String
    }

    var form: KeyAsk? = nil
    var web: Page? = nil
    /// What to do, or why there is nothing to press.
    var note: String? = nil
}
