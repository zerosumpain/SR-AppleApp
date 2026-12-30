// The site client, as far as research's API and stores ask of it, for
// `research-check.sh`. Linux only, never in the app.
import Foundation

struct SiteAsk: Equatable {
    let method: String
    let path: String
}

@MainActor
final class SiteClient {
    static let shared = SiteClient()
    var asked: [SiteAsk] = []
    /// What the pretend site answers: a status and a body.
    var answer: (SiteAsk) -> (Int, String) = { _ in (404, "") }

    private func ask(_ method: String, _ path: String) throws -> Data {
        let asked = SiteAsk(method: method, path: path)
        self.asked.append(asked)
        let (status, body) = answer(asked)
        if status == 401 { throw SiteError.expired }
        guard (200..<300).contains(status) else { throw SiteError.status(status, body) }
        return Data(body.utf8)
    }

    func send<T: Decodable>(_ path: String, method: String = "GET", body: Data? = nil, timeout: TimeInterval? = nil) async throws -> T {
        try JSONDecoder().decode(T.self, from: ask(method, path))
    }

    @discardableResult func post(_ path: String, body: Data) async throws -> Data { try ask("POST", path) }
    @discardableResult func call(_ path: String, method: String, body: Data? = nil) async throws -> Data { try ask(method, path) }
    func bytes(_ path: String) async throws -> Data { try ask("GET", path) }
}
