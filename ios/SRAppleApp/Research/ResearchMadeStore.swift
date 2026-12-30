import Foundation
import Combine

// Things made and Studio, over the site. A screen asks `follow()` only while it
// shows; nothing here reads the site by itself.

private func stopped(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled
}

/// Everything made, or one run's.
@MainActor
final class ResearchThingsStore: ObservableObject {
    let runId: String?
    @Published private(set) var items: [ResearchThing] = []
    @Published private(set) var next: Int?
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published var kind = ""
    @Published var message: String?

    init(runId: String? = nil) { self.runId = runId }

    func load(more: Bool = false) async {
        if more && (loading || next == nil) { return }
        let kind = kind
        loading = true
        defer { loading = false }
        do {
            let page = try await ResearchAPI.allThings(kind: kind.isEmpty ? nil : kind, offset: more ? next ?? 0 : 0)
            guard kind == self.kind else { return }
            let had = Set(items.map(\.id))
            items = more ? items + page.items.filter { !had.contains($0.id) } : page.items
            next = page.next
            loaded = true
            message = nil
        } catch {
            guard !stopped(error) else { return }
            message = researchTrouble(error)
        }
    }

    /// While one on screen is being made. Only the unfinished ones are asked for.
    func follow() async {
        var reads = 0
        while !Task.isCancelled, reads < ResearchMadeWords.maxReads, let wait = ResearchMadeWords.pollSeconds(items) {
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled { return }
            reads += 1
            for one in items where ResearchMadeWords.pending(one.status) {
                do {
                    let got = try await ResearchAPI.thing(one.id)
                    if let at = items.firstIndex(where: { $0.id == one.id }) { items[at] = got.thing }
                } catch where (error as? SiteError)?.status == 401 {
                    // Refused: asking again would only be refused again.
                    message = researchTrouble(error)
                    return
                } catch {}
            }
        }
    }
}

/// One made thing, with what it holds.
@MainActor
final class ResearchThingStore: ObservableObject {
    let id: String
    @Published private(set) var thing: ResearchThing?
    @Published private(set) var content: ResearchContent?
    @Published private(set) var busy = false
    @Published private(set) var gone = false
    /// A public link, given once by the site.
    @Published private(set) var link: URL?
    /// What something done to it came to.
    @Published var message: String?
    /// Why the last read failed: gone as soon as one works.
    @Published private(set) var trouble: String?
    private var refused = false

    init(id: String) { self.id = id }

    var said: String? { message ?? trouble }
    func hush() { message = nil; trouble = nil }

    func load() async {
        do {
            let got = try await ResearchAPI.thing(id)
            trouble = nil
            thing = got.thing
            content = got.content
            refused = false
        } catch {
            guard !stopped(error) else { return }
            if (error as? SiteError)?.status == 404 { gone = true }
            if (error as? SiteError)?.status == 401 { refused = true }
            trouble = researchTrouble(error, one: true)
        }
    }

    func follow() async {
        var reads = 0
        while !Task.isCancelled, !gone, !refused, reads < ResearchMadeWords.maxReads,
              let thing, let wait = ResearchMadeWords.pollSeconds([thing]) {
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled { return }
            reads += 1
            await load()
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

    func remake() async {
        await act {
            thing = try await ResearchAPI.remake(id)
            content = nil
            return "Making it again."
        }
    }

    func keep() async {
        await act {
            let got = try await ResearchAPI.keepInDrive(thing: id)
            return got.folder.isEmpty ? "Kept in Drive." : "Kept in Drive, in \(got.folder)."
        }
    }

    func delete() async -> Bool {
        var done = false
        await act {
            try await ResearchAPI.delete(thing: id)
            done = true
            gone = true
            return nil
        }
        return done
    }

    func share(origin: URL) async {
        await act {
            let got = try await ResearchAPI.share(thing: id)
            guard !got.path.isEmpty, let url = URL(string: got.path, relativeTo: origin)?.absoluteURL else {
                return "The site gave no link."
            }
            link = url
            return "Anyone with this link can read the page. It is shown here once."
        }
        await load()
    }

    func unshare() async {
        await act {
            try await ResearchAPI.unshare(thing: id)
            link = nil
            return "The link no longer works."
        }
        await load()
    }

    /// The file on this phone, for the share sheet.
    func file() async -> URL? {
        guard let thing else { return nil }
        var made: URL?
        await act {
            let data = try await ResearchAPI.file(thing: id)
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("research", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(ResearchMadeWords.filename(thing))
            try data.write(to: target, options: .atomic)
            made = target
            return nil
        }
        return made
    }

    func checkDraft() async {
        await act {
            let got = try await ResearchAPI.checkDraft(id)
            return got.unsupported.isEmpty ? "Every sentence checked rests on a finding."
                : "\(ResearchWords.count(got.unsupported.count, "sentence does", "sentences do")) not rest on any finding."
        }
        await load()
    }

    /// The new draft's id.
    func revise(_ note: String) async -> String? {
        var new: String?
        await act {
            new = try await ResearchAPI.reviseDraft(id, note: note).id
            return "A new draft is being written."
        }
        return new
    }
}

/// Asking for a thing to be made.
@MainActor
final class ResearchMakeStore: ObservableObject {
    /// The research it can be made from, when no run was given.
    @Published private(set) var runs: [ResearchStudio.Run] = []
    @Published private(set) var busy = false
    @Published var message: String?

    func loadRuns() async {
        do {
            runs = try await ResearchAPI.studio().runs
        } catch {
            guard !stopped(error) else { return }
            message = researchTrouble(error)
        }
    }

    /// The new thing's id, or nil with `message` saying why not.
    func make(run: String, kind: ResearchMakeKind, need: String, shape: String, cap: String) async -> String? {
        guard !busy, !run.isEmpty, kind.ready(capTyped: cap) else { return nil }
        busy = true
        defer { busy = false }
        do {
            let need = need.trimmingCharacters(in: .whitespacesAndNewlines)
            let thing = try await ResearchAPI.make(run: run, kind: kind.id, need: kind.needs == nil || need.isEmpty ? nil : need,
                                                   template: kind.id == "microsite" ? shape : nil,
                                                   capUsd: kind.spends ? ResearchMakeKind.cap(cap) : nil)
            message = nil
            return thing.id
        } catch {
            message = researchTrouble(error, one: true)
            return nil
        }
    }
}

/// Studio: the findings to pick from, and the drafts.
@MainActor
final class ResearchStudioStore: ObservableObject {
    @Published private(set) var studio: ResearchStudio?
    @Published private(set) var findings: [ResearchStudio.Finding] = []
    @Published private(set) var next: Int?
    @Published private(set) var picked: Set<String> = []
    @Published private(set) var loading = false
    @Published private(set) var drafting = false
    @Published var search = ""
    @Published var standing = ""
    @Published var runId: String
    @Published var message: String?

    init(runId: String? = nil) { self.runId = runId ?? "" }

    var filters: String { "\(runId)|\(standing)|\(search)" }

    func load(more: Bool = false) async {
        if more && (loading || next == nil) { return }
        let asked = filters
        loading = true
        defer { loading = false }
        do {
            let got = try await ResearchAPI.studio(runs: runId.isEmpty ? [] : [runId], q: search,
                                                   standing: standing.isEmpty ? nil : standing, offset: more ? next ?? 0 : 0)
            guard asked == filters else { return }
            studio = got
            let items = got.findings?.items ?? []
            let had = Set(findings.map(\.id))
            findings = more ? findings + items.filter { !had.contains($0.id) } : items
            next = got.findings?.next
            message = nil
        } catch {
            guard !stopped(error) else { return }
            message = researchTrouble(error)
        }
    }

    func toggle(_ id: String) {
        if picked.contains(id) { picked.remove(id) } else { picked.insert(id) }
    }

    func clearPicks() { picked = [] }

    /// The draft's id, or nil with `message` saying why not.
    func draft(need: String, audience: String, form: String, words: Int, voice: Bool) async -> String? {
        guard !drafting else { return nil }
        if let why = ResearchStudioRules.missing(need: need, form: form, audience: audience, picked: picked.count, runId: runId) {
            message = why
            return nil
        }
        drafting = true
        defer { drafting = false }
        do {
            let audience = audience.trimmingCharacters(in: .whitespacesAndNewlines)
            let thing = try await ResearchAPI.draft(need: need.trimmingCharacters(in: .whitespacesAndNewlines),
                                                    audience: audience.isEmpty ? nil : audience, form: form, words: words,
                                                    voice: voice, factIds: picked.sorted(),
                                                    runIds: picked.isEmpty ? [runId] : [])
            message = nil
            return thing.id
        } catch {
            message = researchTrouble(error)
            return nil
        }
    }
}
