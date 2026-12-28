// What the chat's store asks of the rest of the app, for `chat-store-check.sh`.
// Linux only, never in the app. `SiteClient` talks through a real URLSession, so
// the tests' stand-in for the site answers it as it does on a Mac.
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import UIKit

enum SRHaptic {
    static func ok() {}
    static func bad() {}
    static func tap() {}
}

struct PendingAttachment: Identifiable {
    enum State: Equatable { case uploading, ready(ChatAttachment), failed(String) }
    let id = UUID()
    let filename: String
    let mimeType: String
    let preview: UIImage?
    var state = State.uploading
    var uploaded: ChatAttachment? { if case .ready(let row) = state { return row }; return nil }
    init(filename: String, mimeType: String, preview: UIImage?) {
        self.filename = filename
        self.mimeType = mimeType
        self.preview = preview
    }
}

enum ChatUpload {
    static func photo(_ image: UIImage) -> (data: Data, preview: UIImage)? { nil }
    static func downscaled(_ data: Data) -> UIImage? { nil }
}

@MainActor final class AttachmentImages {
    static let shared = AttachmentImages()
    func put(_ image: UIImage, for id: String) {}
}

enum ThreadIndex { static func update(_ threads: [Conversation]) {} }

struct ViewedPerson { let email: String }
@MainActor final class AccessStore {
    static let shared = AccessStore()
    var viewingAs: ViewedPerson? = nil
}

/// The app's own keeps the answer on the phone; here it is a yes until told otherwise.
@MainActor final class AIConsent {
    static let shared = AIConsent()
    static let refusal = "Not without a yes."
    private(set) var allowed = true
    func allow() { allowed = true }
    func withdraw() { allowed = false }
}

enum VoiceTranscriber { static func transcribe(_ data: Data) async -> String? { nil } }
enum SRDemo { static let isOn = false }
enum SRDemoFixtures { static let threadMarks: [String: Set<JkaiRowMark>] = [:] }

@MainActor final class WaitingStore {
    static let shared = WaitingStore()
    func stir() {}
}

enum AlertActions { static let approve = "sr.gate.approve", reject = "sr.gate.reject", reply = "sr.gate.reply" }

/// Nobody is here to look at the phone, so there is never a yes.
@MainActor final class Presence {
    enum Failure: Error, Equatable { case cancelled }
    static let shared = Presence()
    /// How long the prompt is up before the face is known. Nil: nobody is here.
    var takes: Double?
    func prove(_ action: String, _ subject: String, reason: String) async throws -> PresenceProof {
        guard let takes else { throw Failure.cancelled }
        try? await Task.sleep(for: .seconds(takes))
        return PresenceProof(at: 0, sig: "yes")
    }
    func refused() {}
}

/// A site in memory (`MemorySite`): it pushes frames as they come, as the real
/// one does, and is as slow or as absent as it is told to be.
@MainActor protocol PretendSite: AnyObject {
    func reply(_ path: String, _ method: String, _ body: Data?) async throws -> (Int, Data)
    func stream(_ job: String, after: Int?) -> AsyncThrowingStream<SiteClient.StreamFrame, Error>
}

@MainActor final class SiteClient {
    static let shared = SiteClient()
    var pretend: PretendSite?
    struct StreamFrame { let id: Int?; let json: [String: Any]; let data: Data }

    private var token: String?
    private var session = URLSession(configuration: .ephemeral)
    var isPaired: Bool { token != nil }

    func useLiveTransport(_ protocols: [AnyClass]) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = protocols
        session = URLSession(configuration: configuration)
    }

    @discardableResult func pretendPaired(_ credential: String?) -> String? {
        defer { token = credential }
        return token
    }

    func exchange(_ path: String, method: String, body: Data? = nil, timeout: TimeInterval? = nil) async throws -> (Data, HTTPURLResponse) {
        try await reach(path, method, body)
    }

    func call(_ path: String, method: String, body: Data? = nil) async throws -> Data {
        let (data, response) = try await reach(path, method, body)
        try check(data, response)
        return data
    }

    func send<T: Decodable>(_ path: String, method: String = "GET", body: Data? = nil, asSelf: Bool = false, timeout: TimeInterval? = nil) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await call(path, method: method, body: body))
    }

    func postTurn(_ body: Data) async throws -> (status: Int, body: Data, retryAfter: String?) {
        let (data, response) = try await reach("api/workflows/orchestrator/chat", "POST", body)
        return (response.statusCode, data, response.value(forHTTPHeaderField: "Retry-After"))
    }

    func upload<T: Decodable>(_ path: String, file: Data, filename: String, mimeType: String, fields: [String: String]) async throws -> T {
        throw SiteError.unpaired
    }

    func events(after: Int? = nil) throws -> AsyncThrowingStream<StreamFrame, Error> { AsyncThrowingStream { $0.finish() } }

    func stream(jobId: String, after: Int? = nil) throws -> AsyncThrowingStream<StreamFrame, Error> {
        if let pretend { return pretend.stream(jobId, after: after) }
        return AsyncThrowingStream { out in
            let work = Task {
                do {
                    let (data, response) = try await self.reach("api/workflows/orchestrator/chat/stream?jobId=\(jobId)", "GET", nil, after: after)
                    try self.check(data, response)
                    var id: Int?
                    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
                        if line.hasPrefix("id: ") {
                            id = Int(line.dropFirst(4))
                        } else if line.hasPrefix("data: ") {
                            let frame = Data(line.dropFirst(6).utf8)
                            if let json = try? JSONSerialization.jsonObject(with: frame) as? [String: Any] {
                                out.yield(StreamFrame(id: id, json: json, data: frame))
                            }
                            id = nil
                        }
                    }
                    out.finish()
                } catch {
                    out.finish(throwing: error)
                }
            }
            out.onTermination = { _ in work.cancel() }
        }
    }

    // Linux has no `data(for:)` of its own before Swift 6's Foundation.
    private func reach(_ path: String, _ method: String, _ body: Data?, after: Int? = nil) async throws -> (Data, HTTPURLResponse) {
        guard token != nil, let url = URL(string: "https://site.invalid/" + path) else { throw SiteError.unpaired }
        if let pretend {
            let (status, data) = try await pretend.reply(path, method, body)
            return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: [:])!)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        if let after { request.setValue(String(after), forHTTPHeaderField: "Last-Event-ID") }
        let sent = request, session = session
        return try await withCheckedThrowingContinuation { done in
            session.dataTask(with: sent) { data, response, error in
                if let data, let response = response as? HTTPURLResponse {
                    done.resume(returning: (data, response))
                } else {
                    done.resume(throwing: error ?? URLError(.badServerResponse))
                }
            }.resume()
        }
    }

    private func check(_ data: Data, _ response: HTTPURLResponse) throws {
        if response.statusCode == 401 { throw SiteError.expired }
        guard (200..<300).contains(response.statusCode) else {
            throw SiteError.status(response.statusCode, String(decoding: data, as: UTF8.self))
        }
    }
}

func parseTimestamp(_ text: String) -> Date? {
    let precise = ISO8601DateFormatter()
    precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return precise.date(from: text) ?? ISO8601DateFormatter().date(from: text)
}
