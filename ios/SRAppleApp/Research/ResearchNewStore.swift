import Foundation
import Combine

/// Whether research has something new, for the one line on Home. Read with
/// Home's other boards, never on a timer of its own.
@MainActor
final class ResearchNewStore: ObservableObject {
    static let shared = ResearchNewStore()

    @Published private(set) var new: ResearchNew?
    /// Whose answer is on its way: one asked for before a reset is dropped.
    private var turn = 0

    /// Somebody else is looking now.
    func reset() {
        turn += 1
        new = nil
    }

    /// `allowed`: this person has Research. An older site answers 404, which is
    /// nothing new; a lost signal leaves what was last read.
    func load(allowed: Bool) async {
        guard allowed else { reset(); return }
        let asked = turn
        do {
            let got = try await ResearchAPI.whatIsNew()
            if asked == turn { new = got }
        } catch {
            guard asked == turn else { return }
            let status = (error as? SiteError)?.status
            if status == 401 || status == 403 || status == 404 { new = nil }
        }
    }
}
