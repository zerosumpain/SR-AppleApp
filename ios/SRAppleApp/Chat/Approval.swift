import Foundation

/// A card the site shows before jkai does something that asks first: send an
/// email, unlock a door, start a build.
///
/// The site writes the words (`approval-card.ts` in SR-Jkai-Core) from what the
/// tool will act on, and shows everything: this only lays them out. An older
/// site sends no `card`, and then its one-line prompt stands in.
///
/// Foundation only: the Linux harness compiles and tests it.
struct ApprovalGate: Hashable {
    struct Row: Hashable, Decodable {
        let label: String
        let value: String

        /// Whether the value reads better under its label than beside it.
        var isLong: Bool { value.count > 26 || label.count + value.count > 38 || value.contains("\n") }
    }

    let confirmId: String
    /// The question: "Send this email?"
    let title: String
    let rows: [Row]
    /// What the rows cannot say: "This cannot be undone."
    let note: String?

    init?(_ json: [String: Any]) {
        guard let id = json["confirmId"] as? String, !id.isEmpty else { return nil }
        confirmId = id
        let prompt = Self.words(json["prompt"])
        guard let card = json["card"] as? [String: Any], let asked = Self.words(card["title"]) else {
            title = "jkai needs a yes or no"
            rows = []
            note = prompt
            return
        }
        title = asked
        rows = (card["rows"] as? [[String: Any]] ?? []).compactMap { row in
            guard let label = Self.words(row["label"]), let value = Self.words(row["value"]) else { return nil }
            return Row(label: label, value: value)
        }
        note = Self.words(card["note"])
    }

    private static func words(_ value: Any?) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

/// Approve, pressed on a notification.
///
/// The button opens the app: iOS lets nothing ask for Face ID from behind a
/// notification, and without it the site would not believe the yes. So the
/// press is carried to the card and, if the notification had said everything
/// the card does (`whole`), Face ID is asked for as soon as the card is up.
/// Anything longer, or hidden by this phone's settings, is read first.
struct ApproveLink: Equatable {
    let jobId: String
    let confirmId: String
    /// The thread the turn is on. Nil for a turn with no thread.
    let conversationId: String?
    let atOnce: Bool

    init?(userInfo: [AnyHashable: Any]) {
        guard userInfo["gate"] as? String == "confirm",
              let job = userInfo["jobId"] as? String, !job.isEmpty,
              let card = userInfo["confirmId"] as? String, !card.isEmpty else { return nil }
        jobId = job
        confirmId = card
        conversationId = ChatLink.conversationId(userInfo: userInfo)
        atOnce = userInfo["whole"] as? String == "1" && userInfo["hidden"] == nil
    }
}

/// The press, between the notification and the card it is for.
///
/// Good for one card, once, and only for as long as somebody would still be
/// waiting for it: a card met an hour later is a new question.
struct ApprovalArrival: Equatable {
    static let goodFor: TimeInterval = 90

    private(set) var link: ApproveLink?
    /// The card it was for, whether or not Face ID is asked for at once.
    private var card: String?
    private var at = Date.distantPast

    mutating func arrived(_ link: ApproveLink, now: Date = Date()) {
        self.link = link.atOnce ? link : nil
        card = link.confirmId
        at = now
    }

    /// The notification itself was tapped, not a button on it: its card goes
    /// up first, and nothing is answered for anybody.
    mutating func tapped(_ card: String, now: Date = Date()) {
        link = nil
        self.card = card
        at = now
    }

    /// The card to put up before any other the turn is waiting on. Left as it
    /// is: it only says which comes first.
    func pressed(now: Date = Date()) -> String? {
        now.timeIntervalSince(at) < Self.goodFor && now >= at ? card : nil
    }

    /// Whether this card is the one that was approved, taking the press.
    mutating func take(_ confirmId: String, now: Date = Date()) -> Bool {
        guard let link, link.confirmId == confirmId else { return false }
        self.link = nil
        return now.timeIntervalSince(at) < Self.goodFor && now >= at
    }
}
