import XCTest
import UserNotifications
import Combine
@testable import SRAppleApp

/// The buttons on a raised alert, which are what the Watch shows.
///
/// A simulator cannot press a notification button, so what is checked here is
/// the pure half: which category an alert wears, what each response means, and
/// that no button would try to open the app from a wrist.
final class AlertActionsTests: XCTestCase {

    private func alert(_ category: String) -> SiteAlert {
        SiteAlert(id: "a1", category: category, title: "Title", body: "", url: nil,
                  severity: "info", createdAt: "2026-09-26T08:00:00Z", read: false)
    }

    // MARK: - Categories

    func testEverySiteCategoryWearsTheOneWithButtons() {
        for category in ["health", "build", "news", "something-new-tomorrow"] {
            XCTAssertEqual(AlertActions.categoryIdentifier(for: alert(category)), AlertActions.alertCategory)
        }
    }

    func testALapsedConnectionWearsItsOwnAndHasNoButtons() throws {
        XCTAssertEqual(AlertActions.categoryIdentifier(for: alert("connections")), AlertActions.connectionsCategory)
        let registered = try XCTUnwrap(
            AlertActions.categories.first { $0.identifier == AlertActions.connectionsCategory }
        )
        XCTAssertTrue(registered.actions.isEmpty)
    }

    func testOnlyApprovingAConfirmationOpensTheApp() {
        // A foreground action from a wrist can only be passed on, not done, so
        // it is kept for the one thing that needs the phone's own Face ID.
        let actions = AlertActions.categories.flatMap(\.actions)
        let opening = AlertActions.categories.filter { $0.actions.contains { $0.options.contains(.foreground) } }
        XCTAssertEqual(opening.map(\.identifier), [AlertActions.confirmCategory])
        XCTAssertEqual(opening.flatMap(\.actions).filter { $0.options.contains(.foreground) }.map(\.identifier), [AlertActions.approve])
        XCTAssertEqual(
            Set(actions.map(\.identifier)),
            Set([AlertActions.read, AlertActions.clear, AlertActions.approve, AlertActions.reject, AlertActions.reply,
                 AlertActions.familyReply] + AlertActions.familyReactions.map(\.id))
        )
    }

    // MARK: - Responses

    func testATapOpensTheSiteCategoryFromUserInfo() {
        let outcome = AlertActions.outcome(
            action: UNNotificationDefaultActionIdentifier,
            categoryIdentifier: AlertActions.alertCategory,
            userInfo: ["id": "a1", "category": "health"]
        )
        XCTAssertEqual(outcome, .open(category: "health"))
    }

    func testATapOnANotificationRaisedBeforeTheseCategoriesStillRoutes() {
        // Those carried the site's category as their identifier and no copy in
        // userInfo was relied on.
        let outcome = AlertActions.outcome(
            action: UNNotificationDefaultActionIdentifier,
            categoryIdentifier: "connections",
            userInfo: [:]
        )
        XCTAssertEqual(outcome, .open(category: "connections"))
    }

    func testClearNamesTheAlert() {
        let outcome = AlertActions.outcome(
            action: AlertActions.clear,
            categoryIdentifier: AlertActions.alertCategory,
            userInfo: ["id": "a1", "category": "build"]
        )
        XCTAssertEqual(outcome, .clear(id: "a1"))
    }

    func testClearWithoutAnIdDoesNothingRatherThanOpeningTheApp() {
        let outcome = AlertActions.outcome(
            action: AlertActions.clear,
            categoryIdentifier: AlertActions.alertCategory,
            userInfo: ["category": "build"]
        )
        XCTAssertEqual(outcome, .ignore)
    }

    func testMarkReadNamesTheAlert() {
        let outcome = AlertActions.outcome(
            action: AlertActions.read,
            categoryIdentifier: AlertActions.alertCategory,
            userInfo: ["id": "a1", "category": "build"]
        )
        XCTAssertEqual(outcome, .read(id: "a1"))
    }

    func testMarkReadWithoutAnIdDoesNothing() {
        let outcome = AlertActions.outcome(
            action: AlertActions.read,
            categoryIdentifier: AlertActions.alertCategory,
            userInfo: [:]
        )
        XCTAssertEqual(outcome, .ignore)
    }

    func testATapOnTheHealthConnectionCheckOpensConnections() {
        // `PersonalHealth.notifyOnce` sets no identifier at all; the category
        // is only in userInfo, and used to be missed, landing on Today.
        let outcome = AlertActions.outcome(
            action: UNNotificationDefaultActionIdentifier,
            categoryIdentifier: "",
            userInfo: ["category": "connections", "id": "x"]
        )
        XCTAssertEqual(outcome, .open(category: "connections"))
    }

    // MARK: - Answering a stalled chat turn

    func testCommissionTapOpensItsHistoryButCannotApproveFromThePush() {
        let id = "22222222-2222-4222-8222-222222222222"
        let info: [AnyHashable: Any] = ["id": "event", "category": "daydream", "commissionId": id]
        XCTAssertEqual(AlertActions.outcome(action: UNNotificationDefaultActionIdentifier, categoryIdentifier: AlertActions.alertCategory, userInfo: info), .openCommission(id: id))
        XCTAssertEqual(AlertActions.outcome(action: AlertActions.approve, categoryIdentifier: AlertActions.alertCategory, userInfo: info), .ignore)
        XCTAssertEqual(AlertActions.outcome(action: AlertActions.read, categoryIdentifier: AlertActions.alertCategory, userInfo: info), .read(id: "event"))
    }

    private let confirmInfo: [AnyHashable: Any] = [
        "id": "a1", "category": "chat", "gate": "confirm", "jobId": "job-1", "confirmId": "c-1",
    ]

    func testApprovingAConfirmationOpensItsCardForFaceID() throws {
        var info = confirmInfo
        info["conversationId"] = "conv-1"
        let outcome = AlertActions.outcome(action: AlertActions.approve, categoryIdentifier: AlertActions.confirmCategory, userInfo: info)
        XCTAssertEqual(outcome, .approve(try XCTUnwrap(ApproveLink(userInfo: info))))
        // It is never answered from behind the notification.
        XCTAssertNil(GateAnswer(action: AlertActions.approve, userInfo: info, text: nil))
        // A press that names no card still opens somewhere.
        info["confirmId"] = nil
        XCTAssertEqual(AlertActions.outcome(action: AlertActions.approve, categoryIdentifier: AlertActions.confirmCategory, userInfo: info), .open(category: "chat"))
    }

    func testRejectingAConfirmationNeedsNothing() {
        let outcome = AlertActions.outcome(action: AlertActions.reject, categoryIdentifier: AlertActions.confirmCategory, userInfo: confirmInfo)
        XCTAssertEqual(outcome, .answer(GateAnswer(jobId: "job-1", kind: .confirm(id: "c-1", approved: false))))
        guard case .answer(let answer) = outcome else { return XCTFail() }
        XCTAssertEqual(answer.path, "api/workflows/orchestrator/chat?jobId=job-1")
        XCTAssertEqual(answer.body["type"] as? String, "confirm_ack")
        XCTAssertEqual(answer.body["decision"] as? String, "rejected")
    }

    func testRejectingAPlanSendsAPlanAck() {
        let info: [AnyHashable: Any] = ["gate": "plan", "jobId": "job-2", "planId": "p-1", "category": "chat"]
        let outcome = AlertActions.outcome(action: AlertActions.reject, categoryIdentifier: AlertActions.planCategory, userInfo: info)
        guard case .answer(let answer) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(answer.body["type"] as? String, "plan_ack")
        XCTAssertEqual(answer.body["planId"] as? String, "p-1")
        XCTAssertEqual(answer.body["decision"] as? String, "rejected")
    }

    func testAReplyAnswersTheOneQuestion() {
        let info: [AnyHashable: Any] = ["gate": "clarify", "jobId": "job-3", "clarifyId": "q-set", "questionId": "q1"]
        let outcome = AlertActions.outcome(action: AlertActions.reply, categoryIdentifier: AlertActions.clarifyCategory, userInfo: info, text: "  Tuesday  ")
        guard case .answer(let answer) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(answer.body["type"] as? String, "clarify_ack")
        XCTAssertEqual(answer.body["answers"] as? [String: String], ["q1": "Tuesday"])
    }

    func testAnEmptyReplyOrAMissingIdSendsNothing() {
        let info: [AnyHashable: Any] = ["gate": "clarify", "jobId": "job-3", "clarifyId": "q-set", "questionId": "q1"]
        XCTAssertEqual(AlertActions.outcome(action: AlertActions.reply, categoryIdentifier: "", userInfo: info, text: "   "), .ignore)
        var noJob = confirmInfo
        noJob.removeValue(forKey: "jobId")
        XCTAssertEqual(AlertActions.outcome(action: AlertActions.reject, categoryIdentifier: "", userInfo: noJob), .ignore)
    }

    func testApprovingNeedsAnUnlockedPhoneAndRejectingDoesNot() throws {
        for category in [AlertActions.confirmCategory, AlertActions.planCategory] {
            let registered = try XCTUnwrap(AlertActions.categories.first { $0.identifier == category })
            let approve = try XCTUnwrap(registered.actions.first { $0.identifier == AlertActions.approve })
            let reject = try XCTUnwrap(registered.actions.first { $0.identifier == AlertActions.reject })
            XCTAssertTrue(approve.options.contains(.authenticationRequired), category)
            XCTAssertFalse(reject.options.contains(.authenticationRequired), category)
        }
    }

    func testATapOnAKeyRequestOpensItsForm() throws {
        // Worn with no buttons of its own: a key cannot be typed into one.
        var info: [AnyHashable: Any] = [
            "id": "a1", "category": "chat", "url": "/jkai?c=conv-1", "gate": "secret", "jobId": "job-1", "requestId": "r-1", "conversationId": "conv-1",
        ]
        let tap = { AlertActions.outcome(action: UNNotificationDefaultActionIdentifier, categoryIdentifier: AlertActions.alertCategory, userInfo: $0) }
        XCTAssertEqual(tap(info), .key(try XCTUnwrap(KeyLink(userInfo: info))))
        XCTAssertEqual(AlertActions.outcome(action: AlertActions.read, categoryIdentifier: AlertActions.alertCategory, userInfo: info), .read(id: "a1"))
        // A phone that hides details is sent only the thread, which has the card.
        info["gate"] = nil
        info["requestId"] = nil
        XCTAssertEqual(tap(info), .open(category: "chat"))
    }

    func testATapOnAGateStillOpensChat() {
        let outcome = AlertActions.outcome(action: UNNotificationDefaultActionIdentifier, categoryIdentifier: AlertActions.confirmCategory, userInfo: confirmInfo)
        XCTAssertEqual(outcome, .open(category: "chat"))
    }

    // MARK: - Clearing from a notification

    @MainActor func testClearingFromANotificationReachesAStoreAScreenIsHolding() async {
        let suite = "AlertActionsTests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let onScreen = AlertStore(defaults: defaults)
        XCTAssertTrue(onScreen.clearedFromToday.isEmpty)

        let caughtUp = expectation(description: "the on-screen store re-read")
        let watcher = onScreen.$clearedFromToday.dropFirst().sink { cleared in
            if cleared.contains("a1") { caughtUp.fulfill() }
        }
        AlertStore.clearFromNotification("a1", defaults: defaults)
        await fulfillment(of: [caughtUp], timeout: 2)
        watcher.cancel()

        XCTAssertEqual(defaults.stringArray(forKey: AlertStore.clearedKey), ["a1"])
    }

    // MARK: - msg family

    func testAFamilyMessageEmojiButtonRepliesWithThatEmoji() {
        let outcome = AlertActions.outcome(
            action: "sr.msg.up",
            categoryIdentifier: AlertActions.familyMessageCategory,
            userInfo: ["category": "family-msg", "messageId": "m1"]
        )
        XCTAssertEqual(outcome, .familyReply(messageId: "m1", body: "👍"))
    }

    func testAFamilyMessageTextReplyIsTrimmedAndAnEmptyOneIsIgnored() {
        let info: [AnyHashable: Any] = ["category": "family-msg", "messageId": "m1"]
        XCTAssertEqual(
            AlertActions.outcome(action: AlertActions.familyReply, categoryIdentifier: "family-msg", userInfo: info, text: "  On my way "),
            .familyReply(messageId: "m1", body: "On my way")
        )
        XCTAssertEqual(
            AlertActions.outcome(action: AlertActions.familyReply, categoryIdentifier: "family-msg", userInfo: info, text: "  "),
            .ignore
        )
        XCTAssertEqual(
            AlertActions.outcome(action: "sr.msg.love", categoryIdentifier: "family-msg", userInfo: ["category": "family-msg"]),
            .ignore
        )
    }

    func testTextRepliesToTheFamilyNeedAnUnlockedPhone() throws {
        let category = try XCTUnwrap(AlertActions.categories.first { $0.identifier == AlertActions.familyMessageCategory })
        let reply = try XCTUnwrap(category.actions.first { $0.identifier == AlertActions.familyReply })
        XCTAssertTrue(reply.options.contains(.authenticationRequired))
        XCTAssertTrue(reply is UNTextInputNotificationAction)
    }

    func testTappingAFamilyMessageOpensMsgFamily() {
        let outcome = AlertActions.outcome(
            action: UNNotificationDefaultActionIdentifier,
            categoryIdentifier: "family-msg",
            userInfo: ["category": "family-msg", "messageId": "m1"]
        )
        XCTAssertEqual(outcome, .open(category: "family-msg"))
        XCTAssertEqual(FamilyPage.from(category: "family-msg", userInfo: [:]), .messages)
        XCTAssertEqual(FamilyPage.from(category: "family-msg-reply", userInfo: [:]), .messages)
    }
}
