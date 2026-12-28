import XCTest
@testable import SRAppleApp

final class CompanionTests: XCTestCase {
    /// A deleted and reinstalled app keeps its token (Keychain) and loses its
    /// server address (UserDefaults).
    @MainActor func testAReinstalledPhoneStillKnowsItsServer() {
        XCTAssertEqual(API.startingServer(saved: nil, token: "kept"), SiteClient.defaultOrigin)
        let own = URL(string: "https://companion.example.org")!
        XCTAssertEqual(API.startingServer(saved: own, token: "kept"), own)
        XCTAssertNil(API.startingServer(saved: nil, token: nil), "a phone never paired must not guess a server")
    }

    func testMovementCadenceAndStationaryReturn() {
        var policy = MovementPolicy()
        let start = Date(timeIntervalSince1970: 100000)
        XCTAssertTrue(policy.shouldRecord(at: start, speed: 0, distance: 0, accuracy: 10))
        XCTAssertFalse(policy.shouldRecord(at: start.addingTimeInterval(599), speed: 0, distance: 0, accuracy: 10))
        XCTAssertTrue(policy.shouldRecord(at: start.addingTimeInterval(600), speed: 0, distance: 0, accuracy: 10))
        XCTAssertTrue(policy.shouldRecord(at: start.addingTimeInterval(601), speed: 1, distance: 40, accuracy: 10))
        // Moving on foot: a point every 5 s (John, 2026-11-01).
        XCTAssertFalse(policy.shouldRecord(at: start.addingTimeInterval(604), speed: 1, distance: 40, accuracy: 10))
        XCTAssertTrue(policy.shouldRecord(at: start.addingTimeInterval(606), speed: 1, distance: 40, accuracy: 10))
        XCTAssertTrue(policy.shouldRecord(at: start.addingTimeInterval(811), speed: 0, distance: 0, accuracy: 10))
        XCTAssertFalse(policy.moving)
    }
    func testPoorAccuracyNeverCreatesPoint() {
        var policy = MovementPolicy()
        XCTAssertFalse(policy.shouldRecord(at: Date(), speed: 2, distance: 500, accuracy: 200))
        XCTAssertFalse(policy.moving)
    }
    @MainActor func testSecureServerURL() throws {
        XCTAssertThrowsError(try API.validateURL("http://example.com"))
        XCTAssertThrowsError(try API.validateURL("https://user:password@example.com"))
        XCTAssertThrowsError(try API.validateURL("https://example.com/wrong-path"))
        XCTAssertEqual(try API.validateURL("https://example.com").host, "example.com")
    }
    @MainActor func testOutboxSurvivesRestartWithAnchor() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("state.json")
        let first = try Outbox(url: url)
        try first.change {
            $0.batches.append(UploadBatch(deleted: ["removed-sample"]))
            $0.anchors["sleep"] = Data([1, 2, 3])
        }
        let second = try Outbox(url: url)
        XCTAssertEqual(second.state.batches[0].deleted, ["removed-sample"])
        XCTAssertEqual(second.state.anchors["sleep"], Data([1, 2, 3]))
    }
    // MARK: Sync progress and pause (stale-error / outbox-rewrite fix)

    func testRetryDelayChoosesFiveSecondsOnlyAfterProgress() {
        XCTAssertEqual(retryDelay(madeProgress: true, transient: true), 5)
        XCTAssertEqual(retryDelay(madeProgress: false, transient: true), 60)
        XCTAssertEqual(retryDelay(madeProgress: true, transient: false), 60, "a refusal or breaker trip must not be retried fast")
    }
    func testTransientNetworkFailuresReadAsPausedNotStale() {
        let transient: [URLError.Code] = [
            .timedOut, .networkConnectionLost, .notConnectedToInternet, .cancelled,
            .cannotConnectToHost, .dnsLookupFailed, .backgroundSessionWasDisconnected,
            .internationalRoamingOff, .dataNotAllowed,
        ]
        for code in transient {
            XCTAssertTrue(isTransientUploadFailure(URLError(code)), "\(code) should read as transient")
        }
        XCTAssertFalse(isTransientUploadFailure(URLError(.badServerResponse)), "a real server response is not a network blip")
        XCTAssertFalse(isTransientUploadFailure(CompanionError.message("refused")), "a non-network error never reads as transient")
    }
    @MainActor func testDeferredOutboxChangeDoesNotWriteUntilPersisted() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("state.json")
        let outbox = try Outbox(url: url)

        try outbox.persistIfDirty()
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "no-op on a clean outbox: nothing to write")

        try outbox.change(persist: false) { $0.batches.append(UploadBatch(deleted: ["accepted"])) }
        XCTAssertEqual(outbox.state.batches.first?.deleted, ["accepted"], "state updates immediately regardless")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "a deferred change must not touch disk")

        try outbox.persistIfDirty()
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertEqual(try Outbox(url: url).state.batches.map(\.deleted), [["accepted"]])

        // An immediate change after a deferred one writes both: the deferred
        // removal already sits in `state`, and an immediate `change` always
        // encodes the whole current state.
        try outbox.change(persist: false) { $0.batches.append(UploadBatch(deleted: ["also-deferred"])) }
        try outbox.change { $0.anchors["sleep"] = Data([9]) }
        let reloaded = try Outbox(url: url)
        XCTAssertEqual(reloaded.state.batches.map(\.deleted), [["accepted"], ["also-deferred"]])
        XCTAssertEqual(reloaded.state.anchors["sleep"], Data([9]))
    }
    @MainActor func testCorruptQueueIsNotSilentlyDiscarded() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("state.json")
        try Data("invalid".utf8).write(to: url)
        XCTAssertThrowsError(try Outbox(url: url))
    }
    @MainActor func testPairingQRValidation() throws {
        let code = String(repeating: "a", count: 43)
        func payload(_ server: String = "https://strangeramblings.com", version: Int = 1, token: String? = nil) throws -> String {
            let object: [String: Any] = ["type": "sr-pair", "version": version, "server": server, "code": token ?? code]
            return String(data: try JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
        }
        XCTAssertEqual(try PairingPayload.parse(payload()).code, code)
        for server in ["http://example.com", "https://user:pass@example.com", "https://example.com/path", "https://example.com?token=bad"] {
            XCTAssertThrowsError(try PairingPayload.parse(payload(server)))
        }
        XCTAssertThrowsError(try PairingPayload.parse(payload(version: 2)))
        XCTAssertThrowsError(try PairingPayload.parse(payload(token: "short")))
        XCTAssertThrowsError(try PairingPayload.parse("https://example.com"))
        XCTAssertThrowsError(try PairingPayload.parse(String(repeating: "x", count: 2049)))
    }
    /// The sync at open and the Family store share a `household/view` read
    /// made seconds ago, and never one older than `viewReuse` — the Family
    /// tab's polls (5 s while someone moves) always ask the server.
    @MainActor func testAHouseholdViewIsReusedForSecondsOnly() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let companion = Companion(outbox: try Outbox(url: directory.appendingPathComponent("state.json")))
        let read = Date(timeIntervalSince1970: 100000)
        XCTAssertNil(companion.reusableView(now: read), "nothing read yet")
        companion.noteView(HouseholdViewResponse(view: nil, updated: "2026-10-22T08:00:00.000Z"), at: read)
        XCTAssertEqual(companion.reusableView(now: read.addingTimeInterval(3))?.updated, "2026-10-22T08:00:00.000Z")
        XCTAssertNil(companion.reusableView(now: read.addingTimeInterval(Companion.viewReuse)))
        XCTAssertLessThan(Companion.viewReuse, 5, "shorter than the Family tab's live poll")
        // Losing the pairing forgets it.
        companion.noteView(HouseholdViewResponse(view: nil, updated: nil))
        companion.forgetAfterAccountDeletion()
        XCTAssertNil(companion.reusableView())
    }
    /// Decoding off the main actor answers, and fails, as the decoder does.
    func testOffMainDecodingKeepsTheDecodersAnswer() async throws {
        let profile = try await OffMain.decode(Profile.self, from: Data(#"{"id":"u","name":"Sam","sharing":true}"#.utf8))
        XCTAssertEqual(profile, Profile(id: "u", name: "Sam", sharing: true))
        do {
            _ = try await OffMain.decode(Profile.self, from: Data("{}".utf8))
            XCTFail("a body missing fields decoded")
        } catch is DecodingError {}
    }

}
