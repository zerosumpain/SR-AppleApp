import Foundation

// Research from the share sheet, over the wire, with the shelf's credential —
// as "Add to a trip" does (ShareTrips.swift). One request per thing sent, and
// nothing queued: a run is started by the site or not at all.

enum ResearchSharePost {
    enum Outcome: Equatable {
        /// The site's own words about what it did, when it gave any.
        case sent(String?)
        case notSignedIn
        case refused(String)
        case unreachable
    }

    /// Nil without a credential, an answer or a site that has Research.
    static func board() async -> ResearchShareBoard? {
        guard FamilyShelf.load(Bool.self, .researchAllowed) == true, let (origin, token) = credential() else { return nil }
        var request = URLRequest(url: origin.appending(path: ResearchShare.boardPath))
        request.timeoutInterval = 10
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(ResearchShareBoard.self, from: data)
    }

    static func send(_ path: String, _ body: some Encodable) async -> Outcome {
        guard let (origin, token) = credential(), let data = try? JSONEncoder().encode(body) else { return .notSignedIn }
        var request = URLRequest(url: origin.appending(path: path))
        request.httpMethod = "POST"
        request.httpBody = data
        // A quick answer is started and left to run, but may take a moment.
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        guard let (reply, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else { return .unreachable }
        let json = try? JSONSerialization.jsonObject(with: reply) as? [String: Any]
        switch http.statusCode {
        case 200..<300:
            return .sent(json?["message"] as? String)
        case 401:
            return .notSignedIn
        case 404:
            return .refused("That is not there, or the site needs to be updated first.")
        case 400..<500:
            return .refused(json?["error"] as? String ?? "Research would not take that.")
        default:
            return .unreachable
        }
    }

    private static func credential() -> (URL, String)? {
        guard let credential = FamilyShelf.load(FamilyWidgetCredential.self, .credential),
              let origin = URL(string: credential.origin), origin.scheme == "https" else { return nil }
        return (origin, credential.token)
    }
}
