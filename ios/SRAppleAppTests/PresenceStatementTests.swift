import XCTest
@testable import SRAppleApp

/// The words the phone signs. The site's `presence-proof.test.ts` holds the
/// same example: change one and the other goes red.
final class PresenceStatementTests: XCTestCase {
    func testTheBytesTheSiteChecks() {
        XCTAssertEqual(
            PresenceStatement.text(
                action: PresenceStatement.confirm,
                subject: PresenceStatement.confirmSubject(jobId: "job-1", confirmId: "card-1"),
                at: 1_766_440_000_000
            ),
            "sr-presence-v1\nconfirm\njob-1/card-1/approved\n1766440000000"
        )
    }

    func testNoPartCanPoseAsAnother() {
        XCTAssertNil(PresenceStatement.text(action: "confirm\ndoctor.apply", subject: "x", at: 1))
        XCTAssertNil(PresenceStatement.text(action: "confirm", subject: "a\nb", at: 1))
        XCTAssertNil(PresenceStatement.text(action: "confirm", subject: "", at: 1))
        XCTAssertNil(PresenceStatement.text(action: "confirm", subject: "é", at: 1))
        XCTAssertNil(PresenceStatement.text(action: "confirm", subject: "a b", at: 1))
        XCTAssertNil(PresenceStatement.text(action: "confirm", subject: "x", at: 0))
        XCTAssertNil(PresenceStatement.text(action: "confirm", subject: String(repeating: "x", count: 301), at: 1))
    }

    func testTimeIsWholeMilliseconds() {
        XCTAssertEqual(PresenceStatement.milliseconds(Date(timeIntervalSince1970: 1_766_440_000.1234)), 1_766_440_000_123)
    }

    func testBase64IsUrlSafeAndUnpadded() {
        XCTAssertEqual(Data([0xfb, 0xff, 0xbf, 0x01]).base64URL, "-_-_AQ")
    }
}
