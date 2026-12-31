import SwiftUI

/// One made thing: what it holds, and what can be done with it. Followed only
/// while it is being made and this screen shows.
struct ResearchThingScreen: View {
    @StateObject private var store: ResearchThingStore
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var deleting = false
    @State private var showingPage = false
    @State private var sharing: DriveLocalFile?
    @State private var note = ""

    init(id: String) {
        _store = StateObject(wrappedValue: ResearchThingStore(id: id))
    }

    var body: some View {
        ResearchPageFrame(title: store.thing?.kindLabel ?? "Made", identifier: "research-thing") {
            if store.gone {
                ResearchTop(sentence: LineSentence(runs: [.init("This is not there any more.", .strong)]), identifier: "research-gone").srPoster(0)
            } else if let thing = store.thing {
                VStack(alignment: .leading, spacing: 0) {
                    heading(thing)
                    holds(thing)
                }
                .srPoster(0, foot: 14)
                VStack(alignment: .leading, spacing: 0) {
                    if thing.kind == "draft" && thing.status == "ready" && thing.can?.remake == true { redraft }
                    actions(thing)
                }
                .padding(.top, 10)
                .srPoster(1, foot: 24)
            } else {
                ResearchWaiting(trouble: store.said) { Task { await store.load() } }.srPoster(0)
            }
        }
        .toolbar {
            if store.thing?.can?.delete == true, !store.gone {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) { deleting = true } label: { Label("Delete", systemImage: "trash") }
                    } label: { Image(systemName: "ellipsis.circle") }
                        .disabled(store.busy)
                        .accessibilityLabel("More")
                }
            }
        }
        .task(id: "\(phase == .active) \(store.thing?.status ?? "")") {
            guard phase == .active else { return }
            await store.load()
            await store.follow()
        }
        .srRefreshable { await store.load() }
        .researchBanner(store.thing == nil || store.gone ? nil : store.said) { store.hush() }
        .confirmationDialog("Delete this?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It goes from the website too. This cannot be undone.")
        }
        .sheet(isPresented: $showingPage) {
            ResearchPageSheet(title: store.thing?.kindLabel ?? "Page", html: store.content?.html ?? "")
        }
        .sheet(item: $sharing) { file in
            DriveActivitySheet(url: file.url)
        }
    }

    private func delete() {
        Task {
            if await store.delete() { dismiss() }
        }
    }

    @ViewBuilder
    private func heading(_ thing: ResearchThing) -> some View {
        let trouble = [thing.error, thing.stale].compactMap { $0 }.filter { !$0.isEmpty }
        ResearchTop(sentence: LineSentence(runs: [.init(thing.title, .strong)]), identifier: "research-thing-title",
                    under: [ResearchLine.made("", thing.status, thing.statusWords, ResearchWords.ago(thing.createdAt)), (thing.costUsd ?? 0) > 0 ? String(format: "spent $%.2f", thing.costUsd ?? 0) : ""]
                        .filter { !$0.isEmpty }.joined(separator: ", "))
        if ResearchMadeWords.pending(thing.status) && trouble.isEmpty {
            ProgressView().tint(SR.accent).padding(.horizontal, SRLine.trailing).padding(.bottom, 10)
        }
        ForEach(trouble, id: \.self) { words in
            ResearchNote(text: words, tone: SR.warn).padding(.horizontal, SRLine.trailing).padding(.bottom, 10)
        }
    }

    @ViewBuilder
    private func holds(_ thing: ResearchThing) -> some View {
        if let content = store.content {
            switch content.type {
            case "page":
                VStack(alignment: .leading, spacing: 12) {
                    if let alt = content.alt, !alt.isEmpty { ResearchNote(text: alt, tone: SR.inkSecondary) }
                    Button { SRHaptic.tap(); showingPage = true } label: {
                        SRAnswer(title: "Open it", icon: "arrow.up.left.and.arrow.down.right", ink: SR.paper, fill: SR.accentDeep)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, SRLine.trailing)
            case "markdown":
                writing(content.markdown ?? "", unsupported: content.unsupported.isEmpty ? thing.unsupported : content.unsupported)
            case "chapters":
                ResearchListenCard(chapters: content.chapters)
            case "link":
                onTheSite(content.path)
            default:
                ResearchNote(text: "This app cannot show this one. Open it on the website.").padding(.horizontal, SRLine.trailing).padding(.bottom, 8)
                onTheSite("research/made")
            }
        } else if thing.status == "ready" {
            onTheSite("research/made")
        }
    }

    @ViewBuilder
    private func onTheSite(_ path: String?) -> some View {
        let trimmed = String((path ?? "").drop { $0 == "/" })
        if !trimmed.isEmpty {
            Link(destination: SiteClient.shared.webURL(trimmed)) {
                SRAnswer(title: "Open on the web", icon: "safari")
            }
            .padding(.horizontal, SRLine.trailing)
        }
    }

    /// A report or a draft, read with its sources under it.
    @ViewBuilder
    private func writing(_ markdown: String, unsupported: [String]) -> some View {
        let read = ResearchDraftRead.read(markdown)
        ResearchProse(markdown: read.body, refs: read.refs) { open($0, read.refs) }
            .padding(.horizontal, SRLine.trailing)
            .researchLinks { open($0, read.refs) }
        if !unsupported.isEmpty {
            SRLineHeading(text: "Not resting on any finding")
            ForEach(Array(unsupported.enumerated()), id: \.offset) { _, sentence in
                ResearchBeside(mark: .ring(SR.warn)) {
                    Text(verbatim: sentence).font(SR.Text.body()).foregroundStyle(SR.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        if !read.refs.isEmpty {
            SRLineHeading(text: "Sources")
            ForEach(Array(read.refs.enumerated()), id: \.offset) { sourceStop($0.element) }
        }
        if !read.note.isEmpty { ResearchNote(text: read.note).padding(.horizontal, SRLine.trailing).padding(.top, 10) }
    }

    @ViewBuilder
    private func sourceStop(_ ref: ResearchCitationRef) -> some View {
        let row = SRStopRow(stop: SRStop(mark: .number(ref.number, ResearchInk.hue), title: ref.title, titleLines: 3))
        if let url = ref.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
            Link(destination: url) { row }
        } else {
            row
        }
    }

    private func open(_ number: Int, _ refs: [ResearchCitationRef]) {
        if let url = refs.first(where: { $0.number == number })?.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
            openURL(url)
        }
    }

    private var redraft: some View {
        VStack(alignment: .leading, spacing: 0) {
            ResearchActStop(title: "Check it against the findings", detail: "Marks any sentence that rests on none of them", icon: "checkmark.seal.fill",
                            disabled: store.busy, identifier: "research-check-draft") { Task { await store.checkDraft() } }
            ResearchBeside(mark: .symbol("pencil", ResearchInk.hue)) {
                TextField("What to change", text: $note, axis: .vertical)
                    .lineLimit(1...5)
                    .researchBox()
                let empty = note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if !empty {
                    Button {
                        Task {
                            guard let id = await store.revise(note) else { return }
                            note = ""
                            router.pushFromHere(ResearchPage.thing(id))
                        }
                    } label: { SRAnswer(title: "Write it again", icon: "arrow.right", ink: SR.paper, fill: SR.accentDeep, busy: store.busy) }
                        .buttonStyle(.plain)
                        .disabled(store.busy)
                }
            }
        }
    }

    @ViewBuilder
    private func actions(_ thing: ResearchThing) -> some View {
        if thing.status == "ready" && ResearchMadeWords.hasFile(store.content) {
            ResearchActStop(title: "Share the file", icon: "square.and.arrow.up", disabled: store.busy, identifier: "research-share-file") {
                Task {
                    if let url = await store.file() { sharing = DriveLocalFile(url: url) }
                }
            }
        }
        if let content = store.content, content.type == "chapters" {
            ShareLink(item: ResearchMadeWords.chapterWords(content.chapters)) {
                SRStopRow(stop: SRStop(mark: .symbol("square.and.arrow.up", ResearchInk.hue), title: "Share the words"))
            }
            .buttonStyle(.plain)
        }
        if let link = store.link {
            ShareLink(item: link) {
                SRStopRow(stop: SRStop(mark: .symbol("link", ResearchInk.hue), title: "Send the public link", detail: link.absoluteString, detailLines: 3))
            }
            .buttonStyle(.plain)
        }
        if thing.can?.share == true {
            if thing.shared {
                ResearchActStop(title: "Stop sharing the page", detail: "The public link stops working", icon: "link", disabled: store.busy) { Task { await store.unshare() } }
            } else {
                ResearchActStop(title: "Get a public link", detail: "Anyone with it can open the page", icon: "link", disabled: store.busy) {
                    Task { await store.share(origin: SiteClient.shared.origin) }
                }
            }
        }
        if thing.can?.drive == true {
            ResearchActStop(title: "Keep in Drive", detail: "A copy, in this research's folder", icon: "folder.fill", disabled: store.busy) { Task { await store.keep() } }
        }
        if thing.can?.remake == true {
            ResearchActStop(title: "Make it again", detail: "From what the research knows now", icon: "arrow.clockwise", disabled: store.busy) { Task { await store.remake() } }
        }
        if let runId = thing.runId {
            ResearchDoor(title: "The research it came from", icon: "doc.text.magnifyingglass", value: ResearchRunRef(id: runId))
        }
    }
}
