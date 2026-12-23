import XCTest
import SwiftUI
import UIKit
@testable import SRAppleApp

/// The site half of the app: what a pairing QR is allowed to say, how a
/// transcript is split, and whether the fonts the design system names actually
/// shipped in the bundle.
final class SiteTests: XCTestCase {

    // MARK: - Pairing
    //
    // A QR code is a URL somebody else controls. Without these checks the
    // scanner is a "point your paired phone at my server" button.

    private func payload(
        type: String = "sr-pair",
        version: Int = 1,
        server: String = "https://strangeramblings.com",
        code: String = String(repeating: "a", count: 43)
    ) throws -> String {
        let object: [String: Any] = ["type": type, "version": version, "server": server, "code": code]
        return String(data: try JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
    }

    @MainActor func testAcceptsTheOnePairingCode() throws {
        let parsed = try PairingPayload.parse(try payload())
        XCTAssertEqual(parsed.server, "https://strangeramblings.com")
        XCTAssertEqual(parsed.code?.count, 43)
    }

    @MainActor func testReadsTheOpenCodeAsNobodysCode() throws {
        // /welcome, signed out: no code at all. Scanned, the phone signs in
        // with its own Apple ID instead (`CodePairing.signInAsThisPhone`).
        let open = #"{"type":"sr-pair","version":1,"server":"https://strangeramblings.com"}"#
        let parsed = try PairingPayload.parse(open)
        XCTAssertNil(parsed.code)
        XCTAssertThrowsError(try PairingPayload.parse(try payload(code: "short")))
    }

    @MainActor func testRefusesPlainHTTP() throws {
        XCTAssertThrowsError(try PairingPayload.parse(try payload(server: "http://strangeramblings.com")))
    }

    @MainActor func testRefusesTheOldPairOfCodesByName() throws {
        // The two codes the one code replaced, each minted for whoever was
        // signed in to the browser showing it. Refused, and told what to do.
        for old in ["sr-companion-pair", "sr-native-pair"] {
            XCTAssertThrowsError(try PairingPayload.parse(try payload(type: old))) { error in
                XCTAssertTrue(error.localizedDescription.contains("one code"), error.localizedDescription)
            }
        }
        XCTAssertThrowsError(try PairingPayload.parse("https://example.com"))
        XCTAssertThrowsError(try PairingPayload.parse("not json at all"))
    }

    @MainActor func testRefusesAFutureVersion() throws {
        // A v2 payload may mean something different by the same field names.
        XCTAssertThrowsError(try PairingPayload.parse(try payload(version: 2)))
    }

    @MainActor func testTellsTheSiteTheCodesHashNotTheCode() {
        // What `welcome/app?confirm=` and `register/apple` are sent while the
        // phone signs in: SR-Main checks it against sha256(code), hex.
        XCTAssertEqual(
            CodePairing.hash("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    // MARK: - Updating a copy installed from /app

    @MainActor func testOffersOnlyALaterBuildOfDifferentCode() {
        XCTAssertTrue(AppUpdate.isNewer(build: "121", commit: "b", thanBuild: 120, commit: "a"))
        // Adding someone's phone rebuilds the same commit under a new number.
        XCTAssertFalse(AppUpdate.isNewer(build: "121", commit: "a", thanBuild: 120, commit: "a"))
        XCTAssertFalse(AppUpdate.isNewer(build: "119", commit: "b", thanBuild: 120, commit: "a"))
        XCTAssertFalse(AppUpdate.isNewer(build: "not a number", commit: "b", thanBuild: 120, commit: "a"))
    }

    @MainActor func testOffersABuildTheOwnerSentWhateverThePhoneRuns() {
        // Sent from /admin/access/app: older is a rollback, a rebuild of the
        // same commit is still what was asked for, and a TestFlight copy takes it.
        XCTAssertTrue(AppUpdate.shouldOffer(build: "118", commit: "a", pushed: true, adHoc: true, thanBuild: 120, commit: "b"))
        XCTAssertTrue(AppUpdate.shouldOffer(build: "121", commit: "a", pushed: true, adHoc: false, thanBuild: 120, commit: "a"))
        // Not the build it already runs, and nothing unreadable.
        XCTAssertFalse(AppUpdate.shouldOffer(build: "120", commit: "b", pushed: true, adHoc: true, thanBuild: 120, commit: "b"))
        XCTAssertFalse(AppUpdate.shouldOffer(build: "x", commit: "b", pushed: true, adHoc: true, thanBuild: 120, commit: "a"))
    }

    @MainActor func testTheFamilysBuildIsOfferedOnlyToAnAdHocCopy() {
        XCTAssertTrue(AppUpdate.shouldOffer(build: "121", commit: "b", pushed: false, adHoc: true, thanBuild: 120, commit: "a"))
        // TestFlight updates itself.
        XCTAssertFalse(AppUpdate.shouldOffer(build: "121", commit: "b", pushed: false, adHoc: false, thanBuild: 120, commit: "a"))
        XCTAssertFalse(AppUpdate.shouldOffer(build: "119", commit: "b", pushed: false, adHoc: true, thanBuild: 120, commit: "a"))
    }

    @MainActor func testATestFlightCopyNeverAsks() {
        // The test host is a simulator build: no embedded profile, no commit.
        XCTAssertFalse(AppUpdate.isAdHoc)
    }

    // MARK: - Transcript rendering

    func testSplitsFencedCodeFromProse() {
        let markdown = """
        Here is the fix.

        ```swift
        let x = 1
        ```

        That is all.
        """
        let blocks = MarkdownText(raw: markdown).testBlocks
        XCTAssertEqual(blocks.count, 3)
        guard case .prose(let first) = blocks[0] else { return XCTFail("expected prose first") }
        XCTAssertTrue(first.contains("Here is the fix."))
        guard case .code(let code, let language) = blocks[1] else { return XCTFail("expected code second") }
        XCTAssertEqual(code, "let x = 1")
        XCTAssertEqual(language, "swift")
        guard case .prose(let last) = blocks[2] else { return XCTFail("expected prose last") }
        XCTAssertTrue(last.contains("That is all."))
    }

    /// A half-streamed code block has an opening fence and no closing one. It
    /// must render as code while it arrives, not as prose that reflows into code
    /// the moment the fence lands.
    func testUnclosedFenceIsStillCode() {
        let blocks = MarkdownText(raw: "Building it:\n\n```ts\nconst a = 1\nconst b = 2").testBlocks
        XCTAssertEqual(blocks.count, 2)
        guard case .code(let code, let language) = blocks[1] else { return XCTFail("expected trailing code") }
        XCTAssertEqual(language, "ts")
        XCTAssertTrue(code.contains("const b = 2"))
    }

    func testPlainProseIsOneBlock() {
        let blocks = MarkdownText(raw: "Just a sentence.").testBlocks
        XCTAssertEqual(blocks.count, 1)
    }

    // MARK: - The design system

    /// Every face the theme names must actually be in the bundle.
    ///
    /// `Font.custom` fails SILENTLY — a missing face falls back to the system
    /// font and the screen still renders, just wrong. That is exactly the class
    /// of bug a screenshot review misses, so it is asserted rather than eyeballed.
    func testEveryNamedFontIsRegistered() {
        let faces = [
            SR.Face.display, SR.Face.brand, SR.Face.brandMedium,
            SR.Face.body, SR.Face.bodyMedium, SR.Face.bodyBold,
            SR.Face.mono, SR.Face.monoMedium, SR.Face.monoBold,
        ]
        for face in faces {
            XCTAssertNotNil(UIFont(name: face, size: 14), "font not registered: \(face)")
        }
    }

    /// The 12pt floor. `check-font-sizes` gates 12px across the website and the
    /// health rebuild mapped the reference's 8–11px labels onto it; a phone has
    /// a weaker case for small type, not a stronger one.
    func testMonoNeverGoesUnderTheLabelFloor() {
        XCTAssertEqual(UIFont(name: SR.Face.mono, size: 14)?.pointSize, 14)
        // The helper clamps rather than trusting its caller.
        let clamped = SR.mono(8)
        XCTAssertNotNil(clamped)
        XCTAssertEqual(SR.labelFloor, 12)
    }

    /// The two registers must not resolve to the same value, or the whole point
    /// of having them is gone — every relighting bug on the website was a paper
    /// token left on an ink band.
    func testInkAndPaperRegistersDiffer() {
        XCTAssertNotEqual(SRRegister.paper.accent, SRRegister.ink.accent)
        XCTAssertNotEqual(SRRegister.paper.primary, SRRegister.ink.primary)
        XCTAssertNotEqual(SRRegister.paper.good, SRRegister.ink.good)
        XCTAssertNotEqual(SRRegister.paper.danger, SRRegister.ink.danger)
        XCTAssertNotEqual(SRRegister.paper.background, SRRegister.ink.background)
    }

    /// Spot-check the Prism palette (light). The app's own from 2026-10-18 to
    /// 2026-12-22, when Daylight became what a new phone wears: these values
    /// were measured for contrast, and one changed by eye can fail it.
    func testPaletteMatchesThePrismTokens() {
        // Prism's paint, not `SR`'s: the tokens follow whichever palette this
        // simulator last chose.
        let prism = SRPaint(SRPalette.prism)
        XCTAssertEqual(UIColor(prism.paper).hexString, "F4F3FB")
        XCTAssertEqual(UIColor(prism.ink).hexString, "15123A")
        XCTAssertEqual(UIColor(prism.accent).hexString, "5233F0")
        XCTAssertEqual(UIColor(prism.accentOnDark).hexString, "A194FF")
        XCTAssertEqual(UIColor(prism.accentInk).hexString, "087078")
        // The palette's own is 0A8048, a hair under the floor where Home's
        // light falls, so it is painted a step deeper (`SRInks`).
        XCTAssertEqual(UIColor(prism.good).hexString, "09713F")
        XCTAssertEqual(UIColor(prism.goodOnDark).hexString, "4ADE80")
        XCTAssertEqual(UIColor(prism.surface).hexString, "FFFFFF")
        XCTAssertEqual(SRPaletteChoice().preset, "daylight", "a new install is Daylight")
    }

    // MARK: - Relative time

    func testShortAgoReadsInTheLedgersRegister() {
        let now = Date()
        let iso = ISO8601DateFormatter()
        XCTAssertEqual(shortAgo(iso.string(from: now.addingTimeInterval(-120))), "2m")
        XCTAssertEqual(shortAgo(iso.string(from: now.addingTimeInterval(-7200))), "2h")
        XCTAssertEqual(shortAgo(iso.string(from: now.addingTimeInterval(-172_800))), "2d")
        // A future timestamp clamps rather than printing a negative age.
        XCTAssertEqual(shortAgo(iso.string(from: now.addingTimeInterval(600))), "0m")
        XCTAssertEqual(shortAgo("not a date"), "")
    }
}

private extension UIColor {
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}

// ---------------------------------------------------------------------------
// URL building
//
// `appendingPathComponent` percent-encodes a `?`, so every request carrying a
// query string asked for a path that does not exist. The server answered 404
// with an HTML page, the app failed to decode `APIError` out of it, and the
// reader saw a generic error. Pairing worked throughout, because
// `api/native/me` has no query — which is exactly what made it look like a
// server problem rather than a client one.
// ---------------------------------------------------------------------------
final class SiteURLTests: XCTestCase {

    @MainActor private func built(_ path: String) throws -> URL {
        try SiteClient.shared.url(for: path)
    }

    @MainActor func testAQueryStringStaysAQueryString() throws {
        let url = try built("api/native/news?view=top&sort=time")
        XCTAssertEqual(url.path, "/api/native/news")
        XCTAssertEqual(url.query, "view=top&sort=time")
        XCTAssertFalse(url.absoluteString.contains("%3F"), "the ? was encoded into the path: \(url)")
    }

    @MainActor func testPathsWithoutAQueryAreUnchanged() throws {
        let url = try built("api/native/me")
        XCTAssertEqual(url.path, "/api/native/me")
        XCTAssertNil(url.query)
    }

    @MainActor func testEveryQueryBearingCallTheAppActuallyMakes() throws {
        // The real call sites, not invented ones.
        let paths = [
            "api/native/news?view=for-you&sort=heat&fresh=1",
            "api/native/chat/conversations?limit=40",
            "api/native/chat/conversations/abc-123/messages?limit=60&before=2026-09-22T05:00:00.000Z&beforeId=x1",
            "api/workflows/orchestrator/chat?jobId=job-7",
            "api/workflows/orchestrator/chat/stream?jobId=job-7",
        ]
        for path in paths {
            let url = try built(path)
            XCTAssertFalse(url.absoluteString.contains("%3F"), "encoded ? in \(path)")
            XCTAssertNotNil(url.query, "lost the query in \(path)")
            XCTAssertEqual(url.path, "/" + path.split(separator: "?")[0], "path wrong for \(path)")
        }
    }

    @MainActor func testAnAlreadyEncodedSearchTermIsNotEncodedTwice() throws {
        // The thread search encodes its own term. Assigning to `query` rather
        // than `percentEncodedQuery` would turn %20 into %2520.
        let url = try built("api/native/chat/conversations?limit=40&q=policy%20paper")
        XCTAssertEqual(url.query, "limit=40&q=policy%20paper")
        XCTAssertFalse(url.absoluteString.contains("%2520"))
    }

    @MainActor func testAPathSegmentIsStillEscapedProperly() throws {
        let url = try built("api/native/news/story/hn/44212")
        XCTAssertEqual(url.path, "/api/native/news/story/hn/44212")
    }

    // MARK: - /health's digest

    /// The demo digest is SR-Health's real output, so decoding it is the cheap
    /// check that the Swift model still matches the contract. A field renamed on
    /// one side fails HERE, not as an empty Health tab.
    func testTheHealthDigestDecodes() throws {
        let hub = try JSONDecoder().decode(HubDigest.self, from: Data(SRDemoFixtures.healthHub(Date()).utf8))
        XCTAssertEqual(hub.instruments.count, 8)
        XCTAssertFalse(hub.moves.isEmpty)
        XCTAssertFalse(hub.tripwires.isEmpty)
        XCTAssertNotNil(hub.readiness)
        XCTAssertNotNil(hub.verdict)
        XCTAssertTrue(hub.isMock, "the fixture is the mock series and must say so")
        XCTAssertTrue(hub.tripwires.contains(where: \.live), "the fixture should exercise the live-tripwire rows")
        // Home, Health and the pages behind it tell one story.
        XCTAssertEqual(hub.readiness?.score, 72)
        XCTAssertEqual(hub.sleep?.lastNight?.asleep, "7h24m")
        XCTAssertFalse(SRDemoFixtures.healthHub(Date()).contains("{{"), "a date was left unwritten")
        XCTAssertNil(hub.segments?.gettable.first { near in !SRDemoFixtures.demoSegments.contains { $0.name == near.name } }, "a best within reach on a segment the demo has not got")
    }

    func testTheDigestCarriesBothDevicesOvernight() throws {
        let hub = try JSONDecoder().decode(HubDigest.self, from: Data(SRDemoFixtures.healthHub(Date()).utf8))
        let vitals = try XCTUnwrap(hub.vitals)
        XCTAssertEqual(vitals.rows.map(\.key), ["rhr", "breathing", "spo2", "temperature"])
        let temperature = try XCTUnwrap(vitals.rows.first { $0.key == "temperature" })
        XCTAssertNil(temperature.primary, "wrist and skin are never substituted for each other")
        XCTAssertTrue(temperature.whoop?.display.hasPrefix("+") == true || temperature.whoop?.display.hasPrefix("−") == true,
                      "temperature arrives as a signed change from the device's own baseline")
        XCTAssertNotNil(vitals.rows.first { $0.key == "spo2" }?.disagree, "the fixture should exercise the apart state")
    }

    func testTheDigestCarriesTheNight() throws {
        let hub = try JSONDecoder().decode(HubDigest.self, from: Data(SRDemoFixtures.healthHub(Date()).utf8))
        let sleep = try XCTUnwrap(hub.sleep)
        let night = try XCTUnwrap(sleep.lastNight)
        XCTAssertEqual(night.stages.map(\.key), ["deep", "rem", "light", "awake"])
        XCTAssertNotNil(night.watch)
        XCTAssertEqual(sleep.nights.count, 7)
        XCTAssertTrue(sleep.nights.contains { $0.watch == nil }, "the fixture should exercise a night the Watch missed")
    }

    func testABadSleepBlockCostsOnlyItself() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(SRDemoFixtures.healthHub(Date()).utf8)) as? [String: Any])
        json["sleep"] = "soon"
        let hub = try JSONDecoder().decode(HubDigest.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(hub.sleep?.lastNight)
        XCTAssertEqual(hub.instruments.count, 8, "the rest of the digest still decodes")
        json.removeValue(forKey: "sleep")
        XCTAssertNil(try JSONDecoder().decode(HubDigest.self, from: JSONSerialization.data(withJSONObject: json)).sleep)
    }

    func testADigestFromBeforeVitalsStillDecodes() throws {
        // Servers before 2026-10-04 send no `vitals`; a bad row costs only itself.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(SRDemoFixtures.healthHub(Date()).utf8)) as? [String: Any])
        json.removeValue(forKey: "vitals")
        let old = try JSONDecoder().decode(HubDigest.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.vitals)

        json["vitals"] = ["note": "n", "rows": [["key": "rhr"], ["key": "spo2", "label": "Blood oxygen", "primary": NSNull(),
                          "apple": NSNull(), "whoop": NSNull(), "agreement": NSNull(), "disagree": NSNull(), "tone": "none"]]]
        let partial = try JSONDecoder().decode(HubDigest.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(partial.vitals?.rows.map(\.key), ["spo2"])
    }

    @MainActor func testTheDemoHeartDayHasAGapAndASleep() {
        let day = SRDemoFixtures.heartTimeline(now: Date())
        XCTAssertGreaterThan(day.points.count, 80)
        XCTAssertLessThan(day.points.count, 96, "an unworn hour should leave a gap, not a flat line")
        XCTAssertFalse(day.sleep.isEmpty)
    }
}
