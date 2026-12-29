import Foundation
import UserNotifications

/// The buttons on a raised alert — which is also what an Apple Watch shows.
///
/// ## Why this is the first watch feature, and needs no watch app
///
/// iOS forwards a local notification to the Watch whenever the phone is locked
/// and the Watch is on a wrist, and it brings the notification's category
/// actions with it. A button whose action runs in the BACKGROUND is handed back
/// to this app on the phone, which is woken to handle it; nothing on the Watch
/// has to exist. So every alert this app already raises gains wrist buttons for
/// the price of registering a category — no second target, no second
/// provisioning profile. See `docs/WATCH.md` for what a real watch app adds and
/// what it costs.
///
/// ## Two categories, not one per site category
///
/// `UNNotificationCategory` is matched by identifier, and the site's categories
/// are open-ended — a producer can start sending "garden" tomorrow, and an
/// identifier nobody registered raises a notification with no buttons at all.
/// So the notification carries one of two FIXED identifiers and the site's own
/// category travels in `userInfo`, where the tap handler reads it.
///
/// ## Why only one action opens the app
///
/// A `.foreground` action means "unlock the phone and bring the app up", which
/// from a wrist is a request the Watch can only pass on, not honour. So every
/// button does its whole job in the background and works the same from the
/// Watch as from a lock-screen banner, except Approve on a confirmation.
/// Opening the app stays the default tap, as before.
///
/// ## Answering a stalled chat turn
///
/// A jkai turn that stops at a plan, a confirmation or a single question is
/// PUSHED (SR-Main's dispatcher, `sr.gate.<gate>`) with the ids its answer
/// needs. Reject, Reply and a plan's Approve send the same `PATCH …/chat?jobId=`
/// the chat screen sends (`GateAnswer`). A plan's Approve and Reply are
/// `.authenticationRequired`: neither is for somebody else holding the phone.
/// Reject is not — stopping something is always safe.
///
/// Approving a CONFIRMATION is different: it sends, deletes, unlocks or spends,
/// and the site takes that yes only with a signature Face ID opened
/// (`Presence`). iOS shows no Face ID prompt from behind a notification, so the
/// button opens the app on the card and asks there (`ApproveLink`).
enum AlertActions {
    /// Every alert but a lapsed connection.
    static let alertCategory = "sr.alert"
    /// A lapsed connection. Registered with NO buttons: the fix is a sign-in in
    /// a browser or a password typed into the app, a wrist can do neither, and
    /// clearing it would hide the one alert that means something has stopped
    /// working.
    static let connectionsCategory = "sr.connections"

    /// Mark this alert read on the site, as opening it on the phone does
    /// (`AlertStore.markRead`).
    static let read = "sr.alert.read"
    /// Take this alert off the Today card. Local — see `AlertStore.clearedFromToday`.
    static let clear = "sr.alert.clear"

    /// A chat turn waiting on a confirmation (a destructive tool).
    static let confirmCategory = "sr.gate.confirm"
    /// A chat turn waiting on its plan being approved.
    static let planCategory = "sr.gate.plan"
    /// A chat turn waiting on the answer to one question.
    static let clarifyCategory = "sr.gate.clarify"
    static let approve = "sr.gate.approve"
    static let reject = "sr.gate.reject"
    static let reply = "sr.gate.reply"

    /// "msg family": a family member's message (SR-Main pushes it with this
    /// category and its `messageId`). Answered from the banner or the wrist
    /// with an emoji or a line, in the background — POST …/messages/:id/replies.
    static let familyMessageCategory = "family-msg"
    /// The emoji buttons, by action id. Four, so all of them fit on a wrist.
    static let familyReactions: [(id: String, emoji: String)] = [
        ("sr.msg.up", "👍"), ("sr.msg.down", "👎"), ("sr.msg.love", "❤️"), ("sr.msg.laugh", "😂"),
    ]
    static let familyReply = "sr.msg.reply"

    static var categories: Set<UNNotificationCategory> {
        [
            UNNotificationCategory(
                identifier: alertCategory,
                actions: [
                    UNNotificationAction(identifier: read, title: "Mark read", options: []),
                    UNNotificationAction(identifier: clear, title: "Clear from Today", options: []),
                ],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: connectionsCategory,
                actions: [],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: confirmCategory,
                actions: [
                    UNNotificationAction(identifier: approve, title: "Approve", options: [.foreground, .authenticationRequired]),
                    UNNotificationAction(identifier: reject, title: "Reject", options: [.destructive]),
                ],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: planCategory,
                actions: [
                    UNNotificationAction(identifier: approve, title: "Approve plan", options: [.authenticationRequired]),
                    UNNotificationAction(identifier: reject, title: "Reject", options: [.destructive]),
                ],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: familyMessageCategory,
                // An emoji is harmless from a locked phone; a line of text in
                // somebody's name is not, so Reply asks for the passcode.
                actions: familyReactions.map { UNNotificationAction(identifier: $0.id, title: $0.emoji, options: []) } + [
                    UNTextInputNotificationAction(
                        identifier: familyReply, title: "Reply", options: [.authenticationRequired],
                        textInputButtonTitle: "Send", textInputPlaceholder: "Reply to the family"
                    ),
                ],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: clarifyCategory,
                actions: [
                    UNTextInputNotificationAction(
                        identifier: reply, title: "Reply", options: [.authenticationRequired],
                        textInputButtonTitle: "Send", textInputPlaceholder: "Your answer"
                    ),
                ],
                intentIdentifiers: [],
                options: []
            ),
            tripStep(TripStepPress.nextCategory, [directions] + TripNextStep.buttons.map(stayLonger)),
            tripStep(TripStepPress.ideaCategory, [useIdea, directions] + TripNextStep.buttons.prefix(2).map(stayLonger)),
            tripStep(TripStepPress.changedCategory, [useIdea] + TripNextStep.buttons.prefix(2).map(stayLonger)),
        ]
    }

    // A trip day's next step (`TripNextReminders`). How long to stay is the
    // button, so putting the reminder off is one press from a lock screen or
    // a wrist. Directions opens the app: a map is no use behind it.
    private static func tripStep(_ identifier: String, _ actions: [UNNotificationAction]) -> UNNotificationCategory {
        UNNotificationCategory(identifier: identifier, actions: actions, intentIdentifiers: [], options: [])
    }

    private static var directions: UNNotificationAction {
        UNNotificationAction(identifier: TripStepPress.go, title: "Directions", options: [.foreground])
    }

    /// It changes the family's plan, so not from a locked phone in another hand.
    private static var useIdea: UNNotificationAction {
        UNNotificationAction(identifier: TripStepPress.use, title: "Go with the idea", options: [.authenticationRequired])
    }

    private static func stayLonger(_ minutes: Double) -> UNNotificationAction {
        UNNotificationAction(identifier: TripStepPress.stay(minutes), title: minutes == 60 ? "Stay 1 hour" : "Stay \(Int(minutes)) min", options: [])
    }

    /// Which of the two a raised alert wears.
    static func categoryIdentifier(for alert: SiteAlert) -> String {
        alert.isConnections ? connectionsCategory : alertCategory
    }

    /// What a response asked for.
    enum Outcome: Equatable {
        /// The notification itself was tapped: go to the tab owning `category`.
        case open(category: String)
        case openCommission(id: String)
        /// Mark this alert read on the site.
        case read(id: String)
        /// Take this alert off the Today card.
        case clear(id: String)
        /// Answer a stalled chat turn.
        case answer(GateAnswer)
        /// Say yes to something jkai wants to do: open its card, and Face ID.
        case approve(ApproveLink)
        /// "jkai needs a key", tapped: its thread, and the private form.
        case key(KeyLink)
        /// Reply to a family message with an emoji or a line of text.
        case familyReply(messageId: String, body: String)
        /// v8: answer a trip question from one of its buttons
        /// (`TripQuestionPushes`).
        case tripAnswer(TripQuestionPushes.Answer)
        /// A trip notification tapped: its day, or its planning home at a
        /// question. Never the alerts inbox, which holds no trip alert.
        case openTrip(TripLink)
        /// Directions, staying longer, or the idea, from a trip day's
        /// next-step reminder.
        case tripStep(TripStepPress)
        /// A button pressed on a notification that carries no id. Every alert
        /// this app raises has one, so this is a guard, and it must not open
        /// the app: the button promised to stay in the background.
        case ignore
    }

    /// Decide what a response means. Pure, so the routing is testable without a
    /// notification centre — which a simulator test cannot drive.
    ///
    /// The site's category is read from `userInfo` first. Every producer puts
    /// it there (alerts, household, games, the personal-health connection
    /// check, which sets no identifier at all), and a notification raised
    /// before these categories existed carries it as its identifier instead,
    /// so that is the fallback.
    static func outcome(action: String, categoryIdentifier: String, userInfo: [AnyHashable: Any], text: String? = nil) -> Outcome {
        // A trip question first: its buttons' identifiers are the answers'
        // own ids, which mean nothing to the switch below.
        if let trip = TripQuestionPushes.response(action: action, categoryIdentifier: categoryIdentifier, userInfo: userInfo) {
            switch trip {
            case .answer(let answer): return .tripAnswer(answer)
            case .open(let link): return .openTrip(link)
            case .ignore: return .ignore
            }
        }
        if TripStepPress.isPress(action) {
            return TripStepPress(action: action, userInfo: userInfo).map(Outcome.tripStep) ?? .ignore
        }
        let category = userInfo["category"] as? String ?? categoryIdentifier
        let id = userInfo["id"] as? String
        if let reaction = familyReactions.first(where: { $0.id == action }) {
            guard let messageId = userInfo["messageId"] as? String, !messageId.isEmpty else { return .ignore }
            return .familyReply(messageId: messageId, body: reaction.emoji)
        }
        switch action {
        case familyReply:
            let body = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let messageId = userInfo["messageId"] as? String, !messageId.isEmpty, !body.isEmpty else { return .ignore }
            return .familyReply(messageId: messageId, body: body)
        case approve where (userInfo["gate"] as? String) == "confirm":
            // The app is on its way up either way, so a press that names no
            // card opens Chat rather than nothing.
            return ApproveLink(userInfo: userInfo).map(Outcome.approve) ?? .open(category: category)
        case approve, reject, reply:
            guard let answer = GateAnswer(action: action, userInfo: userInfo, text: text) else { return .ignore }
            return .answer(answer)
        case read:
            guard let id else { return .ignore }
            return .read(id: id)
        case clear:
            guard let id else { return .ignore }
            return .clear(id: id)
        default:
            if let commissionId = userInfo["commissionId"] as? String, UUID(uuidString: commissionId) != nil {
                return .openCommission(id: commissionId)
            }
            if let key = KeyLink(userInfo: userInfo) { return .key(key) }
            // "Off the plan?", "A booking is at risk", a booking nudge, a
            // family suggestion: the day it names, or the trip.
            if category == TripLink.category {
                return .openTrip(TripLink.from(userInfo: userInfo))
            }
            return .open(category: category)
        }
    }
}

/// One answer to a stalled chat turn, from a notification button.
///
/// Built from the push's `userInfo` (`gate`, `jobId` and the gate's own id),
/// never from anything the app remembers: the turn may have been started on
/// the website, and the push is the only thing that knows its ids.
struct GateAnswer: Equatable {
    enum Kind: Equatable {
        case confirm(id: String, approved: Bool)
        case plan(id: String, approved: Bool)
        case clarify(id: String, questionId: String, text: String)
    }

    let jobId: String
    let kind: Kind

    init(jobId: String, kind: Kind) {
        self.jobId = jobId
        self.kind = kind
    }

    /// Nil for a response that cannot be answered: a missing id, a gate this
    /// build does not know, an empty reply.
    init?(action: String, userInfo: [AnyHashable: Any], text: String?) {
        guard let gate = userInfo["gate"] as? String,
              let job = userInfo["jobId"] as? String, !job.isEmpty else { return nil }
        switch (action, gate) {
        case (AlertActions.reject, "confirm"):
            // Only ever a no: a yes needs Face ID (`ApproveLink`).
            guard let id = userInfo["confirmId"] as? String else { return nil }
            self.init(jobId: job, kind: .confirm(id: id, approved: false))
        case (AlertActions.approve, "plan"), (AlertActions.reject, "plan"):
            guard let id = userInfo["planId"] as? String else { return nil }
            self.init(jobId: job, kind: .plan(id: id, approved: action == AlertActions.approve))
        case (AlertActions.reply, "clarify"):
            let answer = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let id = userInfo["clarifyId"] as? String,
                  let question = userInfo["questionId"] as? String, !answer.isEmpty else { return nil }
            self.init(jobId: job, kind: .clarify(id: id, questionId: question, text: answer))
        default:
            return nil
        }
    }

    /// `PATCH` here — the chat screen's own call (`ChatStore.acknowledge`).
    var path: String {
        let job = jobId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? jobId
        return "api/workflows/orchestrator/chat?jobId=\(job)"
    }

    /// The card it answers.
    var card: String {
        switch kind {
        case .confirm(let id, _), .plan(let id, _), .clarify(let id, _, _): return id
        }
    }

    /// The `_ack` the server's waiter is keyed on.
    var body: [String: Any] {
        switch kind {
        case .confirm(let id, let approved):
            return ["type": "confirm_ack", "confirmId": id, "decision": approved ? "approved" : "rejected"]
        case .plan(let id, let approved):
            return ["type": "plan_ack", "planId": id, "decision": approved ? "approved" : "rejected"]
        case .clarify(let id, let question, let text):
            return ["type": "clarify_ack", "clarifyId": id, "answers": [question: text]]
        }
    }

    /// Said on a local notification when the answer did not land.
    var failureTitle: String {
        switch kind {
        case .confirm: return "Your answer was not sent"
        case .plan: return "Your plan answer was not sent"
        case .clarify: return "Your reply was not sent"
        }
    }

    /// Send it. True when the turn took it. A 404 means the turn was answered
    /// elsewhere or stopped waiting — not worth a second notification.
    @MainActor func send() async -> Delivery {
        do {
            let data = try JSONSerialization.data(withJSONObject: body)
            let _: EmptyReply = try await SiteClient.shared.send(path, method: "PATCH", body: data, asSelf: true)
            AnsweredCards.note(card)
            return .sent
        } catch SiteError.status(let code, _) where code == 404 {
            return .gone
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    enum Delivery: Equatable {
        case sent
        case gone
        case failed(String)
    }
}
