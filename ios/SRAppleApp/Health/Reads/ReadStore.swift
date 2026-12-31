import Combine
import Foundation
import UIKit

/// One of the health reads (`ReadModels.swift`), by its path.
///
/// Each is an addition to its page and may fail on its own: the page then does
/// without that part. The last answer is kept while the app runs, so a page
/// opened again draws at once and is brought up to date under the reader.
///
/// They say "this morning" and "yesterday", so another day's is not drawn as
/// today's: it waits until today's cannot be had, and then says which day it is
/// from (`asOf`). A page the phone was put away on is read again when it is
/// taken out.
@MainActor
final class ReadStore<Answer: Decodable & ReadDated>: ObservableObject {
    @Published private(set) var value: Answer?
    @Published private(set) var state: TrailLoad = .idle
    /// The first answer, or the refusal, is in. It stays in while it is asked
    /// for again: a page that could be read does not go back to waiting.
    @Published private(set) var settled: Bool

    let path: String
    private let client = SiteClient.shared
    private let reading = SharedRead()
    private var readAt: Date?
    /// When something was last saved: a read that set out before it is old news.
    private var tookAt: Date?
    private var woken: AnyCancellable?

    init(_ path: String) {
        self.path = path
        let kept = ReadShelf.shared.answers[path] as? Answer
        let today = kept.flatMap { Self.asOf($0) == nil ? $0 : nil }
        value = today
        settled = today != nil
        woken = NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in Task { @MainActor [weak self] in await self?.wake() } }
    }

    /// "Tue 22 Dec at 22:14", when what is on the page is another day's.
    var asOf: String? { value.flatMap { Self.asOf($0) } }

    private static func asOf(_ answer: Answer) -> String? { SRDemo.isOn ? nil : ReadWords.asOf(answer.generatedAt) }

    func load(fresh: Bool = false) async {
        guard AccessStore.ownerSite else { return }
        await reading.join(again: fresh) { await self.read(fresh: fresh) }
    }

    /// The page as it stands after something was saved, which the site answers
    /// with, so there is nothing to ask for again.
    func take(_ answer: Answer) {
        value = answer
        tookAt = Date()
        readAt = tookAt
        ReadShelf.shared.answers[path] = answer
        state = .loaded
        settled = true
    }

    /// Long enough since the last for there to be something new.
    private func wake() async {
        guard settled, readAt.map({ Date().timeIntervalSince($0) > 300 }) ?? true else { return }
        await load()
    }

    private func read(fresh: Bool) async {
        state = .loading
        let asked = Date()
        do {
            let answer: Answer = try await client.send(path + (fresh ? "\(path.contains("?") ? "&" : "?")fresh=1" : ""))
            guard tookAt.map({ $0 < asked }) ?? true else { return state = .loaded }
            value = answer
            readAt = Date()
            ReadShelf.shared.answers[path] = answer
            state = .loaded
        } catch {
            // What is on the page stays on it: a refresh that failed is no
            // reason to blank what was readable a moment ago. Nor is there one
            // to hide yesterday's, once it says that it is yesterday's.
            let why = TrailLoad.from(error)
            if case .missing = why {} else if value == nil { value = ReadShelf.shared.answers[path] as? Answer }
            state = value == nil ? why : .loaded
        }
        settled = true
    }
}

/// The answers so far. In memory only, and gone when the phone is signed out.
@MainActor
final class ReadShelf {
    static let shared = ReadShelf()
    fileprivate(set) var answers: [String: Any] = [:]

    func clear() { answers = [:] }
}
