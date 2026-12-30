import Foundation
import Combine

/// What a failed call says on a research screen.
func researchTrouble(_ error: Error, one: Bool = false) -> String {
    if case SiteError.expired = error { return ResearchWords.trouble(status: 401, message: "") }
    return ResearchWords.trouble(status: (error as? SiteError)?.status, message: error.localizedDescription, one: one)
}

/// A screen left while its request was on its way is not a failure.
private func cancelled(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled
}

/// The board: ask, what is working, what is new, and every run.
@MainActor
final class ResearchBoardStore: ObservableObject {
    @Published private(set) var board: ResearchBoard?
    /// The list under it: the board's own, or what a search or filter found.
    @Published private(set) var runs: [ResearchRow] = []
    @Published private(set) var next: String?
    @Published private(set) var loading = false
    @Published private(set) var starting = false
    @Published var search = ""
    @Published var status = ""
    /// Why nothing was started.
    @Published var message: String?
    /// Why the last read failed: gone as soon as one works.
    @Published private(set) var trouble: String?

    var said: String? { message ?? trouble }
    func hush() { message = nil; trouble = nil }

    var narrowed: Bool { !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !status.isEmpty }

    func load() async {
        loading = true
        defer { loading = false }
        do {
            let got = try await ResearchAPI.board()
            board = got
            hush()
            if narrowed { await find() } else { runs = got.runs; next = got.nextCursor }
        } catch {
            guard !cancelled(error) else { return }
            trouble = researchTrouble(error)
        }
    }

    /// The list for the words typed and the filter chosen.
    func find() async {
        let q = search, status = status
        guard narrowed else {
            runs = board?.runs ?? []
            next = board?.nextCursor
            return
        }
        do {
            let got = try await ResearchAPI.library(q: q, status: status, cursor: nil)
            guard q == search, status == self.status else { return }
            runs = got.runs
            next = got.nextCursor
            trouble = nil
        } catch {
            guard !cancelled(error) else { return }
            trouble = researchTrouble(error)
        }
    }

    func more() async {
        guard let cursor = next, !loading else { return }
        let q = search, status = status
        loading = true
        defer { loading = false }
        do {
            let got = try await ResearchAPI.library(q: q, status: status, cursor: cursor)
            // Searched, filtered or read again meanwhile: this page is of the old list.
            guard q == search, status == self.status, cursor == next else { return }
            let had = Set(runs.map(\.id))
            runs += got.runs.filter { !had.contains($0.id) }
            next = got.nextCursor
            trouble = nil
        } catch {
            guard !cancelled(error) else { return }
            trouble = researchTrouble(error)
        }
    }

    /// The new run's id, or nil with `message` saying why not.
    func start(_ ask: ResearchAsk) async -> String? {
        guard !starting else { return nil }
        starting = true
        defer { starting = false }
        do {
            let got = try await ResearchAPI.start(ask)
            message = nil
            return got.id
        } catch {
            message = researchTrouble(error)
            return nil
        }
    }
}

/// One run. `follow()` reads it again, slowly, only while its screen asks.
@MainActor
final class ResearchRunStore: ObservableObject {
    let id: String
    @Published private(set) var run: ResearchRun?
    @Published private(set) var updates: [ResearchUpdate] = []
    @Published private(set) var busy = false
    /// Deleted, or not this reader's.
    @Published private(set) var gone = false
    /// What something done to it came to.
    @Published var message: String?
    /// Why the last read failed: gone as soon as one works.
    @Published private(set) var trouble: String?
    private var version: String?
    private var seenNew: Set<String> = []
    /// The updates already on the screen.
    private var shown: Set<String> = []
    /// Something was read here that the site has not been told of.
    private var unmarked = false
    /// The phone was refused: asking again would only be refused again.
    private var refused = false

    init(id: String) { self.id = id }

    var said: String? { message ?? trouble }
    func hush() { message = nil; trouble = nil }

    func load() async {
        do {
            let reply = try await ResearchAPI.run(id, since: run == nil ? nil : version)
            refused = false
            trouble = nil
            if let got = reply.run {
                // First read, something added, or finished while it was watched.
                // Not every change: marking it seen is itself one.
                if run == nil || (run?.live == true && !got.live) || got.updates.contains(where: { !shown.contains($0.id) }) { unmarked = true }
                shown.formUnion(got.updates.map(\.id))
                run = got
                updates = ResearchWords.keepNew(got.updates, seen: &seenNew)
                version = reply.version
            }
            if unmarked {
                unmarked = false
                // On its own task: this one is begun again as soon as the run
                // is seen to be running, which would cancel the mark.
                Task {
                    do { try await ResearchAPI.seen(id) } catch { unmarked = true }
                }
            }
        } catch {
            guard !cancelled(error) else { return }
            if (error as? SiteError)?.status == 404 { gone = true }
            if (error as? SiteError)?.status == 401 { refused = true }
            trouble = researchTrouble(error, one: true)
        }
    }

    /// Every 5 or 15 seconds while it runs; returns when it stops, or when the
    /// screen's task is cancelled. Nothing follows it with the screen gone.
    func follow() async {
        while !Task.isCancelled, !gone, !refused, let run,
              let wait = ResearchWords.pollSeconds(status: run.status, live: run.live) {
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled { return }
            await load()
        }
    }

    /// One thing done to the run: its own words said, and the run read again.
    private func act(_ what: () async throws -> String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            message = try await what()
        } catch {
            message = researchTrouble(error, one: true)
        }
        await load()
    }

    func control(_ action: String) async {
        await act { try await ResearchAPI.control(id, action).note }
    }

    func add(_ text: String) async -> Bool {
        let input = ResearchWords.readInput(text)
        var done = false
        await act {
            let got = try await ResearchAPI.add(id, input)
            done = true
            return got.message
        }
        return done
    }

    struct FollowUp: Equatable {
        /// The site took the question, as a new run or as part of this one.
        var taken = false
        var newRun: String?
    }

    /// "Look into this", or a follow-up.
    func follow(up question: String) async -> FollowUp {
        var out = FollowUp()
        await act {
            let got = try await ResearchAPI.followUp(id, question)
            out = FollowUp(taken: true, newRun: got.newRun ? got.runId : nil)
            return got.message
        }
        return out
    }

    func delete() async -> Bool {
        do {
            try await ResearchAPI.delete(id)
            gone = true
            return true
        } catch {
            message = researchTrouble(error, one: true)
            return false
        }
    }
}

/// A run's findings, a page at a time.
@MainActor
final class ResearchFindingsStore: ObservableObject {
    let id: String
    @Published private(set) var items: [ResearchFinding] = []
    @Published private(set) var next: Int?
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published var standing: String
    @Published var dismissed = false
    @Published var message: String?
    /// These findings and no others, whatever their standing.
    let only: [String]

    init(id: String, standing: String? = nil, only: [String] = []) {
        self.id = id
        self.standing = standing ?? ""
        self.only = only
    }

    func load(more: Bool = false) async {
        if more && (loading || next == nil) { return }
        let standing = standing, dismissed = dismissed
        loading = true
        defer { loading = false }
        do {
            if !only.isEmpty {
                var got: [ResearchFinding] = []
                for one in only { got.append(try await ResearchAPI.finding(id, one)) }
                items = got
                loaded = true
                message = nil
                return
            }
            let page = try await ResearchAPI.findings(id, offset: more ? next ?? 0 : 0, standing: standing.isEmpty ? nil : standing, dismissed: dismissed)
            guard standing == self.standing, dismissed == self.dismissed else { return }
            items = more ? items + page.items : page.items
            next = page.next
            loaded = true
            message = nil
        } catch {
            guard !cancelled(error) else { return }
            message = researchTrouble(error, one: true)
        }
    }

    func setDismissed(_ finding: ResearchFinding, _ value: Bool) async {
        do {
            try await ResearchAPI.setDismissed(id, finding: finding.id, value)
            await load()
        } catch {
            message = researchTrouble(error, one: true)
        }
    }
}

/// A run's sources, a page at a time.
@MainActor
final class ResearchSourcesStore: ObservableObject {
    let id: String
    @Published private(set) var items: [ResearchSourceRow] = []
    @Published private(set) var next: Int?
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published var search = ""
    @Published var message: String?

    init(id: String) { self.id = id }

    func load(more: Bool = false) async {
        if more && (loading || next == nil) { return }
        let q = search
        loading = true
        defer { loading = false }
        do {
            let page = try await ResearchAPI.sources(id, offset: more ? next ?? 0 : 0, q: q)
            guard q == search else { return }
            items = more ? items + page.items : page.items
            next = page.next
            loaded = true
            message = nil
        } catch {
            guard !cancelled(error) else { return }
            message = researchTrouble(error, one: true)
        }
    }
}

/// One source: its quotes, its kept text when asked for, watch and keep.
@MainActor
final class ResearchSourceStore: ObservableObject {
    let runId: String
    let sourceId: String
    @Published private(set) var source: ResearchSource?
    /// The kept text in paragraphs, once asked for.
    @Published private(set) var text: [String] = []
    @Published private(set) var textCut = false
    @Published private(set) var busy = false
    @Published var message: String?
    /// Why the last read failed: gone as soon as one works.
    @Published private(set) var trouble: String?

    var said: String? { message ?? trouble }
    func hush() { message = nil; trouble = nil }

    init(_ ref: ResearchSourceRef) {
        runId = ref.runId
        sourceId = ref.sourceId
    }

    func load() async {
        do {
            source = try await ResearchAPI.source(runId, sourceId)
            trouble = nil
        } catch {
            guard !cancelled(error) else { return }
            trouble = researchTrouble(error, one: true)
        }
    }

    func readText() async {
        await act {
            let got = try await ResearchAPI.source(runId, sourceId, text: true)
            text = (got.text ?? "").components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            textCut = got.textCut
            return text.isEmpty ? "There is no kept text for this one." : nil
        }
    }

    func watch(everyHours: Int) async {
        await act {
            try await ResearchAPI.watch(runId, sourceId, everyHours: everyHours, important: true)
            return "Watching it. You are told when it changes."
        }
        await load()
    }

    func unwatch() async {
        await act {
            try await ResearchAPI.unwatch(runId, sourceId)
            return "No longer watched."
        }
        await load()
    }

    func keep() async {
        await act {
            let got = try await ResearchAPI.keep(runId, sourceId)
            return got.folder.isEmpty ? "Kept in Drive." : "Kept in Drive, in \(got.folder)."
        }
    }

    private func act(_ what: () async throws -> String?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            message = try await what()
        } catch {
            message = researchTrouble(error, one: true)
        }
    }
}

/// A run's graph, drawn as Drive's is, and the list of reasons beside it.
@MainActor
final class ResearchConnectionsStore: ObservableObject {
    let id: String
    @Published private(set) var graph: ThingGraph?
    @Published private(set) var current: ThingAbout?
    @Published private(set) var list: ResearchConnections?
    @Published private(set) var added: [String] = []
    @Published private(set) var opening: String?
    @Published var message: String?
    /// Why the last read failed: gone as soon as one works.
    @Published private(set) var trouble: String?

    init(id: String) { self.id = id }

    var said: String? { message ?? trouble }
    func hush() { message = nil; trouble = nil }

    func load() async {
        do {
            list = try await ResearchAPI.connections(id)
            trouble = nil
        } catch {
            guard !cancelled(error) else { return }
            trouble = researchTrouble(error, one: true)
        }
        guard graph == nil else { return }
        // A run with nothing in the graph yet is no error: the list says it.
        guard let about = try? await ResearchAPI.graph(id) else { return }
        current = about
        graph = ThingGraph(id: about.id, label: about.label, group: about.group)
        grow(about.id, about)
    }

    private func grow(_ node: String, _ about: ThingAbout) {
        guard var g = graph else { return }
        added = [node] + g.grow(node, about.ties.map { ThingGraph.Tie(id: $0.id, label: $0.drawn, group: $0.group) })
        graph = g
    }

    func press(_ node: String) async {
        guard opening == nil else { return }
        // The run itself is in the middle already: only its next ties to add.
        opening = node
        defer { opening = nil }
        do {
            let about = try await ResearchAPI.graph(id, about: node == graph?.nodes.first?.id ? nil : node)
            current = about
            grow(node, about)
            message = nil
        } catch {
            guard !cancelled(error) else { return }
            message = researchTrouble(error, one: true)
        }
    }

    func setDismissed(_ link: String, _ value: Bool) async {
        do {
            try await ResearchAPI.setConnection(id, link: link, dismissed: value)
            list = try await ResearchAPI.connections(id)
        } catch {
            message = researchTrouble(error, one: true)
        }
    }
}

/// Claim checks: ask one, and the ones asked before. `follow()` reads those
/// still being checked, only while the screen asks.
@MainActor
final class ResearchChecksStore: ObservableObject {
    @Published private(set) var items: [ResearchCheck] = []
    @Published private(set) var next: Int?
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published private(set) var asking = false
    @Published var message: String?

    /// Still to be answered.
    var open: [ResearchCheck] { items.filter { ResearchWords.checking($0.status) } }

    func load(more: Bool = false) async {
        if more && (loading || next == nil) { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await ResearchAPI.checks(offset: more ? next ?? 0 : 0)
            let had = Set(items.map(\.id))
            items = more ? items + page.items.filter { !had.contains($0.id) } : page.items
            next = page.next
            loaded = true
            message = nil
        } catch {
            guard !cancelled(error) else { return }
            message = researchTrouble(error)
        }
    }

    /// True when the site took it.
    func ask(_ claim: String) async -> Bool {
        let claim = claim.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !claim.isEmpty, !asking else { return false }
        asking = true
        defer { asking = false }
        do {
            let check = try await ResearchAPI.checkClaim(claim)
            items = [check] + items.filter { $0.id != check.id }
            message = nil
            return true
        } catch {
            message = researchTrouble(error)
            return false
        }
    }

    /// Every 5 seconds while one is being checked, for five minutes at most.
    func follow() async {
        var reads = 0
        while !Task.isCancelled, !open.isEmpty, reads < 60 {
            try? await Task.sleep(for: .seconds(ResearchWords.checkSeconds))
            if Task.isCancelled { return }
            reads += 1
            for one in open {
                do {
                    let got = try await ResearchAPI.check(one.id)
                    if let at = items.firstIndex(where: { $0.id == got.id }) { items[at] = got }
                } catch where (error as? SiteError)?.status == 401 {
                    // Refused: asking again would only be refused again.
                    message = researchTrouble(error)
                    return
                } catch {}
            }
        }
    }
}
