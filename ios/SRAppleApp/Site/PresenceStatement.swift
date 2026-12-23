import Foundation

/// What the phone signs when somebody says yes with Face ID, to the byte.
///
/// The site builds the same text and checks the signature over it
/// (`presence-proof.ts`, one file shared by SR-Main and SR-Jkai-Core), so a
/// yes names exactly what was said yes to: this card, on this turn, at this
/// moment. `PresenceStatementTests` and the site's own tests hold the same
/// example, so neither side can drift without a test going red.
enum PresenceStatement {
    static let version = "sr-presence-v1"

    /// A chat turn's confirmation.
    static let confirm = "confirm"

    /// One fact a line. Nil when a part could not be written unambiguously:
    /// a newline inside one would let it pose as the next.
    static func text(action: String, subject: String, at: Int64) -> String? {
        guard isWord(action), isWord(subject), at > 0 else { return nil }
        return "\(version)\n\(action)\n\(subject)\n\(at)"
    }

    /// The card being approved: its turn, its own id, and that the answer was yes.
    static func confirmSubject(jobId: String, confirmId: String) -> String {
        "\(jobId)/\(confirmId)/approved"
    }

    /// Milliseconds since the epoch, as the site counts them.
    static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    private static func isWord(_ value: String) -> Bool {
        guard (1...300).contains(value.utf8.count) else { return false }
        return value.utf8.allSatisfy { byte in
            switch byte {
            case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"): return true
            default: return "_.:/+-".utf8.contains(byte)
            }
        }
    }
}

/// The signature that travels beside an answer.
struct PresenceProof: Codable, Equatable {
    let at: Int64
    /// The signature's 64 raw bytes, base64url.
    let sig: String

    /// For a body built with `JSONSerialization`.
    var json: [String: Any] { ["at": at, "sig": sig] }
}

extension Data {
    /// Base64 as the site reads it: URL-safe, unpadded.
    var base64URL: String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
