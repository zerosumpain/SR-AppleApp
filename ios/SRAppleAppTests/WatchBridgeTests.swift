import XCTest
@testable import SRAppleApp

/// The Watch's contract, tested from the phone: what the snapshot carries for
/// whom, that it survives the trip, and what each command from the wrist means.
/// WatchConnectivity itself cannot be driven from a simulator test — that round
/// trip is on the device checklist (docs/DEVICE-TESTING.md).
final class WatchBridgeTests: XCTestCase {

    private func alert(_ id: String, read: Bool = false) -> SiteAlert {
        SiteAlert(id: id, category: "build", title: "Alert \(id)", body: "", url: nil,
                  severity: "info", createdAt: "2026-09-26T08:00:00Z", read: read)
    }

    private func health() throws -> TodayHealth {
        try JSONDecoder().decode(TodayHealth.self, from: Data("""
        {"isMock": false, "strap": "", "generatedAt": "2026-09-26T08:00:00Z",
         "readiness": {"score": 71.6, "label": "Primed", "recommendation": "Go"},
         "figures": [
           {"key": "recovery", "label": "Recovery", "value": 64, "unit": "%", "display": "64", "caption": "today"},
           {"key": "hrv", "label": "HRV", "value": 58, "unit": "ms", "display": "58", "caption": "7-day mean"},
           {"key": "steps", "label": "Steps", "value": 9120, "unit": "", "display": "9,120", "caption": "yesterday"},
           {"key": "sleep", "label": "Sleep", "value": 7.4, "unit": "h", "display": "7h 24m", "caption": "last night"}
         ]}
        """.utf8))
    }

    private let pins = [
        WatchSnapshot.PinnedFlow(slug: "a", title: "A"), WatchSnapshot.PinnedFlow(slug: "b", title: "B"),
        WatchSnapshot.PinnedFlow(slug: "c", title: "C"), WatchSnapshot.PinnedFlow(slug: "d", title: "D"),
    ]

    private func build(access: AppAccess, ownerSite: Bool) throws -> WatchSnapshot {
        WatchSnapshotBuilder.build(
            health: try health(),
            recent: [alert("1"), alert("2"), alert("3"), alert("4")],
            latest: [],
            cleared: ["2"],
            unread: 3,
            access: access,
            ownerSite: ownerSite,
            sync: WatchSnapshot.Sync(queued: 4, lastUpload: nil, gate: "armed"),
            connectionNeedsFixing: true,
            pinned: pins,
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    // MARK: - Who sees what

    func testTheOwnerGetsTheInboxTheWorkflowsAndTheConnections() throws {
        let snapshot = try build(access: .everything, ownerSite: true)
        XCTAssertTrue(snapshot.showsAlerts)
        XCTAssertEqual(snapshot.alerts.map(\.id), ["1", "3", "4"], "cleared rows stay off, three at most")
        XCTAssertEqual(snapshot.unread, 3)
        XCTAssertTrue(snapshot.connectionNeedsFixing)
        XCTAssertEqual(snapshot.pinnedFlows.map(\.slug), ["a", "b", "c"], "three pins at most")
        XCTAssertTrue(snapshot.canAsk)
    }

    func testAFamilyMembersWatchNeverCarriesTheOwnersInbox() throws {
        let snapshot = try build(access: AppAccess(family: true), ownerSite: false)
        XCTAssertFalse(snapshot.showsAlerts)
        XCTAssertTrue(snapshot.alerts.isEmpty)
        XCTAssertEqual(snapshot.unread, 0)
        XCTAssertFalse(snapshot.connectionNeedsFixing)
        XCTAssertTrue(snapshot.pinnedFlows.isEmpty)
        XCTAssertFalse(snapshot.canAsk)
        // Their own body's numbers still go: Today and Health are everybody's.
        XCTAssertEqual(snapshot.readiness?.display, "72")
    }

    func testAMemberWithChatMayAskFromTheWrist() throws {
        XCTAssertTrue(try build(access: AppAccess(chat: true), ownerSite: false).canAsk)
    }

    // MARK: - Health

    func testHealthCarriesReadinessRecoveryAndTheLeadFigures() throws {
        let snapshot = try build(access: .everything, ownerSite: true)
        XCTAssertEqual(snapshot.readiness?.label, "Primed")
        XCTAssertEqual(snapshot.readiness?.fraction ?? 0, 0.716, accuracy: 0.0001)
        XCTAssertEqual(snapshot.recovery?.display, "64")
        XCTAssertEqual(snapshot.figures.map(\.key), ["hrv", "sleep"], "steps is not a lead figure; rhr was not sent")
        XCTAssertEqual(snapshot.figures.first?.unit, "ms")
    }

    func testNoHealthMeansNoNumbersRatherThanZeros() {
        XCTAssertNil(WatchSnapshotBuilder.readiness(nil))
        XCTAssertNil(WatchSnapshotBuilder.recovery(nil))
        XCTAssertTrue(WatchSnapshotBuilder.figures(nil).isEmpty)
    }

    // MARK: - The wire

    func testTheSnapshotSurvivesTheApplicationContext() throws {
        let sent = try build(access: .everything, ownerSite: true)
        let received = WatchSnapshot.from(context: sent.context())
        XCTAssertEqual(received, sent)
    }

    func testOnlyTheTimestampMovingIsNotANewSnapshot() throws {
        let a = try build(access: .everything, ownerSite: true)
        let b = WatchSnapshotBuilder.build(
            health: try health(), recent: [alert("1"), alert("2"), alert("3"), alert("4")], latest: [],
            cleared: ["2"], unread: 3, access: .everything, ownerSite: true,
            sync: WatchSnapshot.Sync(queued: 4, lastUpload: nil, gate: "armed"),
            connectionNeedsFixing: true, pinned: pins, now: Date(timeIntervalSince1970: 1_900_000_000))
        XCTAssertTrue(WatchSnapshotBuilder.sameContent(a, b))
        let c = WatchSnapshotBuilder.build(
            health: try health(), recent: [alert("1")], latest: [], cleared: [], unread: 1,
            access: .everything, ownerSite: true, sync: a.sync, connectionNeedsFixing: true,
            pinned: pins, now: a.generatedAt)
        XCTAssertFalse(WatchSnapshotBuilder.sameContent(a, c))
    }

    func testEveryCommandSurvivesTheTrip() {
        let commands: [WatchCommand] = [
            .markRead(id: "a1"), .clearFromToday(id: "a1"), .syncNow,
            .ask(question: "How did I sleep?"), .askAloud(question: "What's on today?"),
            .runFlow(slug: "morning"), .refresh,
            .say(text: "Slow down a little.", by: Date(timeIntervalSince1970: 1_800_000_004), anyway: true),
        ]
        for command in commands {
            XCTAssertEqual(WatchCommand(message: command.message), command)
        }
    }

    func testMalformedCommandsAreRefused() {
        XCTAssertNil(WatchCommand(message: [:]))
        XCTAssertNil(WatchCommand(message: [WatchCommand.key: "launchMissiles"]))
        XCTAssertNil(WatchCommand(message: [WatchCommand.key: "markRead"]))
        XCTAssertNil(WatchCommand(message: [WatchCommand.key: "ask", "question": "   "]))
        XCTAssertNil(WatchCommand(message: [WatchCommand.key: "runFlow", "slug": ""]))
        XCTAssertNil(WatchCommand(message: [WatchCommand.key: "say", "text": "Slow down"]), "with no time it could be said an hour late")
    }

    // MARK: - Workouts

    private let plan = WristPlan(day: "2027-01-15", word: "Easy", line: "A run.", stop: false,
                                 heart: .init(rest: 50, max: 186, easy: [131, 145]), sessions: [])

    private func build(plan: WristPlan?, ownerSite: Bool) -> WatchSnapshot {
        WatchSnapshotBuilder.build(
            health: nil, recent: [], latest: [], cleared: [], unread: 0, access: .everything, ownerSite: ownerSite,
            sync: WatchSnapshot.Sync(queued: 0, lastUpload: nil, gate: nil), connectionNeedsFixing: false,
            pinned: [], workouts: plan, now: Date(timeIntervalSince1970: 1_800_000_000))
    }

    func testTheCoachsSessionsReachTheOwnersWristAndNobodyElses() {
        let sent = build(plan: plan, ownerSite: true)
        XCTAssertEqual(WatchSnapshot.from(context: sent.context())?.workouts, plan)
        XCTAssertNil(build(plan: plan, ownerSite: false).workouts)
        XCTAssertFalse(WatchSnapshotBuilder.sameContent(sent, build(plan: nil, ownerSite: true)), "a new plan is sent")
    }

    func testAPhoneWokenWithNothingLoadedLeavesTheWristWhatItHad() throws {
        let was = try build(access: .everything, ownerSite: true)
        let woken = build(plan: nil, ownerSite: true)
        let kept = WatchSnapshotBuilder.keeping(was, in: woken, figures: true, inbox: true, plan: true)
        XCTAssertEqual(kept.readiness, was.readiness)
        XCTAssertEqual(kept.alerts, was.alerts)
        // What has been loaded since is what it says, and somebody else's wrist keeps nothing of the inbox.
        XCTAssertNil(WatchSnapshotBuilder.keeping(was, in: woken, figures: false, inbox: false, plan: false).readiness)
        let member = WatchSnapshotBuilder.keeping(was, in: build(plan: nil, ownerSite: false), figures: true, inbox: true, plan: true)
        XCTAssertTrue(member.alerts.isEmpty)
    }

    func testADictatedQuestionIsTrimmed() {
        XCTAssertEqual(WatchCommand(message: [WatchCommand.key: "ask", "question": "  Hello \n"]),
                       .ask(question: "Hello"))
    }

    func testARepliesDefaultsAreHonest() {
        XCTAssertEqual(WatchReply(message: [:]), WatchReply(ok: false, text: "The iPhone did not answer."))
        XCTAssertEqual(WatchReply(message: WatchReply(ok: true, text: "Synced").message).text, "Synced")
    }

    // MARK: - Pins

    @MainActor func testPinsStopAtThreeAndSurviveARelaunch() {
        let suite = "WatchBridgeTests.pins"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PinnedFlows(defaults: defaults)
        for slug in ["a", "b", "c", "d"] { store.toggle(slug: slug, title: slug.uppercased()) }
        XCTAssertEqual(store.pins.map(\.slug), ["a", "b", "c"])
        XCTAssertTrue(store.isFull)

        store.toggle(slug: "b", title: "B")
        XCTAssertEqual(store.pins.map(\.slug), ["a", "c"])
        XCTAssertEqual(PinnedFlows(defaults: defaults).pins.map(\.slug), ["a", "c"])
    }

    @MainActor func testPinsFollowTheSitesTitlesAndDropDeletedFlows() throws {
        let suite = "WatchBridgeTests.reconcile"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PinnedFlows(defaults: defaults)
        store.toggle(slug: "a", title: "Old name")
        store.toggle(slug: "gone", title: "Deleted")
        let list = try JSONDecoder().decode(FlowList.self, from: Data(#"{"workflows": [{"slug": "a", "title": "New name"}]}"#.utf8))
        store.reconcile(with: list.workflows)
        XCTAssertEqual(store.pins, [WatchSnapshot.PinnedFlow(slug: "a", title: "New name")])
    }

    // MARK: - The palette

    func testTheWatchWearsThePalettePickedOnThePhone() throws {
        var snapshot = WatchSnapshotBuilder.build(
            health: nil, recent: [], latest: [], cleared: [], unread: 0, access: .everything, ownerSite: true,
            sync: WatchSnapshot.Sync(queued: 0, lastUpload: nil, gate: nil), connectionNeedsFixing: false,
            pinned: [], palette: SRPalette.ocean.watch, now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let back = WatchSnapshot.from(context: snapshot.context())
        XCTAssertEqual(back?.palette, SRPalette.ocean.watch, "the palette did not survive the trip")
        XCTAssertEqual(back?.palette?.accent, SRPalette.ocean.accent.dark, "a wrist is always dark")
        // A different palette is different content, so it is sent.
        let prism = snapshot
        snapshot.palette = SRPalette.prism.watch
        XCTAssertFalse(WatchSnapshotBuilder.sameContent(prism, snapshot))
    }

    func testDaylightIsTheWatchesFallbackExactly() {
        XCTAssertEqual(WatchPalette.daylight, SRLooks.still.watch)
    }

    func testASnapshotFromAPhoneBeforePalettesStillReads() throws {
        // Encoded without the field, as a phone on an older build sends it.
        var old = WatchSnapshot.empty
        old.palette = nil
        let data = try WatchSnapshot.encoder.encode(old)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "palette")
        let stripped = try JSONSerialization.data(withJSONObject: json)
        let decoded = try WatchSnapshot.decoder.decode(WatchSnapshot.self, from: stripped)
        XCTAssertNil(decoded.palette)
    }

    func testEveryPalettesRingsReadOnTheWatchGround() {
        for palette in SRPalette.presets + [SRLooks.still] {
            let watch = palette.watch
            for (name, ring) in [("move", watch.move), ("recovery", watch.recovery), ("readiness", watch.readiness), ("cream", watch.cream)] {
                let ratio = SRRGB.contrast(ring, watch.ground)
                XCTAssertGreaterThanOrEqual(ratio, 3, "\(palette.name): \(name) measures \(String(format: "%.2f", ratio)):1 on the Watch")
            }
        }
    }
}
