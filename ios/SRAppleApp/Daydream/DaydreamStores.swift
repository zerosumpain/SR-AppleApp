import Foundation
import Combine
import SwiftUI

/// The reader's verdicts on notes, shared by every screen that shows one.
///
/// One instance for the app, not one per screen: a health-plan note can sit on
/// Today AND on the Health tab, and a thumbs-up given on one must already be
/// showing on the other.
///
/// Optimistic. The chosen verdict shows the moment it is tapped; if the POST
/// fails it goes back to what it was and the row says, quietly, that it did
/// not save. No banner — a lost thumbs-up is not worth interrupting anybody.
@MainActor
final class NoticedFeedback: ObservableObject {
    static let shared = NoticedFeedback()

    /// Verdicts given on this phone, over whatever the note arrived with.
    @Published private(set) var chosen: [String: DaydreamVerdict] = [:]
    /// Notes whose last verdict did not reach the site.
    @Published private(set) var failed: Set<String> = []
    @Published private(set) var sending: Set<String> = []
    /// Notes rated here whose moment on screen is over.
    @Published private(set) var settled: Set<String> = []
    /// Notes rated here that stay where they are, showing the answer, until
    /// the reader leaves the screen or pulls to refresh. Taking a card away
    /// on a timer moved the list under the reader's eye while they were
    /// already reading the next one.
    @Published private(set) var held: Set<String> = []
    /// Reasons given on this phone, over whatever the note arrived with.
    @Published private(set) var reasons: [String: DaydreamReason] = [:]

    private let client = SiteClient.shared

    func verdict(for note: DaydreamNote) -> DaydreamVerdict? {
        chosen[note.id] ?? note.feedback
    }

    /// Whether a note still belongs on screen: not yet rated, or rated here
    /// since the screen opened and still showing the answer. A note that arrives already
    /// rated (on the site, or on this phone before a relaunch) is done.
    func isShowing(_ note: DaydreamNote) -> Bool {
        if settled.contains(note.id) { return false }
        if chosen[note.id] != nil { return true }
        return note.feedback == nil
    }

    func didFail(_ note: DaydreamNote) -> Bool { failed.contains(note.id) }

    /// Rated on this screen, and staying put until the reader moves on.
    func isHeld(_ note: DaydreamNote) -> Bool { held.contains(note.id) }

    /// "Not now" files the note on the site. A note that arrived filed is
    /// gone; one filed here stays where it is until it settles.
    func isFiledNotNow(_ note: DaydreamNote) -> Bool {
        reason(for: note) == .notNow && !held.contains(note.id)
    }

    /// The reader has moved on — left the screen, or pulled to refresh. The
    /// cards rated meanwhile go now, all at once, when nothing is being read.
    func settleHeld() {
        guard !held.isEmpty else { return }
        settled.formUnion(held)
        held.removeAll()
    }

    func reason(for note: DaydreamNote) -> DaydreamReason? {
        reasons[note.id] ?? note.reason
    }

    /// Record why. A "yes" or "no" reason also sets that verdict, as the site
    /// does; "Not now" files the note with no verdict, so it leaves the list
    /// once the reader moves on.
    /// Optimistic, like `record`, and quiet when it fails.
    func give(_ reason: DaydreamReason, for note: DaydreamNote) async {
        guard self.reason(for: note) != reason, !sending.contains(note.id) else { return }
        let previousReason = reasons[note.id]
        let previousVerdict = chosen[note.id]
        reasons[note.id] = reason
        if let verdict = reason.verdict { chosen[note.id] = verdict }
        failed.remove(note.id)
        sending.insert(note.id)
        defer { sending.remove(note.id) }
        do {
            let body = try JSONEncoder().encode(DaydreamReasonRequest(id: note.id, reason: reason))
            let reply = try await client.post("api/native/daydream/feedback", body: body)
            if let answer = try? JSONDecoder().decode(FeedbackReply.self, from: reply), answer.ok == false {
                throw SiteError.message("The site did not keep that.")
            }
        } catch {
            reasons[note.id] = previousReason
            chosen[note.id] = previousVerdict
            failed.insert(note.id)
            return
        }
        held.insert(note.id)
    }

    /// Record a verdict. Choosing the verdict already standing is a no-op —
    /// the contract has no "clear", so a second tap must not pretend to undo.
    func record(_ verdict: DaydreamVerdict, for note: DaydreamNote) async {
        let previous = self.verdict(for: note)
        guard previous != verdict, !sending.contains(note.id) else { return }
        chosen[note.id] = verdict
        failed.remove(note.id)
        sending.insert(note.id)
        defer { sending.remove(note.id) }
        do {
            let body = try JSONEncoder().encode(DaydreamFeedbackRequest(id: note.id, verdict: verdict))
            let reply = try await client.post("api/native/daydream/feedback", body: body)
            // `{ "ok": false }` with a 200 is still a refusal.
            if let answer = try? JSONDecoder().decode(FeedbackReply.self, from: reply), answer.ok == false {
                throw SiteError.message("The site did not keep that.")
            }
        } catch {
            chosen[note.id] = previous
            failed.insert(note.id)
            return
        }
        held.insert(note.id)
    }

    private struct FeedbackReply: Decodable { let ok: Bool? }
}

/// The Health tab's notes: `api/native/daydream?scope=health&limit=5`.
///
/// Silent by design. The Health tab has an answer for a health service that is
/// down; it does not need a second error card for a list of observations. A
/// failed call is an empty list, and an empty list is no section at all.
@MainActor
final class HealthNoticedStore: ObservableObject {
    @Published private(set) var notes: [DaydreamNote] = []

    private let client = SiteClient.shared
    /// Insights draws what Health's front page asked for: see `HealthHubStore`.
    private let reading = SharedRead()

    func load() async {
        guard AccessStore.ownerSite else { return }
        await reading.join { await self.read() }
    }

    private func read() async {
        do {
            let feed: DaydreamFeed = try await client.send("api/native/daydream?scope=health&limit=5")
            notes = Array(feed.notes.prefix(5))
        } catch let error as URLError where error.code == .cancelled {
            // The tab went away mid-request. Not an answer; keep what was there.
        } catch is CancellationError {
        } catch {
            notes = []
        }
    }
}

/// Which list the Daydream page shows.
enum DaydreamFilter: String, CaseIterable, Hashable {
    case decide, motion, done, all

    var label: String {
        switch self {
        case .decide: return "To decide"
        case .motion: return "In motion"
        case .done: return "Done"
        case .all: return "All"
        }
    }

    var bucket: DaydreamBucket? {
        switch self {
        case .decide: return .decide
        case .motion: return .motion
        case .done: return .done
        case .all: return nil
        }
    }
}

/// Every note the phone has seen lately, for Today's Daydream tile and the
/// Daydream page in More: `api/native/daydream?detail=1&limit=40`.
///
/// One instance, because the tile and the page must agree on how many are
/// waiting. Today's own payload seeds it (two notes, no second request), and
/// the page reads the longer list when it opens. Today's notes are merged by
/// id: its five-minute re-read carries only the latest two, and must not
/// shrink a list the page already fetched. The page's own read replaces the
/// list, because it carries every note waiting for a call: one it leaves out
/// was filed or hidden somewhere else.
///
/// `detail=1` adds the next step, the sources, where each note is in the
/// process, and the `pipeline` and `impact` blocks. An older server ignores
/// the flag and sends plain notes; everything then falls back to what the
/// phone can work out for itself, and the counts and the Impact card hide.
@MainActor
final class DaydreamStore: ObservableObject {
    static let shared = DaydreamStore()

    @Published private(set) var notes: [DaydreamNote] = []
    @Published private(set) var loading = false
    /// Whether the page's own read has answered at least once.
    @Published private(set) var loaded = false
    /// The site's counts, over every note. `nil` from an older server.
    @Published private(set) var pipeline: DaydreamPipeline?
    /// The score. `nil` from an older server, or when the site has none yet.
    @Published private(set) var impact: DaydreamImpact?
    /// The list the page should open on next — a deep link to a double-check
    /// opens "All", so the note it belongs to is on screen whatever its list.
    @Published var requestedFilter: DaydreamFilter?

    static let pageLimit = 40
    private let client = SiteClient.shared

    /// Newest first, one row per id; a later copy of a note wins (it carries
    /// the latest verdict) — except that a plain copy never erases what a
    /// detailed one knew (`DaydreamNote.merged`).
    nonisolated static func merge(_ held: [DaydreamNote], _ incoming: [DaydreamNote]) -> [DaydreamNote] {
        var byId: [String: DaydreamNote] = [:]
        for note in held { byId[note.id] = note }
        for note in incoming { byId[note.id] = byId[note.id].map { $0.merged(with: note) } ?? note }
        return byId.values.sorted { lhs, rhs in
            lhs.createdAt == rhs.createdAt ? lhs.id < rhs.id : lhs.createdAt > rhs.createdAt
        }
    }

    func seed(_ feed: DaydreamFeed?) {
        guard let feed, !feed.notes.isEmpty else { return }
        let filed = DaydreamShelf.shared.filed
        notes = Self.merge(notes, feed.notes.filter { !filed.contains($0.id) })
    }

    /// Filed or hidden here, and the site agreed: gone from the list and from
    /// its count together, so the two never disagree while the page is open.
    func drop(_ note: DaydreamNote) {
        guard let held = notes.first(where: { $0.id == note.id }) else { return }
        notes.removeAll { $0.id == held.id }
        pipeline = pipeline?.without(held.bucket)
    }

    /// What Home names beside "to decide": the newest note that is waiting,
    /// not the newest note, which may have been answered already.
    var firstToDecide: DaydreamNote? {
        notes.first { $0.bucket == .decide && NoticedFeedback.shared.verdict(for: $0) == nil }
    }

    /// Silent, like the Health tab's: a failed read keeps what Today seeded.
    func load() async {
        guard AccessStore.ownerSite, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let feed: DaydreamFeed = try await client.send("api/native/daydream?detail=1&limit=\(Self.pageLimit)")
            // An older server sends no counts, and only its newest notes.
            notes = Self.merge(feed.pipeline == nil ? notes : [], feed.notes)
            pipeline = feed.pipeline
            impact = feed.impact
            DaydreamShelf.shared.count = feed.stale
        } catch let error as URLError where error.code == .cancelled {
        } catch is CancellationError {
        } catch {
        }
        loaded = true
    }

    // MARK: - Lists and counts, as the phone sees them now

    /// The list a note sits in right now: the site's answer, moved by
    /// anything done on this phone since it was read. A note answered here
    /// stays in its list, showing the answer, until it settles — when the
    /// reader leaves the screen or pulls to refresh, as on Health.
    func bucket(for note: DaydreamNote, feedback: NoticedFeedback, commissions: CommissionStore) -> DaydreamBucket {
        let verdict = feedback.verdict(for: note)
        let live = commissions.commission(for: note)?.state
        let state = live ?? note.commissionState
        // A ruling given here ("It's wrong") answers the note too.
        let rulings = DaydreamRulings.shared
        let solutions = DaydreamSolutions.shared
        let ruledHere = rulings.ruledHere(note) || DaydreamActions.shared.act(for: note) != note.act || solutions.pressedHere(note)
        guard verdict != note.feedback || state != note.commissionState || ruledHere else { return note.bucket }
        let acted = DaydreamActions.shared.act(for: note)?.status
        let ruled = rulings.review(for: note)?.byOwner == true || acted == .done || acted == .sent
            || solutions.solution(for: note)?.state == .done
        let now = DaydreamNote.derivedBucket(feedback: verdict, commissionState: state, ruled: ruled)
        // Answered here: it stays where it is, showing the answer, until the
        // next read moves it — as a rating does while it settles.
        if now == .done, note.bucket == .decide, feedback.isShowing(note) || ruledHere { return .decide }
        return now
    }

    /// The four counts on the strip: the site's, moved by this phone. `nil`
    /// from an older server, which sends none.
    func counts(feedback: NoticedFeedback, commissions: CommissionStore) -> DaydreamPipeline? {
        pipeline?.adjusted(for: notes) { bucket(for: $0, feedback: feedback, commissions: commissions) }
    }

    /// How many notes wait for a call: the site's count when it sent one,
    /// else the ones this phone holds.
    func toDecide(feedback: NoticedFeedback, commissions: CommissionStore) -> Int {
        if let counts = counts(feedback: feedback, commissions: commissions) { return counts.decide }
        return notes.filter { bucket(for: $0, feedback: feedback, commissions: commissions) == .decide }.count
    }
}
