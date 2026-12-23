import Combine
import Foundation

/// One of the health reads (`ReadModels.swift`), by its path.
///
/// Each is an addition to its page and may fail on its own: the page then does
/// without that part. The last answer is kept while the app runs, so a page
/// opened again draws at once and is brought up to date under the reader.
@MainActor
final class ReadStore<Answer: Decodable>: ObservableObject {
    @Published private(set) var value: Answer?
    @Published private(set) var state: TrailLoad = .idle

    let path: String
    private let client = SiteClient.shared
    private let reading = SharedRead()

    init(_ path: String) {
        self.path = path
        value = ReadShelf.shared.answers[path] as? Answer
    }

    /// The first answer, or the refusal, is in.
    var settled: Bool { value != nil || (state != .idle && state != .loading) }

    func load(fresh: Bool = false) async {
        guard AccessStore.ownerSite else { return }
        await reading.join(again: fresh) { await self.read(fresh: fresh) }
    }

    private func read(fresh: Bool) async {
        state = .loading
        do {
            let answer: Answer = try await client.send(path + (fresh ? "?fresh=1" : ""))
            value = answer
            ReadShelf.shared.answers[path] = answer
            state = .loaded
        } catch {
            // What is on the page stays on it: a refresh that failed is no
            // reason to blank what was readable a moment ago.
            state = value == nil ? TrailLoad.from(error) : .loaded
        }
    }
}

/// The answers so far. In memory only, and gone when the phone is signed out.
@MainActor
final class ReadShelf {
    static let shared = ReadShelf()
    fileprivate(set) var answers: [String: Any] = [:]

    func clear() { answers = [:] }
}
